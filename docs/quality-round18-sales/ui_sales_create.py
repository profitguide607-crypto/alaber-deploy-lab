import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
marker=O/'first-sales-submit-attempt'
assert not marker.exists(),'Inspect existing order; never retry an uncertain save'
with UI() as u:
 u.open('/cart')
 u.fill('اسم المستلم','اختبار دورة البيع المعزولة R18')
 u.fill('رقم الجوال أو البريد الإلكتروني','r18-sale@example.invalid')
 u.fill('عنوان التسليم','عنوان اختبار معزول R18')
 u.pick('فئة التوصيل المعتمدة','توصيل معزول')
 t=u.snap('sales-ready-before-submit');assert '125' in t
 u.click('تأكيد الطلب');u.snap('sales-final-review')
 marker.write_text('Final UI confirmation clicked; inspect before any repeat')
 u.click('اعتماد وإرسال الطلب');u.g.wait_for_timeout(1800)
 t=u.snap('sales-create-outcome')
 if 'تم إرسال الطلب' in t:u.click('متابعة')
 u.open('/admin/order-management');u.snap('sales-created-management')
 print(json.dumps({'page_errors':u.errors,'source_commit':'995d5d3','isolated':True}))
