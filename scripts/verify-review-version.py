#!/usr/bin/env python3
"""Verify compiled review metadata; never run the application or access a DB."""
import argparse
import json
from pathlib import Path
import re
import subprocess

# Flutter --split-per-abi versionCode rule, from the pinned CI SDK (flutter 3.50.1,
# packages/flutter_tools/gradle/src/main/kotlin/FlutterPlugin.kt:651 and :722):
#   versionCode = ABI_VERSION[abi] * 1000 + baseVersionCode
# ABI_VERSION (FlutterPluginConstants.kt:39-45): armeabi-v7a=1, arm64-v8a=2, x86_64=4
# (3 was reserved for x86, removed upstream). Confirmed against real builds:
# CI run 46126309518 arm64 APK = 2*1000+2033 = 4033; owner local arm64 = 2*1000+32 = 2032.
FLUTTER_ABI_VERSION = {'armeabi-v7a': 1, 'arm64-v8a': 2, 'x86_64': 4}
FILE_ABI_TAG = {'arm64': 'arm64-v8a', 'armv7': 'armeabi-v7a', 'x86_64': 'x86_64'}


def read_pubspec_version(pubspec_path: Path):
    match = re.search(r'^version: ([0-9.]+)\+([0-9]+)$', pubspec_path.read_text(), re.M)
    assert match, 'pubspec.yaml has no version: x.y.z+N line'
    return match.groups()


def verify_android(path: Path, name: str, number: str, aapt: Path, check_output=None) -> dict:
    if check_output is None:
        check_output = subprocess.check_output
    apks = sorted(path.glob('*.apk'))
    assert len(apks) == 2, f'expected exactly 2 split APKs, found {[p.name for p in apks]}'
    for file in apks:
        text = check_output([str(aapt), 'dump', 'badging', str(file)], text=True)
        version = re.search(r"versionCode='([0-9]+)' versionName='([^']+)'", text)
        assert version, f'no versionCode/versionName in badging of {file.name}'
        assert version.group(2) == name, (
            f'versionName mismatch in {file.name}: expected {name}, '
            f'compiled APK carries {version.group(2)}'
        )
        observed = int(version.group(1))
        native_code = re.search(r"native-code: '([^']+)'", text)
        abi = native_code.group(1) if native_code else None
        if abi is None:
            raise AssertionError(
                f'Split APK verification failed: no native-code ABI line in badging of '
                f'{file.name} (versionCode observed: {observed})'
            )
        if abi not in FLUTTER_ABI_VERSION:
            raise AssertionError(
                f'Split APK verification failed: unexpected ABI {abi!r} in {file.name} '
                f'(known ABIs: {sorted(FLUTTER_ABI_VERSION)}); add its ABI_VERSION entry '
                f'from the Flutter SDK source before accepting the artifact'
            )
        tag = next((t for t in FILE_ABI_TAG if f'-{t}.' in file.name or f'-{t}-' in file.name), None)
        if tag is not None and FILE_ABI_TAG[tag] != abi:
            raise AssertionError(
                f'Split APK verification failed: filename {file.name} suggests ABI '
                f'{FILE_ABI_TAG[tag]!r} but the binary reports native-code {abi!r}'
            )
        expected = FLUTTER_ABI_VERSION[abi] * 1000 + int(number)
        assert observed == expected, (
            f'Split APK base version mismatch: expected versionCode {expected} '
            f'(ABI {abi} = {FLUTTER_ABI_VERSION[abi]} * 1000 + pubspec build number {number}) '
            f'but the compiled APK carries versionCode {observed} (file: {file.name})'
        )
    return {'split_apk_versions_verified': True}


def verify_web(path: Path, name: str, number: str, source: str) -> dict:
    metadata = json.loads((path / 'release.json').read_text())
    assert metadata['source_commit'] == source and metadata['version'] == f'{name}+{number}'
    assert metadata['production_ready'] is False
    return {'compiled_metadata_verified': True}


def verify_native(path: Path, source: str) -> dict:
    metadata = json.loads((path / 'host/host-manifest.json').read_text())
    assert metadata['sourceCommit'] == source
    assert metadata['runtimeIncluded'] is True and metadata['dependenciesIncluded'] is True
    assert metadata['authorityReady'] is False and metadata['productionReady'] is False
    assert (path / 'host' / metadata['nodeExecutable']).is_file()
    return {'native_capsule_source_verified': True}


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--kind', choices=['android', 'web', 'native'], required=True)
    parser.add_argument('--path', type=Path, required=True)
    parser.add_argument('--source', required=True)
    parser.add_argument('--aapt', type=Path)
    args = parser.parse_args()
    assert re.fullmatch('[a-f0-9]{40}', args.source)
    assert subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip() == args.source
    name, number = read_pubspec_version(Path('app/pubspec.yaml'))
    result = {'source_commit': args.source, 'version': f'{name}+{number}',
              'kind': args.kind, 'production_ready': False}
    if args.kind == 'android':
        assert args.aapt and args.aapt.is_file(), '--aapt is required for android verification'
        result.update(verify_android(args.path, name, number, args.aapt))
    elif args.kind == 'web':
        result.update(verify_web(args.path, name, number, args.source))
    else:
        result.update(verify_native(args.path, args.source))
    print(json.dumps(result, indent=2))


if __name__ == '__main__':
    main()
