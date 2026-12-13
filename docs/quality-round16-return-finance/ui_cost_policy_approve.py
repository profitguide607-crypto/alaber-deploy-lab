from ui_common import UI
import ui_common
from pathlib import Path
O=Path('/home/user/round16-return-finance-acceptance');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(16000);u.open('/#/admin/company-profile');u.g.wait_for_timeout(3000)
 for label,steps in [('حساب فرق تكلفة المخزون',1)]:
  u.pick('^'+label,steps=steps)
 u.fill('سبب اعتماد أو تغيير الربط','اعتماد حسابات مستقلة قائمة لفروق المتوسط المرجح والتقريب وتسويات الجرد دون أي أرصدة تأسيسية أو تعديل قيود سابقة')
 data=u.snap('cost-policy-review')
 assert 'فرق تكلفة المخزون' in data['text'] and 'فروق التقريب' in data['text'] and 'تسويات الجرد' in data['text']
 u.save_once('cost-policy-variance-only-02','حفظ سياسة الشركة');u.g.wait_for_timeout(1500);u.snap('cost-policy-approved')
 u.open('/#/admin/company-profile');u.g.wait_for_timeout(2000);u.snap('cost-policy-readback')
