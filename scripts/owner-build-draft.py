"""Save owner build outputs privately WITHOUT publishing any release or application."""
from pathlib import Path
import os, json, urllib.request, urllib.parse, subprocess, hashlib
repo = os.environ['GITHUB_REPOSITORY']
token = os.environ['GH_TOKEN']
sha = subprocess.check_output(['git', 'rev-parse', 'HEAD'], text=True).strip()
assert sha == os.environ['EXPECTED_SHA']
root = Path('owner-delivery')
root.mkdir(exist_ok=True)
base = 'https://api.github.com/repos/' + repo


def request(method, url, data=None, content_type='application/json'):
    req = urllib.request.Request(url, data=data, method=method, headers={
        'Authorization': 'Bearer ' + token,
        'Accept': 'application/vnd.github+json', 'Content-Type': content_type})
    with urllib.request.urlopen(req, timeout=240) as response:
        return json.load(response)


assert request('GET', base)['private'], 'Only an access-controlled repository is allowed'
status = {
    'source_commit': sha, 'run_id': os.environ['GITHUB_RUN_ID'],
    'artifact_kind': 'owner_signed_maximum_release_candidate_NOT_PRODUCTION_ACCEPTED',
    'production_ready': False, 'production_activated': False, 'published': False,
    'production_signing_identity': 'existing_owner_R20_certificate_pinned',
    'preview_disclosure': False, 'offline_review': True,
    'no_new_server_api_provider': True, 'real_device_tested': False,
    'open_gates': ['production_configuration', 'live_transport_acceptance',
                   'actual_secure_storage_acceptance', 'deployed_host_acceptance',
                   'unimplemented_identity_and_business_integration',
                   'full_business_UI_acceptance'],
    'binary_produced': any(root.glob('*.apk')),
}
(root / 'BUILD-STATUS.json').write_text(json.dumps(status, indent=2) + '\n')
tag = 'unpublished-owner-r23-android-' + sha[:12]
releases = request('GET', base + '/releases?per_page=100')
release = next((r for r in releases if r['tag_name'] == tag), None)
if release is None:
    body = {'tag_name': tag, 'target_commitish': sha, 'draft': True, 'prerelease': True,
            'name': 'UNPUBLISHED - R23 owner-signed Android release candidate',
            'body': 'Private owner review only. NOT production accepted. No deployment, no store upload.\n'
                    'Exact source: ' + sha + '\nSee BUILD-STATUS.json for open gates.'}
    release = request('POST', base + '/releases', json.dumps(body).encode())
assert release['draft'] and release['prerelease'] and release['target_commitish'] == sha
for path in sorted(root.iterdir()):
    if not path.is_file():
        continue
    assert path.suffix in ['.txt', '.json', '.apk']
    assert not any(word in path.name.lower() for word in ['keystore', 'secret', 'password'])
    raw = path.read_bytes()
    digest = hashlib.sha256(raw).hexdigest()
    asset = request('POST', 'https://uploads.github.com/repos/' + repo + '/releases/'
                    + str(release['id']) + '/assets?name=' + urllib.parse.quote(path.name),
                    raw, 'application/octet-stream')
    assert asset['size'] == len(raw)
    assert asset.get('digest') in [None, 'sha256:' + digest]
    print(json.dumps({'asset': path.name, 'sha256': digest, 'bytes': len(raw)}))
print(json.dumps({'draft': True, 'published': False, 'release_id': release['id'],
                  'url': release['html_url'], 'source_commit': sha,
                  'binary_produced': status['binary_produced']}))
