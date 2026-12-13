#!/usr/bin/env python3
"""Verify the checked-in licensed VFS adapter and its pinned dependency contract.

This is source integrity verification, NOT workspace/persistence acceptance.
"""
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[1]
ADAPTER = ROOT / 'app/lib/core/database/indexeddb_vfs'
manifest = json.loads((ADAPTER / 'provenance.json').read_text())
assert manifest['version'] == '3.8.0'
pubspec = (ROOT / 'app/pubspec.yaml').read_text()
assert '\n  sqlite3: 3.8.0\n' in pubspec, 'Review pinned upstream internals before upgrade'
for name, expected in manifest['adapter_sha256'].items():
    path = ADAPTER / name
    assert path.parent == ADAPTER and path.is_file()
    assert hashlib.sha256(path.read_bytes()).hexdigest() == expected, name
license_text = (ADAPTER / 'LICENSE').read_text()
assert 'Copyright (c) 2020 Simon Binder' in license_text
assert 'MIT License' in license_text
factory = (ROOT / 'app/lib/core/database/local_database_factory_web.dart').read_text()
assert "dbName: 'alaber_read_cache'" in factory
assert "sqlite.open('/alaber_read_cache.sqlite'" in factory
assert 'await acquireWebWorkspaceLock();' in factory
assert 'timeout: const Duration(seconds: 90)' in factory
assert 'BatchedIndexedDbFileSystem.open(' in factory
storage = (ADAPTER / 'indexeddb_storage.dart').read_text()
assert 'getAllKeys(range, 256)' in storage and 'getAll(range, 256)' in storage
assert "const _filesStore = 'files';" in storage
assert "const _blocksStore = 'blocks';" in storage
assert 'const _blockSize = 4096;' in storage
print('Licensed adapter hashes/pin and same-workspace batch-read contract verified; not functional acceptance.')
