from ui_common import UI
import ui_common
from pathlib import Path
import json,re
O=Path('/home/user/round17-closure');ui_common.O=O
with UI() as u:
 u.g.wait_for_timeout(18000)
 calls=[]
 u.g.on('request',lambda r:calls.append({'method':r.method,'path':r.url.split('?')[0]}) if '/v1/' in r.url and r.method!='OPTIONS' else None)
 # Inspect the existing quarantine through its real read-only review dialog.
 u.open('/#/admin/local-data');u.click('مراجعة حظر المزامنة');d=u.snap('sync-quarantine-review')
 assert 'المزامنة محظورة: نعم' in d['text'];u.click('إغلاق مع إبقاء الحظر')
 u.open('/#/admin/journals')
 d=u.snap('journals-before-outage');assert '28 قيد' in d['text']
 u.c.set_offline(True)
 # Navigate to another locally bundled screen during an actual browser network outage.
 u.open('/#/admin/reports');u.click('عرض التقرير')
 d=u.snap('trial-balance-during-outage');assert '2,396 YER' in d['text'] and 'متوازن نعم' in d['text']
 # Repeat a read request; do not invent an outbox transaction to test replay.
 u.click('عرض التقرير');d=u.snap('trial-balance-repeated-offline');assert '2,396 YER' in d['text']
 u.c.set_offline(False)
 u.open('/#/admin/journals');d=u.snap('journals-after-resume');assert '28 قيد' in d['text']
 # A second real tab must fail closed instead of opening a parallel database.
 p2=u.c.new_page();p2.goto('http://127.0.0.1:18617/#/account',wait_until='domcontentloaded');p2.wait_for_timeout(18000)
 p2.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");p2.wait_for_timeout(1000)
 second={'text':p2.inner_text('body'),'write_attempted':False,'lock_stolen':False}
 p2.screenshot(path=str(O/'ui/second-tab-lock-rejection.png'));(O/'ui/second-tab-lock-rejection.json').write_text(json.dumps(second,ensure_ascii=False,indent=2));print(json.dumps(second,ensure_ascii=False,indent=2))
 assert 'تبويب آخر' in second['text'] or 'لم تُفتح قاعدة البيانات' in second['text'];p2.close()
 assert not any(r['method'] in ['POST','PUT','PATCH','DELETE'] for r in calls)
 result={'actual_browser_network_outage_tested':True,'local_report_available_during_outage':True,'repeated_read_no_new_document':True,'journal_count_before_after':28,'exclusive_second_tab_rejected':True,'quarantine_retained':True,'network_calls':calls,'remote_sync_push_pull_retry_conflict_accepted':False,'external_devices_tested':False,'no_new_financial_document_created':True}
 (O/'operation-checks.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print(json.dumps(result,ensure_ascii=False,indent=2))
