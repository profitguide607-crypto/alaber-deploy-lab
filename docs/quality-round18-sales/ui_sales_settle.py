import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
with UI() as u:
 u.open('/orders');u.snap('sales-orders-before-settlement')
 u.open('/admin/settlements');u.click('تسجيل تحصيل');u.snap('sales-remaining-collection-dialog')
 # Reject an excessive amount through the real form, without a posting.
 u.fill('المبلغ','176');u.click('تأكيد التحصيل');t=u.snap('sales-overpayment-rejected');assert 'لا يتجاوز الرصيد' in t
 u.fill('المبلغ','175')
 marker=O/'action-remaining-175';assert not marker.exists();marker.write_text('confirm remaining cash collection')
 u.click('تأكيد التحصيل');u.g.wait_for_timeout(900);t=u.snap('sales-paid-before-delivery');assert 'المتبقي: 0' in t
 assert 'تسجيل تحصيل' not in t
 u.open('/orders');u.snap('sales-paid-customer-orders')
 print(json.dumps({'page_errors':u.errors,'isolated':True,'financial_environment':'test only no real transfer'}))
