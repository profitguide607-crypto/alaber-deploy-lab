from pathlib import Path
import subprocess, os, json, time
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main'); E=Path('/home/user/closure011/evidence'); A=R/'app'
while not (E/'full-suite/RESULTS.json').exists(): time.sleep(3)
assert json.loads((E/'full-suite/RESULTS.json').read_text())['exit']==0
F='/home/user/sdk/flutter/bin/flutter'; Dart='/home/user/sdk/flutter/bin/dart'
files=['test/core/guest_authority_live_http_readonly_test.dart','test/core/native_identity_live_http_readonly_test.dart','test/core/native_permission_reconcile_live_readonly_test.dart']
env=dict(os.environ,ALABER_RUN_GUEST_LIVE_HTTP='1',ALABER_RUN_NATIVE_IDENTITY_HTTP='1')
commands=[('optin-loopback',[F,'test','--no-pub','--concurrency=1','--reporter=json',*files],env),('analyze-final',[F,'analyze','--no-pub'],dict(os.environ)),('format-final',[Dart,'format','--output=none','--set-exit-if-changed','lib/modules/messaging/infrastructure/messaging_provider.dart','test/core/messaging_transport_boundary_readonly_test.dart'],dict(os.environ))]
for name,args,environ in commands:
    with (E/(name+('.jsonl' if name=='optin-loopback' else '.log'))).open('w') as out, (E/(name+'.stderr')).open('w') as err:
        p=subprocess.run(args,cwd=A,env=environ,stdout=out,stderr=err,timeout=300)
    (E/(name+'.exit')).write_text(str(p.returncode)+'\n');print(name,p.returncode,flush=True)
    if p.returncode: raise SystemExit(p.returncode)
rows={};suites={};tests={};done=None
for line in (E/'optin-loopback.jsonl').read_text().splitlines():
    try:d=json.loads(line)
    except ValueError:continue
    if d.get('type')=='suite':
        s=d['suite'];path=Path(s['path']);rel=str(path.relative_to(A)) if path.is_absolute() else str(path)
        suites[s['id']]=rel;rows[rel]={'file':rel,'platform':'vm','counts':dict(success=0,failure=0,error=0,skipped=0),'failed_tests':[],'evidence':'optin-loopback','exit':0,'done_success':True,'execution_complete':True,'timed_out':False}
    if d.get('type')=='testStart':tests[d['test']['id']]=d['test']
    if d.get('type')=='testDone' and not d.get('hidden',False):
        t=tests[d['testID']];r=rows[suites[t['suiteID']]];result='skipped' if d.get('skipped') else d['result'];r['counts'][result]+=1
        if result in ('failure','error'):r['failed_tests'].append(t['name'])
    if d.get('type')=='done':done=d['success']
assert done is True and set(rows)==set(files)
assert all(r['counts']['failure']==r['counts']['error']==r['counts']['skipped']==0 for r in rows.values())
summary=json.loads((E/'full-suite/RESULTS.json').read_text())
base_counts=summary['counts'].copy(); merged={r['file']:r for r in summary['results']};merged.update(rows)
summary['results']=[merged[k] for k in sorted(merged)]
summary['counts']={k:sum(r['counts'][k] for r in merged.values()) for k in ('success','failure','error','skipped')}
summary['default_run_counts']=base_counts
summary['method']='Full 128-file VM/Chrome run followed by optional loopback replay of three files; each file counted once, using optional-enabled results for those three files.'
summary['supplemental_loopback']={'exit':0,'files':files,'counts':{k:sum(r['counts'][k] for r in rows.values()) for k in ('success','failure','error','skipped')},'disposable_identity_databases_only':True,'approved_external_host_acceptance':False}
summary['supplemental_log']='optin-loopback.jsonl'
(E/'FINAL-SUITE-SUMMARY.json').write_text(json.dumps(summary,indent=2)+'\n')
print(json.dumps({'final_counts':summary['counts'],'files':summary['file_count'],'exit':summary['exit']}),flush=True)
