from pathlib import Path
import hashlib,json,subprocess,os,signal,time
APP=Path('/home/user/proj/extracted/Alaber-A26.20.206-main/app')
OUT=Path('/home/user/closure011/evidence/full-suite');OUT.mkdir(parents=True,exist_ok=True)
FLUTTER='/home/user/sdk/flutter/bin/flutter'
files=sorted([*APP.glob('test/core/**/*_test.dart'),*APP.glob('test/features/auth/**/*_test.dart')])
browser=[p for p in files if "@TestOn('browser')" in p.read_text() or '@TestOn("browser")' in p.read_text()]
vm=[p for p in files if p not in browser]
head=subprocess.check_output(['git','rev-parse','HEAD'],cwd=APP,text=True).strip()
inventory={str(p.relative_to(APP)):hashlib.sha256(p.read_bytes()).hexdigest() for p in files}
(OUT/'inventory.json').write_text(json.dumps({'baseline':head,'files':inventory},indent=2)+'\n')
results={};attempts=[]
def execute(batch,platform,label):
    args=[FLUTTER,'test','--no-pub','--concurrency=1','--timeout=40s','--reporter=json']
    if platform=='chrome':args+=['--platform=chrome']
    args += [str(p.relative_to(APP)) for p in batch]
    environment=dict(os.environ)
    environment['CHROME_EXECUTABLE']='/home/user/closure011/chrome.sh'
    start=time.monotonic()
    with (OUT/f'{label}.jsonl').open('w') as stdout,(OUT/f'{label}.stderr').open('w') as stderr:
        proc=subprocess.Popen(args,cwd=APP,env=environment,stdout=stdout,stderr=stderr,start_new_session=True)
        timeout=False
        try:rc=proc.wait(timeout=360 if len(batch)>1 else 180)
        except subprocess.TimeoutExpired:
            timeout=True;os.killpg(proc.pid,signal.SIGTERM)
            try:proc.wait(timeout=10)
            except subprocess.TimeoutExpired:os.killpg(proc.pid,signal.SIGKILL);proc.wait()
            rc=124
    suites={};tests={};done=None;rows={}
    def row(p):
        return rows.setdefault(p,{'file':p,'platform':platform,'counts':{'success':0,'failure':0,'error':0,'skipped':0},'failed_tests':[],'evidence':label})
    for line in (OUT/f'{label}.jsonl').read_text().splitlines():
        try:d=json.loads(line)
        except ValueError:continue
        if d.get('type')=='suite':
            info=d['suite'];path=Path(info['path']);rel=str(path.relative_to(APP)) if path.is_absolute() else str(path)
            suites[info['id']]=rel;row(rel)
        if d.get('type')=='testStart':tests[d['test']['id']]=d['test']
        if d.get('type')=='testDone' and not d.get('hidden',False):
            t=tests.get(d['testID']);p=suites.get(t['suiteID']) if t else None
            if p:
                result='skipped' if d.get('skipped') else d.get('result','error')
                row(p)['counts'][result]+=1
                if result in ('failure','error'):row(p)['failed_tests'].append(t['name'])
        if d.get('type')=='done':done=d.get('success')
    expected={str(p.relative_to(APP)) for p in batch}
    good=rc==0 and done is True and expected==set(rows)
    for p in expected:
        r=row(p);r.update(exit=rc,done_success=done,execution_complete=p in suites.values() and done is not None,timed_out=timeout)
    attempt={'label':label,'command':args,'exit':rc,'done_success':done,'timed_out':timeout,'seconds':round(time.monotonic()-start,2),'coverage_matches':expected==set(rows),'accepted':good}
    attempts.append(attempt)
    (OUT/f'{label}.exit').write_text(str(rc)+'\n')
    return good,rows

def save():
    values=[results[k] for k in sorted(results)]
    progress={'baseline':head,'scope':['test/core','test/features/auth'],'requested_files':len(files),'completed_files':len(values),'results':values,'attempts':attempts}
    (OUT/'progress.json').write_text(json.dumps(progress,indent=2)+'\n')

for n in range(0,len(vm),8):
    batch=vm[n:n+8];label=f'vm-{n//8:02d}'
    ok,rows=execute(batch,'vm',label)
    if ok:results.update(rows)
    else:
        for j,p in enumerate(batch):
            _,isolated=execute([p],'vm',f'{label}-isolated-{j:02d}');results.update(isolated)
    save();print(f'{len(results)}/{len(files)} completed after {label}',flush=True)
for i,p in enumerate(browser):
    _,rows=execute([p],'chrome',f'chrome-{i:02d}');results.update(rows);save()
values=[results[k] for k in sorted(results)]
failed=[r for r in values if r['exit']!=0 or r['done_success'] is not True or not r['execution_complete']]
counts={k:sum(r['counts'][k] for r in values) for k in ('success','failure','error','skipped')}
unchanged=all(hashlib.sha256(p.read_bytes()).hexdigest()==inventory[str(p.relative_to(APP))] for p in files)
code=0 if len(values)==len(files) and not failed and unchanged else 1
summary={'baseline':head,'scope':['test/core','test/features/auth'],'file_count':len(files),'completed_files':len(values),'vm_files':len(vm),'chrome_files':len(browser),'counts':counts,'failed_files':failed,'test_sources_unchanged':unchanged,'exit':code,'results':values,'attempts':attempts,'excluded_files':[]}
(OUT/'RESULTS.json').write_text(json.dumps(summary,indent=2)+'\n');(OUT/'suite.exit').write_text(str(code)+'\n')
print(json.dumps({k:summary[k] for k in ('file_count','completed_files','counts','exit')}),flush=True)
raise SystemExit(code)
