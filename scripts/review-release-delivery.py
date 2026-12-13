#!/usr/bin/env python3
"""Manual nonproduction release delivery. No production enablement or data access.
Stage into a draft; upload immutable assets; publish only a complete matched set.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import urllib.request
import urllib.error

API = 'https://api.github.com'


def call(method, path, body=None, data=None, content_type='application/json'):
    repository = os.environ['GITHUB_REPOSITORY']
    assert re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repository)
    url = path if path.startswith('https://uploads.github.com/') else API + '/repos/' + repository + path
    token = os.environ.get('GH_TOKEN') or os.environ['GITHUB_TOKEN']
    if body is not None:
        data = json.dumps(body).encode()
    request = urllib.request.Request(url, method=method, data=data, headers={
        'Authorization': 'Bearer ' + token, 'Accept': 'application/vnd.github+json',
        'X-GitHub-Api-Version': '2022-11-28', 'Content-Type': content_type})
    try:
        with urllib.request.urlopen(request, timeout=180) as response:
            raw = response.read()
            return json.loads(raw) if raw else None
    except urllib.error.HTTPError as error:
        if error.code == 404 and method == 'GET':
            return None
        raise RuntimeError(f'GitHub operation failed: {method}, status {error.code}') from None


def source():
    sha = os.environ['EXPECTED_SHA']
    assert re.fullmatch('[a-f0-9]{40}', sha)
    assert subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip() == sha
    text = Path('app/pubspec.yaml').read_text()
    version = re.search(r'^version: ([0-9]+\.[0-9]+\.[0-9]+)\+([0-9]+)$', text, re.M)
    assert version, 'Version must come from the source pubspec'
    name, number = version.groups()
    return sha, name, number, f'alaber-review-b{number}-{sha[:12]}'


def release(tag, sha):
    release_id = os.environ.get('REVIEW_RELEASE_ID')
    if release_id:
        assert release_id.isdigit(), 'Invalid fixed release ID'
        value = call('GET', '/releases/' + release_id)
        assert value and value['tag_name'] == tag, 'Fixed draft release identity mismatch'
    else:
        # Draft releases may be invisible to GET /releases/tags/<tag>. Resolve
        # drafts through enumeration, never create one draft per parallel job.
        matches = []
        for page in range(1, 101):
            batch = call('GET', f'/releases?per_page=100&page={page}')
            assert isinstance(batch, list)
            matches.extend(x for x in batch if x['tag_name'] == tag)
            if len(batch) < 100:
                break
        else:
            raise AssertionError('Release enumeration incomplete')
        assert len(matches) <= 1, 'Ambiguous drafts require explicit recovery'
        value = matches[0] if matches else None
    if value is None:
        value = call('POST', '/releases', {'tag_name': tag, 'target_commitish': sha,
            'name': tag + ' — NONPRODUCTION REVIEW', 'draft': True, 'prerelease': True,
            'body': f'Source: `{sha}`\n\nNonproduction review only. Production readiness is NOT approved.',
            'make_latest': 'false'})
    assert value['target_commitish'] == sha and value['prerelease'] is True
    return value


def upload(value, file):
    assert file.is_file() and file.name == Path(file.name).name
    assert file.name != '.env' and not re.search(r'\.(?:sqlite|db|key|pem|p12|pfx|jks|keystore)$', file.name, re.I)
    digest = 'sha256:' + hashlib.sha256(file.read_bytes()).hexdigest()
    existing = next((a for a in value['assets'] if a['name'] == file.name), None)
    if existing:
        assert existing.get('digest') == digest, 'Never overwrite a different candidate asset'
        return existing
    assert value['draft'], 'Do not append build outputs after publication'
    from urllib.parse import urlencode
    url = value['upload_url'].split('{')[0] + '?' + urlencode({'name': file.name})
    with file.open('rb') as stream:
        result = call('POST', url, data=stream.read(), content_type='application/octet-stream')
    assert result.get('digest') == digest and result['size'] == file.stat().st_size
    return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('action', choices=['stage', 'upload', 'publish'])
    parser.add_argument('--directory', type=Path)
    parser.add_argument('--kind', choices=['android', 'web', 'native', 'windows'])
    args = parser.parse_args()
    sha, name, number, tag = source()
    value = release(tag, sha)
    if args.action == 'stage':
        assert value['draft'], 'Existing published release is immutable'
        # Save the SAME clean source before any runner-only build changes.
        file = Path(os.environ['RUNNER_TEMP']) / f'AlABER-Source-{name}-b{number}.zip'
        subprocess.run(['git', 'archive', '--format=zip', '--prefix=AlABER/', '-o', str(file), 'HEAD'], check=True)
        upload(value, file)
        output = os.environ.get('GITHUB_OUTPUT')
        if output:
            with open(output, 'a') as stream:
                stream.write(f'tag={tag}\nrelease_id={value["id"]}\nversion={name}+{number}\nbuild_name={name}\nbuild_number={number}\n')
    elif args.action == 'upload':
        assert args.directory and args.kind
        files = sorted(p for p in args.directory.iterdir() if p.is_file())
        assert files, 'No build outputs'
        metadata = {'source_commit': sha, 'version': f'{name}+{number}', 'kind': args.kind,
            'production_ready': False, 'files': {p.name: {'bytes': p.stat().st_size,
                'sha256': hashlib.sha256(p.read_bytes()).hexdigest()} for p in files}}
        manifest = args.directory / f'{args.kind}-DELIVERY-MANIFEST.json'
        manifest.write_text(json.dumps(metadata, sort_keys=True, indent=2) + '\n')
        for file in files + [manifest]:
            upload(value, file)
    else:
        assert value['draft'], 'No republish of existing assets'
        names = {a['name'] for a in value['assets']}
        required = {f'AlABER-Android-{name}-b{number}-arm64.apk', f'AlABER-Android-{name}-b{number}-armv7.apk',
            f'AlABER-Web-V26-{name}-b{number}.zip', f'AlABER-Linux-{name}-b{number}-review.tar.gz',
            f'AlABER-Source-{name}-b{number}.zip', 'android-DELIVERY-MANIFEST.json',
            'web-DELIVERY-MANIFEST.json', 'native-DELIVERY-MANIFEST.json', 'windows-DELIVERY-MANIFEST.json',
            f'AlABER-Android-{name}-b{number}.aab', f'AlABER-Windows-{name}-b{number}-review.zip'}
        assert required <= names, 'Do not publish incomplete backups'
        assets = {a['name']: a for a in value['assets']}
        for kind in ['android', 'web', 'native', 'windows']:
            asset = assets[kind + '-DELIVERY-MANIFEST.json']
            raw = subprocess.check_output(['gh', 'api', '-H', 'Accept: application/octet-stream',
                f'repos/{os.environ["GITHUB_REPOSITORY"]}/releases/assets/{asset["id"]}'])
            assert asset.get('digest') == 'sha256:' + hashlib.sha256(raw).hexdigest()
            metadata = json.loads(raw)
            assert metadata['source_commit'] == sha and metadata['version'] == f'{name}+{number}'
            assert metadata['production_ready'] is False and metadata['kind'] == kind
            for filename, props in metadata['files'].items():
                actual = assets.get(filename)
                assert actual and actual['size'] == props['bytes']
                assert actual.get('digest') == 'sha256:' + props['sha256']
        value = call('PATCH', '/releases/' + str(value['id']), {'draft': False,
            'prerelease': True, 'make_latest': 'false'})
        assert value['draft'] is False and value['prerelease'] is True
    print(json.dumps({'tag': tag, 'source_commit': sha, 'version': f'{name}+{number}',
        'draft': value['draft'], 'production_ready': False, 'url': value['html_url']}))


if __name__ == '__main__':
    main()
