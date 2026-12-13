from http.server import ThreadingHTTPServer,SimpleHTTPRequestHandler
from functools import partial
from pathlib import Path
from threading import Thread
from playwright.sync_api import sync_playwright
import json,hashlib,subprocess,time
R=Path('/home/user/proj/extracted/Alaber-A26.20.206-main')
O=Path('/home/user/round18-functional/hardening-smoke');O.mkdir(exist_ok=True)
WEB=Path('/home/user/round18-functional/ui-web-hardening')
class Handler(SimpleHTTPRequestHandler):
    def end_headers(self):
        self.send_header('Cross-Origin-Opener-Policy','same-origin')
        self.send_header('Cross-Origin-Embedder-Policy','require-corp')
        self.send_header('Cache-Control','no-store');super().end_headers()
    def log_message(self,*args):pass
Handler.extensions_map.update({'.wasm':'application/wasm','.js':'text/javascript'})
server=ThreadingHTTPServer(('127.0.0.1',18621),partial(Handler,directory=str(WEB)))
Thread(target=server.serve_forever,daemon=True).start()
result={'source_commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=R,text=True).strip(),'preview_only':True,'production_build_acceptance':False,'gate_acceptance':False,'existing_browser_profile_opened':False,'production_server_contacted':False,'financial_actions_executed':0,'new_gate_acceptance':False,'scope':'fresh ephemeral browser startup only, not G3/G1 acceptance','main_js_sha256':hashlib.sha256((WEB/'main.dart.js').read_bytes()).hexdigest()}
try:
    with sync_playwright() as p:
        browser=p.chromium.launch(headless=True,args=['--no-sandbox'])
        context=browser.new_context(viewport={'width':1280,'height':900})
        page=context.new_page();errors=[];blocked=[]
        page.on('pageerror',lambda e:errors.append(str(e).split('\n')[0][:240]))
        def route(r):
            # No network destination other than the fresh static preview origin.
            if r.request.url.startswith(('http://127.0.0.1:18621/','data:','blob:')):r.continue_()
            else:
                blocked.append(r.request.url.split('?')[0]);r.abort()
        context.route('**/*',route)
        page.goto('http://127.0.0.1:18621/',wait_until='load',timeout=60000)
        page.wait_for_timeout(12000)
        semantics=page.locator('flt-semantics-placeholder')
        if semantics.count():semantics.first.evaluate('(el) => el.click()')
        page.wait_for_timeout(2500)
        text=page.locator('body').inner_text()
        (O/'startup-text.txt').write_text(text)
        page.screenshot(path=str(O/'startup.png'),full_page=True)
        result.update({'page_errors':errors,'external_requests_blocked':blocked,'flutter_view_present':page.locator('flutter-view').count()>0,'visible_startup_text':len(text.strip())>10,'screenshot':'startup.png','startup_only_passed':not errors and page.locator('flutter-view').count()>0 and len(text.strip())>10})
        browser.close()
finally:
    server.shutdown();server.server_close()
    (O/'result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps(result,ensure_ascii=False,indent=2))
