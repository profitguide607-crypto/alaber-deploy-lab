#!/usr/bin/env python3
"""Build a relocatable, offline-at-runtime host capsule from the SAME source.
No user DB/credentials or download-on-first-launch. Does not build Flutter.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import shutil
import subprocess

ROOT = Path(__file__).resolve().parents[1]


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as stream:
        for data in iter(lambda: stream.read(1024 * 1024), b''):
            h.update(data)
    return h.hexdigest()


def package_tool(name, arguments):
    executable = shutil.which(name)
    assert executable, f'Missing package tool: {name}'
    if os.name == 'nt':
        # npm/npx are .cmd launchers on Windows, not native executables.
        return [os.environ.get('COMSPEC', 'cmd.exe'), '/d', '/s', '/c',
                subprocess.list2cmdline([executable, *arguments])]
    return [executable, *arguments]


def build(output, node, license_file, offline=False):
    assert not output.exists(), 'Refuse to replace an existing capsule'
    probe = json.loads(subprocess.check_output([str(node), '-p',
        "JSON.stringify({version:process.version,platform:process.platform,arch:process.arch,sqlite:typeof require('node:sqlite').DatabaseSync})"], text=True))
    major, minor = map(int, probe['version'].lstrip('v').split('.')[:2])
    assert major == 22 and minor >= 13 and probe['sqlite'] == 'function'
    assert probe['platform'] in ['linux', 'win32', 'darwin']
    assert license_file.is_file() and 'Node.js contributors' in license_file.read_text()
    # Never stamp a dirty source tree as a pinned accepted build.
    sha = subprocess.check_output(['git', 'rev-parse', 'HEAD'], cwd=ROOT, text=True).strip()
    assert not subprocess.check_output(['git','status','--porcelain'],cwd=ROOT,text=True).strip(), 'Capsule source must be committed and clean'
    subprocess.run(package_tool('npx', ['tsc', '--incremental', 'false']), cwd=ROOT / 'server', check=True)
    output.mkdir(parents=True)
    server = output / 'server'
    server.mkdir()
    for name in ['package.json', 'package-lock.json']:
        shutil.copyfile(ROOT / 'server' / name, server / name)
    arguments = ['ci', '--omit=dev', '--ignore-scripts', '--no-audit', '--no-fund', '--prefix', str(server)]
    if offline:
        arguments.append('--offline')
    subprocess.run(package_tool('npm', arguments), check=True)
    shutil.copytree(ROOT / 'server/dist', server / 'dist')
    shutil.copytree(ROOT / 'server/assets', server / 'assets')
    (server / 'scripts').mkdir()
    shutil.copyfile(ROOT / 'server/scripts/native-host-entry.mjs', server / 'scripts/native-host-entry.mjs')
    # The native host never uses build tools / npm executables at runtime.
    shutil.rmtree(server / 'node_modules/.bin', ignore_errors=True)
    node_name = 'node.exe' if probe['platform'] == 'win32' else 'node'
    shutil.copyfile(node, output / node_name)
    os.chmod(output / node_name, 0o755)
    shutil.copyfile(license_file, output / 'NODE-LICENSE.txt')
    # Preserve dependency LICENSE files. Include font licenses used by chat PDF.
    fonts = ROOT / 'app/assets/fonts'
    for name in ['NotoSansArabic-Regular.ttf', 'NOTO-LICENSE.txt']:
        if (fonts / name).is_file():
            (output / 'app/assets/fonts').mkdir(parents=True, exist_ok=True)
            shutil.copyfile(fonts / name, output / 'app/assets/fonts' / name)
    files = {}
    for path in sorted(output.rglob('*')):
        if not path.is_file():
            continue
        assert not path.is_symlink(), 'Capsules may not contain symbolic links'
        assert path.name != '.env' and path.suffix not in ['.sqlite', '.db', '.key', '.pem']
        files[path.relative_to(output).as_posix()] = {'sha256': digest(path), 'bytes': path.stat().st_size}
    manifest = {'schema': 1, 'sourceCommit': sha, 'runtime': probe,
        'nodeExecutable': node_name, 'entrypoint': 'server/scripts/native-host-entry.mjs',
        'runtimeIncluded': True, 'dependenciesIncluded': True,
        'authorityReady': False, 'productionReady': False, 'files': files}
    path = output / 'host-manifest.json'
    path.write_text(json.dumps(manifest, sort_keys=True, indent=2) + '\n')
    print(json.dumps({'capsule': str(output), 'manifestSha256': digest(path), 'runtime': probe,
        'sourceCommit': sha, 'files': len(files), 'productionReady': False}, indent=2))


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--output', type=Path, required=True)
    parser.add_argument('--node', type=Path, required=True)
    parser.add_argument('--node-license', type=Path, required=True)
    parser.add_argument('--offline', action='store_true')
    args = parser.parse_args()
    build(args.output.resolve(), args.node.resolve(), args.node_license.resolve(), args.offline)
