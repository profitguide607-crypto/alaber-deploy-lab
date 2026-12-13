from pathlib import Path
from playwright.sync_api import sync_playwright
import json,re
O=Path('/home/user/round17-closure');errors=[];results={}
with sync_playwright() as p:
 c=p.chromium.launch_persistent_context('/home/user/round16/browser-profile',headless=True,args=['--no-sandbox'],viewport={'width':1280,'height':10000},accept_downloads=True)
 c.route('**/*',lambda r:r.continue_() if r.request.url.startswith(('http://127.0.0.1:18617/','http://127.0.0.1:18616/','blob:','data:')) else r.abort())
 for old in c.pages:old.close()
 g=c.new_page();g.on('pageerror',lambda e:errors.append(str(e)))
 def open_app():
  g.goto('http://127.0.0.1:18617/',wait_until='domcontentloaded');g.wait_for_timeout(18000);g.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");g.wait_for_timeout(400)
 def click(title):
  b=g.get_by_role('button',name=title,exact=True);b.scroll_into_view_if_needed();b.click();g.wait_for_timeout(650)
 def nav(target):
  open_app()
  for title in ['حسابي','المالية والمدفوعات',target]:click(title)
 nav('القيود اليومية')
 entries=g.get_by_role('button',name=re.compile('^(نقد أجنبي:|قبض من|فاتورة مشتريات|سداد ذمة مورد|مردود مشتريات|إعادة تقييم ذمة|حركة مخزون)'));n=entries.count();results['journal_entry_count']=n
 for i in range(n):
  b=entries.nth(i);b.scroll_into_view_if_needed();b.click();g.wait_for_timeout(300)
  g.screenshot(path=str(O/'ui'/f'journal-{i+1}.png'))
 results['expanded_journals_UI']=g.inner_text('body');g.screenshot(path=str(O/'ui/journals-expanded.png'))
 nav('التقارير المالية');click('عرض التقرير');g.wait_for_timeout(1000)
 results['trial_balance_UI']=g.inner_text('body');results['report_buttons']=g.get_by_role('button').all_text_contents()
 g.screenshot(path=str(O/'ui/trial-balance.png'))
 # Use only the real built-in report export button. No report/API substitution.
 export=g.get_by_role('button',name=re.compile('CSV|تصدير'))
 if export.count()==1:
  export.scroll_into_view_if_needed()
  with g.expect_download(timeout=15000) as pending:export.click()
  download=pending.value;download.save_as(str(O/'ui/trial-balance.csv'));results['csv_downloaded_from_UI']=True
 else:results['csv_downloaded_from_UI']=False
 for mode,steps in [('profit-and-loss',1),('balance-sheet',3)]:
  nav('التقارير المالية')
  b=g.get_by_role('button',name=re.compile('^نوع التقرير'));b.scroll_into_view_if_needed();b.click();g.wait_for_timeout(150)
  for _ in range(steps):g.keyboard.press('ArrowDown')
  g.keyboard.press('Enter');g.wait_for_timeout(300);click('عرض التقرير');g.wait_for_timeout(600)
  results[mode+'_UI']=g.inner_text('body');g.screenshot(path=str(O/'ui'/f'{mode}.png'))
  ex=g.get_by_role('button',name=re.compile('CSV|تصدير'));assert ex.count()==1
  with g.expect_download(timeout=15000) as pending:ex.click()
  pending.value.save_as(str(O/'ui'/f'{mode}.csv'))
 open_app()
 for title in ['حسابي','الإدارة والإعدادات','العملات وأسعار الصرف','المراكز النقدية الأجنبية والصرف والتحويل']:click(title)
 results['currency_position_UI']=g.inner_text('body');g.screenshot(path=str(O/'ui/currency-position.png'))
 def deep(path):
  g.goto('http://127.0.0.1:18617/#'+path,wait_until='domcontentloaded');g.wait_for_timeout(18000);g.evaluate("document.querySelector('flt-semantics-placeholder')?.click()");g.wait_for_timeout(350)
 deep('/admin/purchasing')
 results['purchasing_UI']=g.inner_text('body')
 choice=g.get_by_role('button',name=re.compile('^اختر المورد'))
 if choice.count()==1:
  choice.click();g.keyboard.press('ArrowDown');g.keyboard.press('Enter');g.wait_for_timeout(1500)
 results['supplier_statement_UI']=g.inner_text('body');g.screenshot(path=str(O/'ui/supplier-statement.png'))
 deep('/admin/catalog')
 results['inventory_catalog_UI']=g.inner_text('body');results['inventory_tabs']=g.get_by_role('tab').all_text_contents()
 stock=g.get_by_role('tab',name=re.compile('مخزون|حركات'))
 if stock.count()==1:stock.click();g.wait_for_timeout(500)
 results['inventory_movement_UI']=g.inner_text('body');g.screenshot(path=str(O/'ui/inventory-movement.png'))
 results['page_errors']=errors
 (O/'ui/ledger-reports.json').write_text(json.dumps(results,ensure_ascii=False,indent=2));print(json.dumps(results,ensure_ascii=False,indent=2));c.close()
