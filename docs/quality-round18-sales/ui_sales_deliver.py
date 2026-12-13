import sys,json
from pathlib import Path
sys.path.insert(0,'/home/user/round18-integration')
import ui_common
from ui_common import UI
O=Path('/home/user/round18-sales');ui_common.O=O;ui_common.P=Path('/home/user/round18-integration/browser-isolated')
with UI() as u:
 u.open('/orders');u.click('الطلب ORD-0001 shipped · 225 YER');u.click('تتبع الطلب والاستلام');u.click('تأكيد الاستلام النهائي')
 t=u.snap('sales-cash-receipt-paid-no-undertaking');assert 'حالة الدفع: مدفوع' in t
 assert u.g.get_by_role('textbox').count()==0
 c=u.g.get_by_role('checkbox',name='أؤكد أنني استلمت المنتجات فعلياً');c.focus();c.press('Space');u.g.wait_for_timeout(500)
 assert c.get_attribute('aria-checked')=='true',u.g.locator('body').aria_snapshot()
 marker=O/'action-customer-receipt';assert not marker.exists();marker.write_text('actual UI customer acknowledgment')
 u.click('تم الاستلام');u.g.wait_for_timeout(1000);u.snap('sales-receipt-outcome')
 u.open('/admin/order-management');t=u.snap('sales-delivered-management');assert 'تم التسليم' in t
 u.open('/admin/customers');u.snap('sales-live-customers')
 u.open('/admin/reports');u.snap('sales-financial-report-options')
 print(json.dumps({'page_errors':u.errors,'isolated':True}))
