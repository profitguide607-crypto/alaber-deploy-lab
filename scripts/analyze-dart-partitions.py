from pathlib import Path
import fnmatch,hashlib,json,queue,subprocess,threading,time
import argparse,sys
parser=argparse.ArgumentParser(description='Memory-bounded complete Dart file coverage; not a flutter analyze CLI pass')
parser.add_argument('--dart-sdk',required=True,type=Path)
parser.add_argument('--output-dir',required=True,type=Path)
args=parser.parse_args()
R=Path(__file__).resolve().parents[1];A=R/'app';E=args.output_dir.resolve();E.mkdir(parents=True,exist_ok=True)
D=args.dart_sdk.resolve();BASE=subprocess.check_output(['git','rev-parse','HEAD'],cwd=R,text=True).strip()
options=(A/'analysis_options.yaml').read_bytes();exclusions=[line.strip()[2:] for line in options.decode().splitlines()if line.startswith('    - ')]
raw=subprocess.check_output(['git','ls-files','-co','--exclude-standard','-z','--','app'],cwd=R).decode().split('\0')
files=sorted({p[4:]for p in raw if p.endswith('.dart')});excluded=[p for p in files if any(fnmatch.fnmatch(p,glob)for glob in exclusions)];roots=[p for p in files if p not in excluded]
inventory={'base_commit':BASE,'scope':'ALL_TRACKED_AND_NONIGNORED_UNTRACKED_DART_FILES_EXCEPT_UNCHANGED_ANALYSIS_OPTIONS_EXCLUSIONS','analysis_options_sha256':hashlib.sha256(options).hexdigest(),'analysis_options_exclusions':exclusions,'source_files':[{'path':p,'sha256':hashlib.sha256((A/p).read_bytes()).hexdigest()}for p in roots],'excluded_files':excluded,'flutter_cli_analyze_passed':False}
(E/'INVENTORY.json').write_text(json.dumps(inventory,indent=2)+'\n')
def analyze(batch,index):
 child=subprocess.Popen([str(D/'bin/dart'),'--old_gen_heap_size=1150',str(D/'bin/snapshots/analysis_server.dart.snapshot'),'--disable-server-feature-completion','--disable-server-feature-search'],cwd=A,stdin=subprocess.PIPE,stdout=subprocess.PIPE,stderr=subprocess.PIPE,text=True,bufsize=1)
 q=queue.Queue();errs={};stderr=[]
 def reader(pipe,channel):
  for line in pipe:q.put((channel,line.rstrip()))
 for pipe,channel in [(child.stdout,'out'),(child.stderr,'err')]:threading.Thread(target=reader,args=(pipe,channel),daemon=True).start()
 def send(i,method,params):child.stdin.write(json.dumps({'id':str(i),'method':method,'params':params})+'\n');child.stdin.flush()
 send(1,'server.setSubscriptions',{'subscriptions':['STATUS']});send(2,'analysis.setAnalysisRoots',{'included':[str(A/p)for p in batch],'excluded':[]})
 start=time.monotonic();accepted=busy=completed=False
 while time.monotonic()-start<100:
  try:channel,line=q.get(timeout=1)
  except queue.Empty:
   if child.poll()is not None:break
   continue
  if channel=='err':stderr.append(line);continue
  try:msg=json.loads(line)
  except json.JSONDecodeError:continue
  if msg.get('id')=='2':
   if 'error'in msg:stderr.append(json.dumps(msg));break
   accepted=True
  if msg.get('event')=='analysis.errors':errs[msg['params']['file']]=msg['params']['errors']
  if msg.get('event')=='server.status':
   state=msg['params'].get('analysis',{}).get('isAnalyzing')
   if state is True:busy=True
   if state is False and busy and accepted:completed=True;break
 if child.poll()is None:
  send(3,'server.shutdown',{})
  try:child.wait(timeout=12)
  except subprocess.TimeoutExpired:child.kill();child.wait()
 flat=[{'file':str(Path(path).relative_to(A)),**e}for path,items in sorted(errs.items())for e in items if Path(path).is_relative_to(A)]
 covered={str(Path(p).relative_to(A))for p in errs if Path(p).is_relative_to(A)}
 report={'index':index,'requested_roots':batch,'completed':completed,'exit_code':child.returncode,'diagnostics':flat,'roots_with_error_events':sorted(covered.intersection(batch)),'roots_without_error_events':sorted(set(batch)-covered),'seconds':round(time.monotonic()-start,2),'stderr_tail':stderr[-12:]}
 (E/f'partition-{index:02}.json').write_text(json.dumps(report,indent=2)+'\n');return report
reports=[]
for index,start in enumerate(range(0,len(roots),80),1):
 report=analyze(roots[start:start+80],index);reports.append(report)
 print(json.dumps({'partition':index,'roots':len(report['requested_roots']),'completed':report['completed'],'exit_code':report['exit_code'],'diagnostics':len(report['diagnostics']),'roots_without_events':len(report['roots_without_error_events'])}),flush=True)
 if not report['completed']or report['exit_code']!=0:break
all_diagnostics={}
for report in reports:
 for d in report['diagnostics']:all_diagnostics[(d['file'],d['location']['offset'],d['code'])]=d
diagnostics=list(all_diagnostics.values());by={}
for d in diagnostics:by[d['code']]=by.get(d['code'],0)+1
requested={p for report in reports for p in report['requested_roots']};all_completed=all(r['completed']and r['exit_code']==0 for r in reports)
current_raw=subprocess.check_output(['git','ls-files','-co','--exclude-standard','-z','--','app'],cwd=R).decode().split('\0')
current_files=sorted({p[4:] for p in current_raw if p.endswith('.dart')})
unchanged=current_files==files and hashlib.sha256((A/'analysis_options.yaml').read_bytes()).hexdigest()==inventory['analysis_options_sha256']and all(hashlib.sha256((A/p['path']).read_bytes()).hexdigest()==p['sha256']for p in inventory['source_files'])
summary={'scope':inventory['scope'],'base_commit':BASE,'inventory_files':len(roots),'excluded_files_count':len(excluded),'partition_count':len(reports),'requested_files':len(requested),'all_inventory_requested':set(roots)==requested,'all_partitions_completed':all_completed,'source_and_analysis_options_unchanged':unchanged,'diagnostics_count':len(diagnostics),'diagnostics_by_code':by,'diagnostics':diagnostics,'all_roots_have_diagnostic_events':all(not r['roots_without_error_events'] for r in reports),'flutter_cli_analyze_passed':False,'production_ready':False}
(E/'SUMMARY.json').write_text(json.dumps(summary,indent=2)+'\n');print(json.dumps({k:v for k,v in summary.items()if k!='diagnostics'},indent=2),flush=True)

passed=bool(roots)and summary['all_inventory_requested']and summary['all_partitions_completed']and summary['all_roots_have_diagnostic_events']and summary['source_and_analysis_options_unchanged']and not diagnostics
sys.exit(0 if passed else 1)
