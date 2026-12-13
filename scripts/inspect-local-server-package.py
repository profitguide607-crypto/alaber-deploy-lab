#!/usr/bin/env python3
"""Read-only archive/runtime preflight. No extraction, SQLite or network access."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import shutil
import subprocess
import zipfile

ROOT = Path(__file__).resolve().parents[1]
EXPECTED_SHA256 = 'fcc85c7cc80a593d9b3fc3d336b0d4fb4550a46405a76b96deec56c825d0e52d'
EXPECTED_SOURCE = 'c8379a634f26941a0dda6cc07bc1aadde73ecff9'


def inspect(probe_node=False):
    directory = ROOT / 'app/assets/local_server'
    manifest = json.loads((directory / 'manifest.json').read_text())
    package = directory / 'alaber-server-b56.zip'
    data = package.read_bytes()
    assert manifest['sha256'] == hashlib.sha256(data).hexdigest() == EXPECTED_SHA256
    assert manifest['source_commit'] == EXPECTED_SOURCE
    assert manifest['compressed_bytes'] == len(data)
    assert manifest['runtime_included'] is False
    assert manifest['production_dependencies_included'] is False
    assert manifest['production_ready'] is False
    with zipfile.ZipFile(package) as archive:
        assert archive.testzip() is None
        entries = archive.infolist()
        names = {entry.filename for entry in entries}
        assert len(entries) == manifest['entry_count']
        assert sum(entry.file_size for entry in entries) == manifest['uncompressed_bytes']
        for entry in entries:
            path = PurePosixPath(entry.filename)
            assert not path.is_absolute() and '..' not in path.parts
            assert '\\' not in entry.filename
            assert ((entry.external_attr >> 16) & 0o170000) != 0o120000
            assert not entry.filename.endswith(('.sqlite', '.sqlite3', '.db', '.pem', '.key'))
            assert path.name != '.env'
            assert 'node_modules' not in path.parts
        assert {'server/dist/main.js', 'server/package.json', 'server/package-lock.json'} <= names
        assert 'node:sqlite' in archive.read('server/dist/database.service.js').decode()
        dependencies = json.loads(archive.read('server/package.json'))['dependencies']
    report = {
        'archive_verified': True,
        'artifact_source_commit': EXPECTED_SOURCE,
        'archive_sha256': EXPECTED_SHA256,
        'archive_bytes': len(data),
        'archive_entries': len(entries),
        'direct_runtime_dependencies': len(dependencies),
        'runtime_included': False,
        'production_dependencies_included': False,
        'opened_database': False,
        'executed_business_transactions': False,
        'network_used': False,
        'embedded_host_running': False,
        'production_ready': False,
        'blockers': [
            'package_requires_platform_node_runtime_with_node_sqlite',
            'locked_production_dependencies_not_bundled',
            'local_flutter_entity_store_and_server_relational_identity_binding_unverified',
            'android_ios_native_host_lifecycle_not_implemented',
            'trusted_lan_discovery_pairing_and_tls_not_accepted',
            'all_domain_realtime_change_feed_and_multidevice_conflicts_not_accepted',
        ],
    }
    if probe_node:
        node = shutil.which('node')
        assert node, 'No host Node runtime'
        script = "const s=require('node:sqlite');console.log(JSON.stringify({version:process.version,platform:process.platform,arch:process.arch,databaseSync:typeof s.DatabaseSync==='function'}))"
        result = subprocess.run([node, '-e', script], check=True, capture_output=True, text=True, timeout=15)
        capability = json.loads(result.stdout)
        major, minor = map(int, capability['version'].lstrip('v').split('.')[:2])
        assert (major, minor) >= (22, 13) and capability['databaseSync']
        report['environment_runtime_probe'] = capability
        report['probe_is_not_embedded_runtime_acceptance'] = True
    return report


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--probe-node', action='store_true')
    options = parser.parse_args()
    print(json.dumps(inspect(options.probe_node), ensure_ascii=False, indent=2))
