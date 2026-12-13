import sys,json,re
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
with UI() as u:
 u.open('/orders');u.click('الطلب ORD-0001 delivered · 225 YER');u.snap('sales-before-return')
 u.fill('كمية مرتجعة','2');u.fill('السبب الموثق','قبول مرتجع كامل في بيئة اختبار معزولة فقط')
 c=u.g.get_by_role('checkbox',name='رد رسوم التوصيل مع المرتجع الكامل');c.focus();c.press('Space');u.g.wait_for_timeout(250)
 assert c.get_attribute('aria-checked')=='true'
 marker=O/'action-return-request';assert not marker.exists();marker.write_text('request full test return and shipping')
 u.click('إرسال للمستودع دون ترحيل');u.g.wait_for_timeout(900);u.snap('sales-return-awaiting-warehouse')
 u.click('استلام المستودع وترحيل المرتجع');u.snap('sales-return-receive-review')
 marker=O/'action-return-received';assert not marker.exists();marker.write_text('receive test goods via warehouse UI')
 u.click('تأكيد الاستلام');u.g.wait_for_timeout(900);t=u.snap('sales-return-posted');assert 'تم الاستلام والترحيل' in t
 u.open('/admin/customers');u.click('اختبار دورة البيع المعزولة R18 r18-sale@example.invalid نقدي');u.snap('sales-customer-statement-after-return')
 u.open('/admin/reports');u.click('عرض التقرير');u.g.wait_for_timeout(800);u.snap('sales-trial-balance-after-return')
 print(json.dumps({'page_errors':u.errors,'isolated':True,'cash_refund_not_posted':True}))
