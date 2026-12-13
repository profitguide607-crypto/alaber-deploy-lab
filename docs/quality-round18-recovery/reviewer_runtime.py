from pathlib import Path
from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
from functools import partial
from threading import Thread
from playwright.sync_api import sync_playwright
import hashlib,json,time,re,sys
O=Path('/home/user/round18-recovery');WEB=O/'ui-web-o1';P=Path('/home/user/round18-integration/browser-isolated');SOURCE=Path('/home/user/round16/browser-profile/Default/IndexedDB');ORIGIN='http://127.0.0.1:18617';STATIC='http://127.0.0.1:18626'
def fingerprints():return {str(p.relative_to(SOURCE)):hashlib.sha256(p.read_bytes()).hexdigest() for p in SOURCE.rglob('*') if p.is_file()}
before=fingerprints();expected=hashlib.sha256((WEB/'main.dart.js').read_bytes()).hexdigest();(O/'ui').mkdir(exist_ok=True)
class Handler(SimpleHTTPRequestHandler):
 def end_headers(self):
  self.send_header('Cross-Origin-Opener-Policy','same-origin');self.send_header('Cross-Origin-Embedder-Policy','require-corp');self.send_header('Cache-Control','no-store');super().end_headers()
 def log_message(self,*a):pass
Handler.extensions_map.update({'.wasm':'application/wasm','.js':'text/javascript'})
server=ThreadingHTTPServer(('127.0.0.1',18626),partial(Handler,directory=str(WEB)));Thread(target=server.serve_forever,daemon=True).start()
result={'source_commit':'e36d467','existing_isolated_profile':True,'expected_js_sha256':expected,'loaded_js_verified':False,'financial_actions':0,'gate_accepted':False};context=None
try:
 with sync_playwright() as p:
  context=p.chromium.launch_persistent_context(str(P),headless=True,args=['--no-sandbox'],viewport={'width':1440,'height':1800},service_workers='block',accept_downloads=True)
  def route(r):
   if r.request.url.startswith(ORIGIN+'/'):
    response=r.fetch(url=r.request.url.replace(ORIGIN,STATIC,1))
    if '/main.dart.js' in r.request.url:result['loaded_js_verified']=hashlib.sha256(response.body()).hexdigest()==expected
    r.fulfill(response=response)
   elif r.request.url.startswith(('data:','blob:')):r.continue_()
   else:r.abort()
  context.route('**/*',route)
  for pg in context.pages:pg.close()
  page=context.new_page();page.set_default_timeout(12000);errors=[];page.on('pageerror',lambda e:errors.append(str(e).split('\n')[0][:140]))
  def snap(name):
   text=page.locator('body').aria_snapshot();(O/'ui'/f'{name}.txt').write_text(text)
   masks=[q for q in [page.get_by_role('textbox',name='اسم المستخدم',exact=True),page.get_by_role('textbox',name='كلمة المرور',exact=True)] if q.count()]
   page.screenshot(path=str(O/'ui'/f'{name}.png'),mask=masks);print(name+'\n'+text,flush=True);return text
  def click(name):page.get_by_role('button',name=name,exact=True).click();page.wait_for_timeout(500)
  start=time.monotonic();page.goto(ORIGIN+'/#/sign-in',wait_until='domcontentloaded',timeout=30000)
  for _ in range(60):
   page.wait_for_timeout(500);page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
   if page.get_by_role('button',name='تسجيل الدخول',exact=True).count():break
  result['sign_in_ready_seconds']=round(time.monotonic()-start,2)
  text=snap('startup-with-batched-vfs-o1');assert 'تجاوز فتح مساحة العمل' not in text and 'session_startup_stage:' not in text,'Workspace not ready'
  secret=json.loads(Path('/home/user/r18-isolated-reviewer-secret.json').read_text())
  for name,value in [('اسم المستخدم',secret['email']),('كلمة المرور',secret['password'])]:
   f=page.get_by_role('textbox',name=name,exact=True);f.click();page.keyboard.press('Control+A');page.keyboard.insert_text(value);page.keyboard.press('Tab');page.wait_for_timeout(200)
  assert page.get_by_role('textbox',name='كلمة المرور',exact=True).input_value()==secret['password']
  verify_start=time.monotonic();click('تسجيل الدخول')
  for _ in range(35):
   page.wait_for_timeout(2000)
   state=page.locator('body').aria_snapshot()
   result['latest_stage']=re.findall(r'session_startup_stage:([A-Za-z]+)',state)
   if not page.get_by_role('textbox',name='كلمة المرور',exact=True).count() or ('بيانات الدخول غير صحيحة' in state):break
  result['credential_wait_seconds']=round(time.monotonic()-verify_start,2)
  password=page.get_by_role('textbox',name='كلمة المرور',exact=True)
  if password.count():
   state=page.locator('body').aria_snapshot().replace(secret['password'],'[REDACTED]');(O/'ui'/'reviewer-o1-auth-state-redacted.txt').write_text(state)
   result['authentication_error_visible']=('غير صحيحة' in state or 'invalid' in state)
   password.click();page.keyboard.press('Control+A');page.keyboard.press('Backspace');page.keyboard.press('Tab');snap('reviewer-login-o1-failure-redacted');raise AssertionError('Reviewer authentication not verified')
  result['reviewer_authenticated']=True
  page.goto(ORIGIN+'/#/admin/order-management',wait_until='domcontentloaded');page.wait_for_timeout(2000)
  snap('independent-reviewer-orders');click('الضمان والمرتجعات');snap('independent-reviewer-refund-panel')
  result['page_errors']=errors
  context.close();context=None
except Exception as e:result['exception_class']=type(e).__name__;result['exception_detail_safe']=str(e)[:120] if isinstance(e,AssertionError) else 'See runtime stage; no secrets logged'
finally:
 if context:
  try:context.close()
  except Exception:pass
 server.shutdown();server.server_close();result['original_indexeddb_unchanged']=before==fingerprints();(O/'reviewer-runtime-o1-result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print(json.dumps(result,ensure_ascii=False,indent=2),flush=True)
