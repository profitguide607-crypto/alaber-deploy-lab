from ui_common import UI
import ui_common
from pathlib import Path
import re,json
O=Path('/home/user/round17-closure');(O/'ui').mkdir(exist_ok=True);ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(18000)
 for mode,invoice,rate,currency in [('paid','PI-1793720823333000','12','USD'),('direct','PI-1793723974371000','16','EUR')]:
  u.open('/#/admin/purchasing/returns/'+invoice);u.g.wait_for_timeout(1200)
  initial=u.snap(mode+'-route-scope',{'invoice':invoice})
  assert re.search(r'العملة.*'+currency,initial['text'])
  assert next(x['value'] for x in initial['textboxes'] if x['label']=='مرجع الاسترداد الفعلي المرتبط')==''
  u.fill('الكمية','1');u.pick('^حساب استلام الاسترداد الفعلي',steps=0)
  u.fill('مرجع الاسترداد الفعلي المرتبط','R16-LINKED-REFUND-'+mode.upper()+'-01');u.fill('سعر صرف الاسترداد المعتمد',rate)
  data=u.snap(mode+'-duplicate-refund-rejected',{'approval_clicked':False})
  assert 'purchase_actual_refund_reference_already_used' in data['text']
  assert not u.g.get_by_role('button',name='ترحيل المردود',exact=True).is_enabled()
 u.open('/#/admin/purchasing');u.g.wait_for_timeout(2000)
 u.pick('^اختر المورد',steps=0);u.g.wait_for_timeout(1000)
 u.g.keyboard.press('Tab');u.snap('supplier-selected')
 # A Flutter dropdown may have first been opened rather than selected. Only real keys/clicks.
 if 'عملة المستند:' not in u.g.inner_text('body'):
  u.g.keyboard.press('ArrowDown');u.g.keyboard.press('Enter');u.g.wait_for_timeout(2000)
 u.snap('supplier-statement')
