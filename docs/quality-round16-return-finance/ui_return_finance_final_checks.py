from ui_common import UI
import ui_common
from pathlib import Path
O=Path('/home/user/round16-return-finance-acceptance');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(16000)
 for mode,invoice,rate in [('paid','PI-1793720823333000','12'),('direct','PI-1793723974371000','16')]:
  u.open('/#/admin/purchasing/returns/'+invoice);u.g.wait_for_timeout(2000)
  u.fill('الكمية','1');u.pick('^حساب استلام الاسترداد الفعلي',steps=0)
  u.fill('مرجع الاسترداد الفعلي المرتبط','R16-LINKED-REFUND-'+mode.upper()+'-01');u.fill('سعر صرف الاسترداد المعتمد',rate)
  data=u.snap(mode+'-duplicate-refund-rejected',{'approval_clicked':False})
  assert 'purchase_actual_refund_reference_already_used' in data['text']
  assert not u.g.get_by_role('button',name='ترحيل المردود',exact=True).is_enabled()
  u.fill('الكمية','999');data=u.snap(mode+'-over-return-rejected',{'approval_clicked':False})
  assert not u.g.get_by_role('button',name='ترحيل المردود',exact=True).is_enabled()
 u.open('/#/admin/purchasing');u.g.wait_for_timeout(2500);u.pick('^اختر المورد',steps=0);u.g.wait_for_timeout(1000)
 u.snap('supplier-statement-final-readback')
