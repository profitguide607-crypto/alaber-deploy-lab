from pathlib import Path
import sys,json
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-followup');(O/'ui').mkdir(parents=True,exist_ok=True);ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(30000)
 for name,path in [('shipping-admin','/admin/delivery-categories'),('banks-admin','/admin/banks'),('currency-admin','/admin/currencies'),('company-policy','/admin/company-profile')]:
  u.open('/#'+path);u.g.wait_for_timeout(5000);u.snap(name)
  (O/'ui'/f'{name}-accessibility.txt').write_text(u.g.locator('body').aria_snapshot())
 print(json.dumps({'read_only':True,'errors':u.errors,'new_documents':0}))
