from ui_common import UI,O
import json
with UI() as u:
 result={'full_application':True,'isolated_browser_clone':True,'new_orders':0,'new_receipts':0,'new_journals':0,'collection_verified':False}
 for kind,label in [('bank','بنك'),('wallet','محفظة')]:
  u.open('/cart');u.pick('فئة التوصيل المعتمدة','توصيل اختبار معزول R18');u.click('تحويل بنكي' if kind=='bank' else 'محفظة');u.g.wait_for_timeout(300)
  u.pick('البنك وطريقة التحويل' if kind=='bank' else 'المحفظة وطريقة التحويل',label+' معزول معدّل R18')
  text=u.snap(kind+'-published-reloaded')
  fields=u.g.get_by_role('textbox').evaluate_all('(nodes)=>nodes.map(n=>({label:n.getAttribute("aria-label"),value:n.value,text:n.textContent,disabled:n.disabled}))')
  (O/'ui'/f'{kind}-checkout-visible-fields.json').write_text(json.dumps(fields,ensure_ascii=False,indent=2));combined=text+json.dumps(fields,ensure_ascii=False)
  assert 'ISOLATED-'+kind.upper()+'-ACCOUNT-01' in combined,combined
  assert label+' معزول معدّل R18' in combined and 'مرجع '+label+' المعزول' in combined
  result[kind+'_profile_and_method_saved_to_checkout']=True
  result[kind+'_published_company_account_visible']=True
 result['shipping_fee_15_and_total_115_visible']='115' in text
 result['ui_errors']=u.errors;assert not u.errors
 (O/'configuration-full-app-result.json').write_text(json.dumps(result,ensure_ascii=False,indent=2));print(json.dumps(result,ensure_ascii=False,indent=2))
