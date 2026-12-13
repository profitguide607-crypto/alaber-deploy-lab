from ui_common import UI
import ui_common
from pathlib import Path
O=Path('/home/user/round16-return-finance-acceptance');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(16000);u.open('/#/admin/accounts');u.g.wait_for_timeout(3000)
 u.g.mouse.move(500,900);u.g.mouse.wheel(0,9000);u.g.wait_for_timeout(1000);u.snap('cost-chart-bottom')
 for i in range(1,3):
  menus=u.g.get_by_role('button',name='عرض القائمة',exact=True);n=menus.count();print('MENU_COUNT',n)
  menus.nth(n-3+i).click();u.g.wait_for_timeout(300);u.g.mouse.click(110,1767);u.g.wait_for_timeout(800);u.g.keyboard.press('Tab');u.g.wait_for_timeout(2000)
  data=u.snap('cost-currency-'+str(i)+'-before');assert 'عملات الحساب نفسه' in data['text'],'Not a currency dialog; stop'
  u.pick('^إضافة عملة مسجلة',steps=2);u.snap('cost-currency-'+str(i)+'-selected')
  u.save_once('cost-currency-'+str(i),'إضافة');u.snap('cost-currency-'+str(i)+'-added');u.click('إغلاق')
