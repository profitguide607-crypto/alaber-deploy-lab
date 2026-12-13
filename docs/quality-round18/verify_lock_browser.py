from pathlib import Path
import json
from playwright.sync_api import sync_playwright
O=Path('/home/user/round18');out=O/'lock-browser';errors=[]
with sync_playwright() as p:
 b=p.chromium.launch(headless=True,args=['--no-sandbox'])
 c=b.new_context(viewport={'width':1000,'height':500})
 a=c.new_page();a.on('pageerror',lambda e:errors.append(str(e)))
 a.goto('http://127.0.0.1:18628/');a.wait_for_function("document.body.textContent==='lock_acquired_without_database'")
 a.screenshot(path=str(out/'first-tab.png'))
 second=c.new_page();second.on('pageerror',lambda e:errors.append(str(e)))
 second.goto('http://127.0.0.1:18628/');second.wait_for_function("document.body.textContent==='workspace_in_use'")
 second.screenshot(path=str(out/'second-tab-denied.png'))
 first_status=a.inner_text('body');denied=second.inner_text('body')
 a.close()
 second.reload();second.wait_for_function("document.body.textContent==='lock_acquired_without_database'")
 second.screenshot(path=str(out/'owner-close-reload-acquired.png'))
 reacquired=second.inner_text('body')
 result={'test_scope':'compiled_actual_workspace_lock_module_browser_integration_not_full_app_UI','first_tab':first_status,'second_tab':denied,'after_owner_closed_and_reload':reacquired,'passed':first_status==reacquired=='lock_acquired_without_database' and denied=='workspace_in_use' and not errors,'errors':errors,'database_opened':False,'business_documents_created':0,'app_UI_lock_acceptance':False,'release_build':False,'optimization_of_module_only':'O2'}
 c.close();b.close()
(O/'lock-browser-verification.json').write_text(json.dumps(result,indent=2)+'\n');print(json.dumps(result,indent=2));assert result['passed']
