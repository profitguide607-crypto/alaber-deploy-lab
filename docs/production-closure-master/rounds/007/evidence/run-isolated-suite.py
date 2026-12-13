from pathlib import Path
import subprocess,os,signal,json,time
app=Path('/home/user/proj/extracted/Alaber-A26.20.206-main/app')
out=Path('/home/user/closure007/evidence/isolated-suite'); out.mkdir(exist_ok=True)
files=sorted([*app.glob('test/core/**/*_test.dart'),*app.glob('test/features/auth/**/*_test.dart')])
results=[]
for i,p in enumerate(files):
    rel=str(p.relative_to(app)); base=out/f'{i:03d}'
    started=time.time()
    with base.with_suffix('.jsonl').open('w') as o,base.with_suffix('.stderr').open('w') as e:
        proc=subprocess.Popen(['/home/user/sdk/flutter/bin/flutter','test',rel,'--concurrency=1','--timeout=30s','--reporter=json'],cwd=app,stdout=o,stderr=e,start_new_session=True)
        timed=False
        try: code=proc.wait(timeout=75)
        except subprocess.TimeoutExpired:
            timed=True;os.killpg(proc.pid,signal.SIGTERM)
            try: proc.wait(timeout=5)
            except subprocess.TimeoutExpired: os.killpg(proc.pid,signal.SIGKILL);proc.wait()
            code=124
    counts={'success':0,'failure':0,'error':0,'skipped':0};done=None;names={};failed=[]
    for line in base.with_suffix('.jsonl').read_text().splitlines():
        try: d=json.loads(line)
        except ValueError: continue
        if d.get('type')=='testStart': names[d['test']['id']]=d['test']['name']
        if d.get('type')=='testDone' and not d.get('hidden',False):
            key='skipped' if d.get('skipped') else d.get('result','error')
            counts[key]=counts.get(key,0)+1
            if key in ('error','failure'): failed.append(names.get(d['testID'],str(d['testID'])))
        if d.get('type')=='done': done=d.get('success')
    row={'file':rel,'exit':code,'timed_out':timed,'done_success':done,'counts':counts,'failed_tests':failed,'seconds':round(time.time()-started,2)}
    results.append(row)
    (out/'progress.json').write_text(json.dumps({'completed_files':len(results),'total_files':len(files),'results':results},indent=2))
    print(i+1,len(files),code,rel,flush=True)
summary={'requested_scope':['test/core','test/features/auth'],'file_count':len(files),'completed_files':len(results),'files_failed':sum(r['exit']!=0 or r['done_success'] is not True for r in results),'results':results}
summary['exit']=0 if summary['files_failed']==0 else 1
(out/'RESULTS.json').write_text(json.dumps(summary,indent=2))
(out/'suite.exit').write_text(str(summary['exit'])+'\n')
raise SystemExit(summary['exit'])
