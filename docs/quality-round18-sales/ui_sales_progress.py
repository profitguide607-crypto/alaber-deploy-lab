import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
def once(u,label,key):
 marker=O/('action-'+key);assert not marker.exists(),'Uncertain action: inspect before retry '+key
 marker.write_text(label);u.click(label);u.g.wait_for_timeout(900)
with UI() as u:
 u.open('/admin/order-management');t=u.snap('sales-before-quantity-edit');assert t.count('طلب رقم ORD-0001')==1
 once(u,'زيادة الكمية','quantity-two');t=u.snap('sales-quantity-two');assert '225' in t
 u.open('/catalog');u.snap('sales-reserved-catalog')
 u.open('/admin/order-management');once(u,'اعتماد الطلب','approve-first');u.snap('sales-approved')
 u.open('/admin/settlements');t=u.snap('sales-before-partial-collection');assert 'تسجيل تحصيل' in t
 u.click('تسجيل تحصيل');u.snap('sales-collection-dialog')
 u.fill('المبلغ','50');once(u,'تأكيد التحصيل','partial-collection-50');t=u.snap('sales-partial-collection');assert 'المتبقي: 175' in t
 u.open('/admin/order-management');once(u,'بدء التجهيز','prepare');u.snap('sales-preparing')
 once(u,'شحن الطلب','ship');u.snap('sales-ship-outcome')
 print(json.dumps({'page_errors':u.errors,'isolated':True}))
