from pathlib import Path
import json,sys,hashlib,requests
from urllib.parse import urlparse
from playwright.sync_api import sync_playwright
O=Path('/home/user/round18-build-stage')
url=sys.argv[1].rstrip('/')+'/'
label=sys.argv[2]
expected=json.loads((O/'web-release-manifest.json').read_text())
r=requests.get(url+'release.json',timeout=45);r.raise_for_status();remote=r.json()
assert remote['main_js_sha256']==expected['main_js_sha256']
js=requests.get(url+'main.dart.js?v='+expected['release'],timeout=90);js.raise_for_status()
assert hashlib.sha256(js.content).hexdigest()==expected['main_js_sha256']
results=[]
with sync_playwright() as p:
 browser=p.chromium.launch(executable_path='/home/user/.cache/ms-playwright/chromium-1248/chrome-linux64/chrome',headless=True,args=['--no-sandbox','--disable-dev-shm-usage'])
 for name,width,height,mobile in [('desktop',1440,1000,False),('mobile',390,844,True)]:
  c=browser.new_context(viewport={'width':width,'height':height},is_mobile=mobile,has_touch=mobile,device_scale_factor=1)
  page=c.new_page();errors=[];bad=[];external=[];financial=[]
  page.on('pageerror',lambda e:errors.append(str(e)))
  page.on('response',lambda response:bad.append({'url':response.url,'status':response.status}) if response.status>=400 else None)
  def guard(route):
   u=urlparse(route.request.url)
   if u.scheme not in ['http','https']:route.continue_();return
   if u.netloc!=urlparse(url).netloc:
    external.append(route.request.url);route.abort();return
   if u.path.startswith('/v1/') or route.request.method not in ['GET','HEAD']:
    financial.append({'url':route.request.url,'method':route.request.method});route.abort();return
   route.continue_()
  c.route('**/*',guard)
  page.add_init_script("window.__alaberFirstFrame=false; window.addEventListener('flutter-first-frame',()=>{window.__alaberFirstFrame=true;});")
  response=page.goto(url,wait_until='domcontentloaded',timeout=90000)
  page.wait_for_function('window.__alaberFirstFrame === true',timeout=90000)
  page.wait_for_timeout(3000)
  shot=O/f'{label}-{name}.png';page.screenshot(path=str(shot),full_page=True)
  badge=page.locator('#alaber-review-build').inner_text()
  assert 'غير معتمدة للإنتاج' in badge
  workers=page.evaluate('navigator.serviceWorker.getRegistrations().then(x=>x.length)')
  assert workers==0
  reload=page.reload(wait_until='domcontentloaded',timeout=90000)
  page.wait_for_function('window.__alaberFirstFrame === true',timeout=90000)
  result={'viewport':name,'http_status':response.status,'reload_status':reload.status,'first_frame':True,'reload_first_frame':True,'service_workers':workers,'page_errors':errors,'failed_http_assets':bad,'blocked_external_requests':external,'business_API_requests':financial,'review_notice':badge,'screenshot':shot.name,'no_login_or_business_interactions':True}
  results.append(result);c.close()
 browser.close()
assert all(not x['page_errors'] and not x['failed_http_assets'] and not x['business_API_requests'] for x in results),results
result={'url':url,'release':remote['release'],'source_commit':remote['source_commit'],'main_js_sha256_verified':True,'compiled_JS_bytes':len(js.content),'cases':results,'smoke_tests_passed':True,'business_acceptance':False,'production_ready':False,'release_allowed':False}
(O/f'{label}-browser-check.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps(result,ensure_ascii=False,indent=2))
