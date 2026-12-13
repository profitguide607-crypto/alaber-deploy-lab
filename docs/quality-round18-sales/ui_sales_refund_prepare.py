import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
with UI() as u:
 u.open('/admin/customers');u.click('اختبار دورة البيع المعزولة R18 r18-sale@example.invalid نقدي');t=u.snap('sales-statement-credit-fixed');assert 'الرصيد الختامي -225 YER' in t
 u.open('/orders');u.click('الطلب ORD-0001 delivered · 225 YER');t=u.snap('sales-refundable-credit-current');assert 'متاح للحجز: 225' in t
 u.click('حجز طلب صرف من الرصيد المتاح — دون تحويل');u.snap('sales-refund-reservation-form')
 # Reserve only; a reservation does not post or perform a real transfer.
 u.fill('السبب والدليل','طلب استرداد كامل لاختبار دورة R18 المعزولة دون أموال حقيقية')
 u.fill('المبلغ بوحدات العملة الصغرى','225')
 u.pick('حساب نقد','1160')
 marker=O/'action-refund-reserve';assert not marker.exists();marker.write_text('225 reserved; no payout')
 u.click('اعتماد القرار الموثق');u.g.wait_for_timeout(900);u.snap('sales-refund-reserved')
 u.open('/account/permissions');u.snap('sales-reviewer-admin-path')
 print(json.dumps({'page_errors':u.errors,'isolated':True}))
