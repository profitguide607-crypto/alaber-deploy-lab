#!/usr/bin/env python3
"""Build-safety tests only: no SQLite connections or business transactions."""
import hashlib
import importlib.util
import json
from pathlib import Path
import struct
import sys
import tempfile
import unittest
from unittest.mock import patch

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location(
    'native_prepare', Path(__file__).with_name('prepare-native-sqlite.py'))
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)


def elf(klass=1, machine=40):
    data = bytearray(96)
    data[:6] = b'\x7fELF' + bytes([klass, 1])
    struct.pack_into('<HH', data, 16, 3, machine)
    return bytes(data)


class NativeIntegrityTests(unittest.TestCase):
    def test_valid_arm(self):
        data = elf(); digest = hashlib.sha256(data).hexdigest()
        self.assertEqual(module.verify_bytes(data, digest, 1, 40), digest)

    def test_valid_arm64(self):
        data = elf(2, 183); digest = hashlib.sha256(data).hexdigest()
        self.assertEqual(module.verify_bytes(data, digest, 2, 183), digest)

    def test_bad_checksum_rejected(self):
        with self.assertRaisesRegex(ValueError, 'checksum_mismatch'):
            module.verify_bytes(elf(), '0' * 64, 1, 40)

    def test_http_html_even_with_matching_hash_not_elf(self):
        data = b'<html>upstream gateway failure</html>' * 5
        with self.assertRaisesRegex(ValueError, 'elf_invalid'):
            module.verify_bytes(data, hashlib.sha256(data).hexdigest(), 1, 40)

    def test_wrong_machine_rejected(self):
        data = elf(1, 183)
        with self.assertRaisesRegex(ValueError, 'machine_invalid'):
            module.verify_bytes(data, hashlib.sha256(data).hexdigest(), 1, 40)

    def test_wrong_elf_class_rejected(self):
        data = elf(2, 40)
        with self.assertRaisesRegex(ValueError, 'elf_invalid'):
            module.verify_bytes(data, hashlib.sha256(data).hexdigest(), 1, 40)

    def test_not_shared_object_rejected(self):
        data = bytearray(elf()); struct.pack_into('<H', data, 16, 2)
        with self.assertRaisesRegex(ValueError, 'not_shared_object'):
            module.verify_bytes(data, hashlib.sha256(data).hexdigest(), 1, 40)

    def test_truncated_and_oversized_rejected(self):
        for data in [b'bad', b'x' * (module.MAX_SIZE + 1)]:
            with self.assertRaisesRegex(ValueError, 'size_invalid'):
                module.verify_bytes(data, '0' * 64, 1, 40)

    def test_valid_cache_never_downloaded(self):
        with tempfile.TemporaryDirectory() as folder:
            app = Path(folder); data = elf(); digest = hashlib.sha256(data).hexdigest()
            cache = app / '.dart_tool/hooks_runner/shared/sqlite3/build' / ('download-' + digest[:8]) / 'libsqlite3.so'
            cache.parent.mkdir(parents=True); cache.write_bytes(data)
            with patch.object(module.subprocess, 'run') as run:
                out = module.install_asset(app, 'libsqlite3.arm.android.so', digest, (1, 40), 'sqlite3-3.8.0')
                run.assert_not_called(); self.assertTrue(out['upstream_checksum_preserved'])

    def test_bad_download_never_published_or_cached(self):
        with tempfile.TemporaryDirectory() as folder:
            app = Path(folder); digest = hashlib.sha256(elf()).hexdigest()
            def download(args, **kwargs):
                Path(args[args.index('--output') + 1]).write_bytes(b'bad gateway' * 8)
                return type('Result', (), {'returncode': 0})()
            with patch.object(module.subprocess, 'run', side_effect=download), patch.object(module.time, 'sleep'):
                with self.assertRaisesRegex(ValueError, 'checksum_mismatch'):
                    module.install_asset(app, 'libsqlite3.arm.android.so', digest, (1, 40), 'sqlite3-3.8.0')
            self.assertFalse(list(app.rglob('libsqlite3.so')))
            self.assertFalse(list(app.rglob('.verified-*')))

    def test_http_error_never_accepted(self):
        with tempfile.TemporaryDirectory() as folder:
            with patch.object(module.subprocess, 'run', return_value=type('Result', (), {'returncode': 22})()), patch.object(module.time, 'sleep'):
                with self.assertRaisesRegex(ValueError, 'http_or_transport_failure'):
                    module.install_asset(Path(folder), 'libsqlite3.arm.android.so', '0' * 64, (1, 40), 'sqlite3-3.8.0')

    def test_successful_download_checked_before_atomic_install(self):
        with tempfile.TemporaryDirectory() as folder:
            data = elf(); digest = hashlib.sha256(data).hexdigest()
            def download(args, **kwargs):
                self.assertIn('--fail', args); self.assertIn('=https', args)
                Path(args[args.index('--output') + 1]).write_bytes(data)
                return type('Result', (), {'returncode': 0})()
            with patch.object(module.subprocess, 'run', side_effect=download):
                out = module.install_asset(Path(folder), 'libsqlite3.arm.android.so', digest, (1, 40), 'sqlite3-3.8.0')
            self.assertEqual(out['sha256'], digest)
            self.assertEqual(len(list(Path(folder).rglob('libsqlite3.so'))), 1)

    def test_upstream_contract_missing_checksums_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder); file = root / 'lib/src/hook/asset_hashes.dart'
            file.parent.mkdir(parents=True); file.write_text("const String? releaseTag = 'sqlite3-3.8.0';")
            with self.assertRaisesRegex(ValueError, 'checksum_missing'):
                module.upstream_contract(root)

    def test_remote_package_resolution_rejected(self):
        with tempfile.TemporaryDirectory() as folder:
            app = Path(folder); cfg = app / '.dart_tool/package_config.json'
            cfg.parent.mkdir(); cfg.write_text(json.dumps({'packages': [{'name': 'sqlite3', 'rootUri': 'https://untrusted.invalid/sqlite3'}]}))
            with self.assertRaisesRegex(ValueError, 'must_be_local_pub_cache'):
                module.package_root(app)


if __name__ == '__main__':
    unittest.main()
