#!/usr/bin/env python3
"""Prefetch locked SQLite Android assets; preserve the upstream hook's checks.

This script touches only build-cache files, never a business database. It uses
curl's HTTP/TLS error handling because sqlite3 3.8.0's hook streams HTTP bodies
without checking response status. A mismatch is always fatal, never accepted.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import struct
import subprocess
import tempfile
import time
from urllib.parse import unquote, urljoin, urlparse

ASSETS = {'libsqlite3.arm.android.so': (1, 40),
          'libsqlite3.arm64.android.so': (2, 183)}
SUPPORTED_VERSION = '3.8.0'
MAX_SIZE = 8 * 1024 * 1024


def verify_bytes(data, expected, elf_class, machine):
    if not 64 <= len(data) <= MAX_SIZE:
        raise ValueError('native_asset_size_invalid')
    digest = hashlib.sha256(data).hexdigest()
    if digest != expected:
        raise ValueError('native_asset_checksum_mismatch')
    if data[:4] != b'\x7fELF' or data[4] != elf_class or data[5] != 1:
        raise ValueError('native_asset_elf_invalid')
    if struct.unpack_from('<H', data, 16)[0] != 3:
        raise ValueError('native_asset_not_shared_object')
    if struct.unpack_from('<H', data, 18)[0] != machine:
        raise ValueError('native_asset_machine_invalid')
    return digest


def package_root(app):
    config = app / '.dart_tool/package_config.json'
    packages = json.loads(config.read_text())['packages']
    matches = [p for p in packages if p['name'] == 'sqlite3']
    if len(matches) != 1:
        raise ValueError('sqlite3_package_resolution_invalid')
    uri = urlparse(urljoin(config.as_uri(), matches[0]['rootUri']))
    if uri.scheme != 'file' or uri.netloc:
        raise ValueError('sqlite3_package_must_be_local_pub_cache')
    root = Path(unquote(uri.path))
    text = (root / 'pubspec.yaml').read_text()
    if not re.search(r'^version:\s*3\.8\.0\s*$', text, re.M):
        raise ValueError('review_hook_cache_layout_for_new_sqlite_version')
    lock = (app / 'pubspec.lock').read_text()
    entry = re.search(r'^  sqlite3:\n(.*?)(?=^  \S|\Z)', lock, re.M | re.S)
    if not entry or not re.search(r'^    version: "3\.8\.0"$', entry[1], re.M):
        raise ValueError('sqlite3_locked_version_mismatch')
    return root


def upstream_contract(root):
    text = (root / 'lib/src/hook/asset_hashes.dart').read_text()
    tag = re.search(r"const String\? releaseTag = '([^']+)'", text)
    if not tag or tag[1] != 'sqlite3-' + SUPPORTED_VERSION:
        raise ValueError('sqlite3_release_tag_mismatch')
    hashes = dict(re.findall(r"'([^']+)': '([a-f0-9]{64})'", text))
    if any(name not in hashes for name in ASSETS):
        raise ValueError('sqlite3_asset_checksum_missing')
    return tag[1], hashes


def install_asset(app, filename, expected, target, tag):
    elf_class, machine = target
    cache = app / '.dart_tool/hooks_runner/shared/sqlite3/build' / (
        'download-' + expected[:8]) / 'libsqlite3.so'
    if cache.is_file():
        try:
            data = cache.read_bytes()
            verify_bytes(data, expected, elf_class, machine)
            return {'asset': filename, 'sha256': expected, 'bytes': len(data),
                    'source': 'verified_build_cache', 'upstream_checksum_preserved': True}
        except ValueError:
            # Do not trust or publish a failed cache entry. A verified temporary
            # file replaces this build-only cache atomically, never user data.
            pass
    url = ('https://github.com/simolus3/sqlite3.dart/releases/download/'
           + tag + '/' + filename)
    cache.parent.mkdir(parents=True, exist_ok=True)
    for attempt in range(3):
        fd, temporary = tempfile.mkstemp(prefix='.verified-', dir=cache.parent)
        os.close(fd)
        temporary = Path(temporary)
        try:
            result = subprocess.run([
                'curl', '--fail', '--silent', '--show-error', '--location',
                '--proto', '=https', '--proto-redir', '=https',
                '--connect-timeout', '15', '--max-time', '75',
                '--max-filesize', str(MAX_SIZE), '--output', str(temporary), url,
            ], capture_output=True, text=True)
            if result.returncode:
                raise ValueError('native_asset_http_or_transport_failure')
            data = temporary.read_bytes()
            verify_bytes(data, expected, elf_class, machine)
            os.replace(temporary, cache)
            return {'asset': filename, 'sha256': expected, 'bytes': len(data),
                    'source': 'official_release_https', 'url': url,
                    'upstream_checksum_preserved': True, 'attempt': attempt + 1}
        except (ValueError, OSError):
            if attempt == 2:
                raise
            time.sleep(2 ** attempt)
        finally:
            temporary.unlink(missing_ok=True)
    raise RuntimeError('native_asset_not_verified')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--app-dir', required=True)
    parser.add_argument('--report', required=True)
    args = parser.parse_args()
    app = Path(args.app_dir).resolve()
    root = package_root(app)
    tag, hashes = upstream_contract(root)
    assets = [install_asset(app, name, hashes[name], target, tag)
              for name, target in ASSETS.items()]
    report = {'sqlite3_version': SUPPORTED_VERSION, 'release_tag': tag,
              'assets': assets, 'integrity_check_bypassed': False,
              'package_modified': False, 'database_opened': False}
    Path(args.report).write_text(json.dumps(report, indent=2) + '\n')
    print(json.dumps(report, indent=2))


if __name__ == '__main__':
    main()
