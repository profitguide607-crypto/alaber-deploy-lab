from ui_common import UI
import ui_common
from pathlib import Path
import sys
O=Path('/home/user/round16-return-finance-acceptance');ui_common.O=O
mode=sys.argv[1] if len(sys.argv)>1 else 'probe'
with UI() as u:
 u.g.wait_for_timeout(16000)
 u.open('/#/admin/accounts');u.g.wait_for_timeout(3000);u.snap('cost-chart-before')
 if mode=='probe':
  u.click('إضافة حساب');u.click('^الحساب الأب',True);u.g.wait_for_timeout(500);u.snap('cost-parent-options');sys.exit(0)
 for i,(ar,en) in enumerate([('فرق تكلفة المخزون','Inventory cost variance'),('فروق التقريب','Rounding differences'),('تسويات الجرد','Stock count adjustments')]):
  u.click('إضافة حساب');u.click('^الحساب الأب',True);[u.g.keyboard.press('ArrowDown') for _ in range(18)];u.g.keyboard.press('Enter');u.g.wait_for_timeout(300)
  u.fill('اسم الحساب بالعربية',ar);u.fill('اسم الحساب بالإنجليزية',en)
  data=u.snap('cost-create-'+str(i)+'-preview');assert 'مصروفات' in data['text'] and '5300' in data['text'],'Expense parent must be explicitly confirmed'
  u.save_once('cost-account-'+str(i),'إنشاء');u.snap('cost-create-'+str(i)+'-result')
 u.open('/#/admin/company-profile');u.g.wait_for_timeout(3000);u.snap('cost-policy-before')
