from pathlib import Path
from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
from functools import partial
from threading import Thread
from playwright.sync_api import sync_playwright
import hashlib,json,subprocess,time,re
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main');O=Path('/home/user/round18-analytics');WEB=O/'ui-web-final';P=Path('/home/user/round18-integration/browser-isolated');SOURCE=Path('/home/user/round16/browser-profile/Default/IndexedDB')
ORIGIN='http://127.0.0.1:18617';STATIC='http://127.0.0.1:18625'
def fingerprints():return {str(p.relative_to(SOURCE)):hashlib.sha256(p.read_bytes()).hexdigest() for p in SOURCE.rglob('*') if p.is_file()}
before=fingerprints();expected=hashlib.sha256((WEB/'main.dart.js').read_bytes()).hexdigest()
class Handler(SimpleHTTPRequestHandler):
 def end_headers(self):
  self.send_header('Cross-Origin-Opener-Policy','same-origin');self.send_header('Cross-Origin-Embedder-Policy','require-corp');self.send_header('Cache-Control','no-store');super().end_headers()
 def log_message(self,*a):pass
Handler.extensions_map.update({'.wasm':'application/wasm','.js':'text/javascript'})
server=ThreadingHTTPServer(('127.0.0.1',18625),partial(Handler,directory=str(WEB)));Thread(target=server.serve_forever,daemon=True).start()
result={'source_commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=R,text=True).strip(),'test':'full-app bounded-open failure visibility, no sign-in or financial actions','existing_isolated_profile':True,'service_workers':'blocked_for_preview_cache_isolation_not_workspace_lock_bypass','expected_main_js_sha256':expected,'loaded_main_js_verified':False,'observations':[],'financial_actions_executed':0,'credentials_read_or_entered':False,'refund_reservation_225_YER_changed':False,'G5_2_repeated':False,'gate_acceptance':False};context=None
try:
 with sync_playwright() as p:
  assert P.exists()
  context=p.chromium.launch_persistent_context(str(P),headless=True,args=['--no-sandbox'],viewport={'width':1440,'height':1100},service_workers='block')
  def route(r):
   if r.request.url.startswith(ORIGIN+'/'):
    response=r.fetch(url=r.request.url.replace(ORIGIN,STATIC,1))
    if '/main.dart.js' in r.request.url:
     result['served_main_js_sha256']=hashlib.sha256(response.body()).hexdigest()
     result['loaded_main_js_verified']=result['served_main_js_sha256']==expected
    r.fulfill(response=response)
   elif r.request.url.startswith(('data:','blob:')):r.continue_()
   else:r.abort()
  context.route('**/*',route)
  for page in context.pages:page.close()
  page=context.new_page();errors=[];page.on('pageerror',lambda e:errors.append(str(e).split('\n')[0][:180]))
  page.goto(ORIGIN+'/#/sign-in',wait_until='domcontentloaded',timeout=30000)
  page.wait_for_timeout(10000);page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
  start=time.monotonic()
  for _ in range(22):
   page.wait_for_timeout(5000)
   snapshot=page.locator('body').aria_snapshot()
   stages=sorted(set(re.findall(r'session_startup_stage:([A-Za-z]+)',snapshot)))
   result['observations'].append({'seconds':round(time.monotonic()-start,1),'stages':stages,'sign_in_button_count':page.get_by_role('button',name='تسجيل الدخول',exact=True).count(),'hash':page.evaluate('location.hash')})
   result['safe_timeout_message_visible']=page.get_by_text('تجاوز فتح مساحة العمل المهلة الآمنة',exact=False).count()>0
   if result['safe_timeout_message_visible'] or result['observations'][-1]['sign_in_button_count']>0:break
  result['database_metadata']=page.evaluate('async () => (await indexedDB.databases()).map(d=>({name:d.name,version:d.version}))')
  result['wasm_resource_count']=page.evaluate('performance.getEntriesByType("resource").filter(x=>x.name.includes("sqlite3.wasm")).length')
  result['no_alternate_database_observed']=all(d['name']=='alaber_read_cache' for d in result['database_metadata'])
  result['runtime_safe_failure_verified']=result.get('safe_timeout_message_visible',False) and result['loaded_main_js_verified'] and result['no_alternate_database_observed']
  result['runtime_safe_failure_verified']=result.get('runtime_safe_failure_verified',False) and not errors
  result['page_errors']=errors
  result['final_stages']=result['observations'][-1]['stages']
  mask=[v for v in [page.get_by_role('textbox',name='اسم المستخدم',exact=True),page.get_by_role('textbox',name='كلمة المرور',exact=True)] if v.count()]
  page.screenshot(path=str(O/'final-runtime-masked.png'),mask=mask)
  context.close();context=None
except Exception as e:result['exception_class']=type(e).__name__
finally:
 if context:
  try:context.close()
  except Exception:pass
 server.shutdown();server.server_close();result['original_indexeddb_unchanged']=before==fingerprints()
 (O/'final-runtime-result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(result,ensure_ascii=False,indent=2),flush=True)
