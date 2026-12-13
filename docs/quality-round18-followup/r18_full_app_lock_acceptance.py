from pathlib import Path
import sys,json,re,hashlib
sys.path.insert(0,'/home/user/round16-supplier-link')
from ui_common import UI
import ui_common
O=Path('/home/user/round18-followup');ui_common.O=O
result={'gate_id':'G5.2','source_commit':'fb0684df03e129bcf85ac186d57ec20feefe04f4','actual_full_application':True,'optimization':0,'production_build_acceptance':False,'new_business_documents':0,'no_steal_or_alternate_database':True}
with UI() as u:
 u.g.wait_for_timeout(30000);u.open('/#/catalog');u.g.wait_for_timeout(5000)
 first=u.g;u.snap('lock-first-tab-active')
 second=u.c.new_page();second.goto('http://127.0.0.1:18617/',wait_until='domcontentloaded');second.wait_for_timeout(25000)
 second.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");second.wait_for_timeout(1000)
 u.g=second;u.snap('lock-second-tab-rejected')
 text=second.inner_text('body')+'\n'+second.locator('body').aria_snapshot()
 (O/'ui/lock-second-tab-accessibility.txt').write_text(text)
 result['second_tab_explicit_lock_message']=any(t in text for t in ['تبويب آخر','workspace_in_use'])
 result['second_tab_does_not_show_business_catalog']='صنف قبول المشتريات والعملات' not in text
 second.close();u.g=first;u.snap('lock-first-tab-still-active')
 result['first_tab_still_operational']=first.get_by_role('button',name=re.compile('حسابي')).count()>=1 and 'أكمل ملف الشركة' in first.inner_text('body')
 first.close()
 third=u.c.new_page();u.g=third;third.goto('http://127.0.0.1:18617/#/catalog',wait_until='domcontentloaded');third.wait_for_timeout(45000)
 third.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");third.wait_for_timeout(1000)
 u.snap('lock-new-owner-after-natural-close')
 text3=third.inner_text('body')+'\n'+third.locator('body').aria_snapshot()
 result['natural_owner_release_reopens_existing_workspace']=third.get_by_role('button',name=re.compile('حسابي')).count()>=1 and 'صنف قبول المشتريات والعملات' in text3 and 'تبويب آخر' not in text3
 result['UI_errors']=u.errors
 result['accepted']=all(result.get(k)==True for k in ['second_tab_explicit_lock_message','second_tab_does_not_show_business_catalog','first_tab_still_operational','natural_owner_release_reopens_existing_workspace']) and not u.errors
(O/'full-app-lock-acceptance.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps(result,ensure_ascii=False,indent=2))
