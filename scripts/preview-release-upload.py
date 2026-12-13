"""Owner-only private draft preview assets. No public release/deploy/keystore upload."""
from pathlib import Path
import os,json,urllib.request,urllib.parse,hashlib,subprocess
repo=os.environ['GITHUB_REPOSITORY'];token=os.environ['GH_TOKEN'];rid=os.environ['PREVIEW_RELEASE_ID'];kind=os.environ['PREVIEW_KIND'];run=os.environ['GITHUB_RUN_ID'];root=Path('preview-delivery');root.mkdir(exist_ok=True)
def request(method,url,data=None,ctype='application/json'):
 req=urllib.request.Request(url,data=data,method=method,headers={'Authorization':'Bearer '+token,'Accept':'application/vnd.github+json','Content-Type':ctype,'X-GitHub-Api-Version':'2022-11-28'})
 with urllib.request.urlopen(req,timeout=240) as r:return json.load(r)
base='https://api.github.com/repos/'+repo
release=request('GET',base+'/releases/'+rid);info=request('GET',base)
assert info['private'] and release['draft'] and release['prerelease'], 'Only PRIVATE DRAFT preview destination allowed'
binaries=[p for p in root.iterdir() if p.suffix in ['.apk','.zip']]
status={'label':'Preview — Not Production','base_source':'14d8e57e73eb5d46a3869f5f7e03609d2f0e4c65','preview_source':subprocess.check_output(['git','rev-parse','HEAD'],text=True).strip(),'run_id':run,'kind':kind,'binary_produced':bool(binaries),'production_ready':False,'runtime_authority_activated':False,'P0':'mitigated_not_closed','gaps':['Live transport NOT accepted','Actual secure storage NOT accepted','Deployed host NOT accepted'],'apk_real_device_or_keystore_accepted':False,'physical_power_loss_tested':False,'windows_tested':False,'production_signing_used':False,'test_signing_only':kind=='android','previous_local_SIGKILL_root_cause':'Unproven: exit -9 alone is not an OOM proof. This runner records memory/cgroup/time diagnostics separately.'}
(root/(kind+'-PREVIEW-STATUS.json')).write_text(json.dumps(status,ensure_ascii=False,indent=2)+'\n')
records=[]
for p in sorted(root.iterdir()):
 if not p.is_file():continue
 assert p.suffix.lower() in ['.txt','.json','.zip','.apk'], 'Non-whitelisted upload type'
 assert 'keystore' not in p.name.lower() and 'secret' not in p.name.lower()
 name='preview-run-'+run+'-'+kind+'-'+p.name;raw=p.read_bytes();digest=hashlib.sha256(raw).hexdigest()
 existing=request('GET',base+'/releases/'+rid+'/assets?per_page=100');found=next((a for a in existing if a['name']==name),None)
 if found:
  assert found['size']==len(raw) and found.get('digest')=='sha256:'+digest
  asset=found
 else:
  asset=request('POST','https://uploads.github.com/repos/'+repo+'/releases/'+rid+'/assets?name='+urllib.parse.quote(name),raw,'application/octet-stream')
 assert asset['size']==len(raw)
 if asset.get('digest'):assert asset['digest']=='sha256:'+digest
 records.append({'name':name,'bytes':len(raw),'sha256':digest,'asset_id':asset['id']})
# Public hashes only, not tokens/credentials/keystore contents.
print(json.dumps({'private_draft':True,'kind':kind,'run_id':run,'binary_produced':bool(binaries),'assets':records},indent=2))
