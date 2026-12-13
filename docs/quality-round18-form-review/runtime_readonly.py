from pathlib import Path
from functools import partial
from threading import Thread
from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
from playwright.sync_api import sync_playwright
import hashlib,json,time,re
O=Path('/home/user/round18-form-review');WEB=O/'ui-web-final';PROFILE=Path('/home/user/round18-integration/browser-isolated');ORIGINAL=Path('/home/user/round16/browser-profile/Default/IndexedDB')
ORIGIN='http://127.0.0.1:18617';STATIC='http://127.0.0.1:18626'
(O/'ui').mkdir(exist_ok=True)
def fingerprints():return {str(p.relative_to(ORIGINAL)):hashlib.sha256(p.read_bytes()).hexdigest() for p in ORIGINAL.rglob('*') if p.is_file()}
before=fingerprints();expected=hashlib.sha256((WEB/'main.dart.js').read_bytes()).hexdigest()
class Handler(SimpleHTTPRequestHandler):
 def end_headers(self):
  for k,v in [('Cross-Origin-Opener-Policy','same-origin'),('Cross-Origin-Embedder-Policy','require-corp'),('Cache-Control','no-store')]:self.send_header(k,v)
  super().end_headers()
 def log_message(self,*args):pass
Handler.extensions_map.update({'.wasm':'application/wasm','.js':'text/javascript'})
server=ThreadingHTTPServer(('127.0.0.1',18626),partial(Handler,directory=str(WEB)));Thread(target=server.serve_forever,daemon=True).start()
result={'source_commit':(O/'implementation-commit.txt').read_text().strip(),'preview_only':True,'expected_js_sha256':expected,'loaded_js_verified':False,'existing_isolated_profile':True,'production_runtime':False,'new_orders':0,'financial_actions':0,'role_grants':0,'credential_resets':0,'G5_2_rerun':False,'gate_accepted':False,'routes':{},'page_errors':[],'non_static_requests_blocked':0}
context=None
try:
 with sync_playwright() as p:
  context=p.chromium.launch_persistent_context(str(PROFILE),headless=True,args=['--no-sandbox'],viewport={'width':1440,'height':1600},service_workers='block')
  def route(r):
   url=r.request.url
   if url.startswith(ORIGIN+'/') and r.request.method=='GET':
    response=r.fetch(url=url.replace(ORIGIN,STATIC,1))
    if '/main.dart.js' in url:result['loaded_js_verified']=hashlib.sha256(response.body()).hexdigest()==expected
    r.fulfill(response=response)
   elif url.startswith(('data:','blob:')):r.continue_()
   else:result['non_static_requests_blocked']+=1;r.abort()
  context.route('**/*',route)
  for old in context.pages:old.close()
  page=context.new_page();page.set_default_timeout(10000)
  page.on('pageerror',lambda e:result['page_errors'].append(str(e).split('\n')[0][:180]))
  def semantics():
   page.evaluate("document.querySelector('flt-semantics-placeholder')?.click()")
   return page.locator('body').aria_snapshot()
  def snapshot(name):
   text=semantics()
   # No sign-in credentials may be persisted in screenshots, text, or logs.
   for value in secrets_to_redact:
    if value:text=text.replace(value,'[REDACTED]')
   (O/'ui'/f'{name}.txt').write_text(text)
   masks=[q for q in [page.get_by_role('textbox',name='اسم المستخدم',exact=True),page.get_by_role('textbox',name='كلمة المرور',exact=True)] if q.count()]
   page.screenshot(path=str(O/'ui'/f'{name}.png'),mask=masks)
   return text
  secrets_to_redact=[]
  start=time.monotonic();page.goto(ORIGIN+'/#/account',wait_until='domcontentloaded')
  text=''
  for _ in range(110):
   page.wait_for_timeout(500);text=semantics()
   if ('تسجيل الدخول' in text and 'كلمة المرور' in text) or 'تسجيل الخروج' in text:break
   if 'تجاوز فتح مساحة العمل' in text:break
  result['initial_ready_seconds']=round(time.monotonic()-start,2)
  if 'كلمة المرور' in text and 'تسجيل الدخول' in text:
   secret=json.loads(Path('/home/user/r18-isolated-reviewer-secret.json').read_text())
   secrets_to_redact=[secret['password'],secret['email']]
   for label,value in [('اسم المستخدم',secret['email']),('كلمة المرور',secret['password'])]:
    field=page.get_by_role('textbox',name=label,exact=True)
    field.click();page.keyboard.press('Control+A');page.keyboard.insert_text(value);page.keyboard.press('Tab')
   started=time.monotonic();page.get_by_role('button',name='تسجيل الدخول',exact=True).click()
   for _ in range(85):
    page.wait_for_timeout(1000);text=semantics()
    if 'كلمة المرور' not in text or 'بيانات الدخول غير صحيحة' in text:break
   result['one_reviewer_authentication_attempt']=True
   result['auth_wait_seconds']=round(time.monotonic()-started,2)
   if page.get_by_role('textbox',name='كلمة المرور',exact=True).count():
    field=page.get_by_role('textbox',name='كلمة المرور',exact=True);field.click();page.keyboard.press('Control+A');page.keyboard.press('Backspace');page.keyboard.press('Tab')
    snapshot('reviewer-auth-not-verified')
    raise AssertionError('Existing reviewer authentication not verified; no owner credential attempt permitted')
  result['reviewer_authenticated']='كلمة المرور' not in text and 'تجاوز فتح مساحة العمل' not in text
  assert result['reviewer_authenticated'],'Workspace/session not ready'
  def go(path):
   page.evaluate('(path)=>location.hash=path',path);page.wait_for_timeout(1800);semantics();page.wait_for_timeout(500)
  for name,path in [('account','/account'),('orders','/admin/order-management'),('reports','/admin/reports'),('currencies','/admin/currencies'),('catalog','/admin/catalog'),('company-profile','/admin/company-profile')]:
   go(path);text=snapshot(name)
   result['routes'][name]={'path':path,'actual_url_fragment':page.url.split('#')[-1],'requested_route_entered':page.url.split('#')[-1]==path,'redirected_to_account':path!='/account' and page.url.split('#')[-1]=='/account','denied_visible':any(x in text for x in ['ليس لديك صلاحية','غير مصرح','لا تملك صلاحية']),'order_ORD_0001_visible':'ORD-0001' in text,'ui_chars':len(text),'loading_visible':'progressbar' in text}
   if name=='account':
    result['account_logout_buttons']=len(re.findall('button "تسجيل الخروج"',text))
   if name=='orders' and page.get_by_role('button',name='الضمان والمرتجعات',exact=True).count():
    page.get_by_role('button',name='الضمان والمرتجعات',exact=True).click();page.wait_for_timeout(1200);refund=snapshot('existing-refund-readonly')
    result['refund_readonly_text_available']=True
    result['refund_reserved_225_visible']=bool(re.search(r'محجوز[^\n]*225',refund))
    result['refund_permission_block_visible']='عرض تسوية الرصيد يتطلب صلاحيات' in refund
    result['225_refers_to_return_not_verified_reservation']='225 YER تم الاستلام والترحيل' in refund
    result['reservation_amount_not_visible_under_current_permissions']=not result['refund_reserved_225_visible']
    # Merely read, never press reservation/review/payout/posting controls.
    if page.get_by_role('button',name='إغلاق',exact=True).count():page.get_by_role('button',name='إغلاق',exact=True).click()
  go('/account');page.set_viewport_size({'width':390,'height':1100});page.wait_for_timeout(1200);snapshot('account-mobile')
  result['full_app_readonly_observation_complete']=True
  context.close();context=None
except Exception as e:
 result['exception_class']=type(e).__name__
 result['exception_safe']=str(e)[:180] if isinstance(e,AssertionError) else 'Runtime observation stopped; see redacted UI evidence.'
finally:
 if context:
  try:context.close()
  except Exception:pass
 server.shutdown();server.server_close()
 result['original_indexeddb_unchanged']=before==fingerprints()
 (O/'runtime-readonly-result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
 print(json.dumps(result,ensure_ascii=False,indent=2),flush=True)
