from ui_common import UI
import ui_common
from pathlib import Path
import sys
O=Path('/home/user/round17-closure');ui_common.O=O
i=int(sys.argv[1]);assert i in [1,2]
with UI() as u:
 u.g.wait_for_timeout(18000);u.open('/#/admin/accounts');u.g.wait_for_timeout(1500)
 u.g.mouse.move(500,900);u.g.mouse.wheel(0,9000);u.g.wait_for_timeout(700)
 menus=u.g.get_by_role('button',name='عرض القائمة',exact=True);b=menus.nth(menus.count()-3+i);bb=b.bounding_box();print('BUTTON',bb)
 b.click();u.g.wait_for_timeout(500);u.snap('cost-'+str(i)+'-menu')
 u.g.mouse.click(bb['x']+80,min(bb['y']+24,1770));u.g.wait_for_timeout(1800)
 u.g.keyboard.press('Tab');data=u.snap('cost-'+str(i)+'-currency-dialog')
 if 'عملات الحساب نفسه' not in data['text']:raise RuntimeError('Inspect real popup; no save attempted')
 if 'YER' not in data['text']:
  u.pick('^إضافة عملة مسجلة',steps=2);u.snap('cost-'+str(i)+'-currency-review')
  u.save_once('cost-'+str(i)+'-enable-YER','إضافة');u.snap('cost-'+str(i)+'-currency-enabled')
