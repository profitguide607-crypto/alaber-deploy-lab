import json,subprocess
from pathlib import Path
r=Path('/home/user/proj/extracted/Alaber-A26.20.206-main');o=Path('/home/user/closure025/evidence/refs-verification.json')
def g(*a):return subprocess.run(['git',*a],cwd=r,capture_output=True,text=True)
x=json.loads((r/'docs/R23-execution/currency-assistant-signed-candidates/evidence/REPOSITORY-CONTINUITY-AUDIT.json').read_text());checks=[]
for name,sha in x['old']['tags'].items():
 v=g('rev-parse','refs/tags/'+name).stdout.strip();checks.append({'kind':'tag','name':name,'expected':sha,'actual':v,'ok':v==sha})
for name,sha in x['old']['branches'].items():
 target='main' if name=='main' else 'refs/remotes/origin/legacy/v19-cycles-934f3183f399';v=g('rev-parse',target).stdout.strip();ok=g('merge-base','--is-ancestor',sha,'HEAD').returncode==0 if name=='main' else v==sha
 checks.append({'kind':'branch','name':name,'expected':sha,'actual':v,'ok':ok})
z={'checks':checks,'local_preservation_verified':all(c['ok'] for c in checks),'remote_current_verification':False,'remote_reason':'git ls-remote requires unavailable interactive authentication','historical_remote_evidence':'docs/R23-execution/currency-assistant-signed-candidates/evidence/REPOSITORY-CONTINUITY-AUDIT.json','no_remote_write':True};o.write_text(json.dumps(z,indent=2)+'\n');print(json.dumps(z,indent=2))
