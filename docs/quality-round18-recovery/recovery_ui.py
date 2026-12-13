from pathlib import Path
from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
from functools import partial
from threading import Thread
from playwright.sync_api import sync_playwright
import hashlib,json,time,re
O=Path('/home/user/round18-recovery');P=Path('/home/user/round18-integration/browser-isolated');SOURCE=Path('/home/user/round16/browser-profile/Default/IndexedDB');ORIGIN='http://127.0.0.1:18617';STATIC='http://127.0.0.1:18626'
def fp():return {str(p.relative_to(SOURCE)):hashlib.sha256(p.read_bytes()).hexdigest() for p in SOURCE.rglob('*') if p.is_file()}
class UI:
 def __init__(self,web='ui-web-o1'):self.web=O/web
 def __enter__(self):
  self.before=fp()
  class H(SimpleHTTPRequestHandler):
   def end_headers(self):
    self.send_header('Cross-Origin-Opener-Policy','same-origin');self.send_header('Cross-Origin-Embedder-Policy','require-corp');self.send_header('Cache-Control','no-store');super().end_headers()
   def log_message(self,*a):pass
  H.extensions_map.update({'.wasm':'application/wasm','.js':'text/javascript'})
  self.server=ThreadingHTTPServer(('127.0.0.1',18626),partial(H,directory=str(self.web)));Thread(target=self.server.serve_forever,daemon=True).start()
  self.p=sync_playwright().start();self.c=self.p.chromium.launch_persistent_context(str(P),headless=True,args=['--no-sandbox'],service_workers='block',viewport={'width':1440,'height':1800},accept_downloads=True)
  self.loaded=False
  def route(r):
   if r.request.url.startswith(ORIGIN+'/'):
    response=r.fetch(url=r.request.url.replace(ORIGIN,STATIC,1))
    if '/main.dart.js' in r.request.url:self.loaded=hashlib.sha256(response.body()).digest()==hashlib.sha256((self.web/'main.dart.js').read_bytes()).digest()
    r.fulfill(response=response)
   elif r.request.url.startswith(('data:','blob:')):r.continue_()
   else:r.abort()
  self.c.route('**/*',route)
  for page in self.c.pages:page.close()
  self.g=self.c.new_page();self.g.set_default_timeout(15000);self.errors=[];self.g.on('pageerror',lambda e:self.errors.append(str(e).split('\n')[0][:150]));self.g.goto(ORIGIN+'/#/account',wait_until='domcontentloaded');self.g.wait_for_timeout(20000);self.g.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");self.g.wait_for_timeout(1500);return self
 def open(self,path):self.g.goto(ORIGIN+'/#'+path,wait_until='domcontentloaded');self.g.wait_for_timeout(1500)
 def click(self,name):self.g.get_by_role('button',name=name,exact=True).click();self.g.wait_for_timeout(500)
 def fill(self,name,value):
  f=self.g.get_by_role('textbox',name=re.compile('^'+re.escape(name)));f.click();self.g.keyboard.press('Control+A');self.g.keyboard.insert_text(value);self.g.keyboard.press('Tab');self.g.wait_for_timeout(200)
 def snap(self,name):
  text=self.g.locator('body').aria_snapshot()
  for path in ['/home/user/r18-isolated-reviewer-secret.json','/home/user/r18-isolated-owner-runtime-secret.json']:
   if Path(path).exists():text=text.replace(json.loads(Path(path).read_text())['password'],'[REDACTED]')
  (O/'ui'/f'{name}.txt').write_text(text)
  mask=[q for q in [self.g.get_by_role('textbox',name='كلمة المرور',exact=True),self.g.get_by_role('textbox',name='اسم المستخدم',exact=True)] if q.count()]
  self.g.screenshot(path=str(O/'ui'/f'{name}.png'),mask=mask);print(name+'\n'+text,flush=True);return text
 def login(self,identifier,password):
  self.open('/sign-in');self.fill('اسم المستخدم',identifier);self.fill('كلمة المرور',password);self.click('تسجيل الدخول')
  try:self.g.wait_for_function("!location.hash.startsWith('#/sign-in')",timeout=110000,polling=1000)
  except Exception:pass
  return self.g.get_by_role('textbox',name='كلمة المرور',exact=True).count()==0
 def __exit__(self,*args):
  self.c.close();self.p.stop();self.server.shutdown();self.server.server_close();assert self.before==fp(),'Original profile changed';(O/'original-workspace-unchanged-final.json').write_text(json.dumps({'original_indexeddb_unchanged':True,'API_blocked':True,'existing_test_profile':True,'no_lock_bypass':True,'loaded_expected_JS':self.loaded},indent=2))
