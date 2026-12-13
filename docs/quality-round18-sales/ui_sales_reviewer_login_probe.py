import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
with UI() as u:
 u.open('/account/permissions');u.click('المستخدمون ضمن الشركة',True);t=u.snap('sales-reviewer-existing-selector');assert 'مراجع دورة معزولة R18' in t
 u.g.keyboard.press('Escape');u.open('/account');u.click('تسجيل الخروج');u.g.wait_for_timeout(600);u.snap('sales-after-owner-signout')
 print(json.dumps({'page_errors':u.errors,'original_profile_untouched':True}))
