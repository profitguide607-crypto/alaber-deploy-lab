from ui_common import UI
import ui_common
from pathlib import Path
import sys,json
O=Path('/home/user/round17-closure');ui_common.O=O
mode=sys.argv[1]
with UI() as u:
 u.g.wait_for_timeout(18000)
 if mode=='policy':
  u.open('/#/admin/company-profile');u.g.wait_for_timeout(1500)
  u.pick('^حساب فروق التقريب',steps=2);u.pick('^حساب تسويات الجرد',steps=3)
  u.fill('سبب اعتماد أو تغيير الربط','استكمال اعتماد حسابي التقريب وتسويات الجرد القائمين بصورة منفصلة عن حسابات فرق التكلفة والصرف دون أي أرصدة')
  d=u.snap('cost-policy-complete-review');assert '5342' in d['text'] and '5343' in d['text']
  u.save_once('cost-policy-complete','حفظ سياسة الشركة');u.snap('cost-policy-complete-posted')
  u.open('/#/admin/company-profile');u.g.wait_for_timeout(1000);d=u.snap('cost-policy-complete-readback');assert '5342' in d['text'] and '5343' in d['text']
 elif mode=='count':
  u.open('/#/admin/catalog');u.g.get_by_role('tab',name='المنتجات',exact=True).click();u.g.wait_for_timeout(600)
  assert u.g.get_by_role('button',name='تعديل',exact=True).count()==1
  u.click('تعديل');u.g.wait_for_timeout(500);u.g.get_by_role('textbox',name='الكمية في المستودع',exact=True).click();d=u.snap('stock-count-before')
  qty=next(x['value'] for x in d['textboxes'] if x['label']=='الكمية في المستودع');print('BEFORE_QTY',qty);assert qty=='11', 'Inspect persisted quantity before actual count adjustment'
  u.fill('الكمية في المستودع','10');u.fill('^سبب تسوية الجرد عند تغيير الكمية','إثبات نقص جرد فعلي اختباري لوحدة واحدة بالتكلفة المرجحة من حركات مثبتة دون تغيير بطاقة التكلفة أو أرصدة سابقة',True)
  u.snap('stock-count-review');u.save_once('stock-count-shortage','حفظ');u.g.wait_for_timeout(2000);u.snap('stock-count-saved')
  u.click('تعديل');u.g.wait_for_timeout(500);u.g.get_by_role('textbox',name='الكمية في المستودع',exact=True).click();d=u.snap('stock-count-readback');assert next(x['value'] for x in d['textboxes'] if x['label']=='الكمية في المستودع')=='10'
 else:raise ValueError(mode)
