from ui_common import UI
import ui_common
from pathlib import Path
import sys
O=Path('/home/user/round17-closure');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(18000);u.open('/#/admin/purchasing');u.g.reload(wait_until='domcontentloaded');u.g.wait_for_timeout(18000)
 u.g.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");u.g.wait_for_timeout(1000)
 u.snap('statement-list-before')
 u.click('^اختر المورد',True);u.g.wait_for_timeout(500);u.snap('statement-supplier-options')
 if len(sys.argv)>1:
  u.g.keyboard.press('ArrowDown');u.g.keyboard.press('Enter');u.g.wait_for_timeout(1500);u.snap('statement-readback')
