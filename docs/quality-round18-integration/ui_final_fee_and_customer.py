from ui_common import UI,O
import json
with UI() as u:
 u.open('/admin/delivery-categories');u.click('تعديل الاسم والمبلغ',True)
 fee=u.g.get_by_role('textbox',name='مبلغ التوصيل (YER)',exact=True);fee.click();u.g.wait_for_timeout(350);u.g.keyboard.press('Control+A');u.g.keyboard.type('25',delay=150);u.g.wait_for_timeout(500)
 actual=fee.input_value();assert actual=='25',('No save attempted; unexpected field value',actual)
 u.snap('verified-fee25-before-save');marker=O/'verified-fee25-save';assert not marker.exists();marker.write_text('single save after live input_value=25');u.click('حفظ');u.g.wait_for_timeout(700)
 u.open('/cart');u.pick('فئة التوصيل المعتمدة','توصيل معزول معدّل R18');text=u.snap('shipping-verified-total125');assert 'الإجمالي 125' in text
 u.open('/admin/customers');text=u.snap('customer-search-verified');assert 'بحث العملاء' in text and 'إعادة المحاولة' not in text
 assert not u.errors,u.errors
 result={'source_commit':'e50757bde8f578ce90a4bcbc0773cd94ae66faa9','actual_full_application':True,'isolated_cloned_profile':True,'bank_wallet_add_save_edit_publish_and_checkout':True,'public_company_accounts_and_reference_labels_visible':True,'linked_ledger_codes':['1110','1130'],'bank_disable_hides_payment_method':True,'shipping_archive_reactivate':True,'shipping_currency_usd_filtered_for_yer_order':True,'shipping_edit_name_fee_and_total':{'items':100,'fee':25,'total':125,'counted_once':True},'customer_search_correctly_labeled_empty_state':True,'new_orders':0,'new_receipts':0,'new_journals':0,'financial_collection_verified':False,'full_sales_cycle_accepted':False,'production_build_accepted':False,'new_gates_accepted':0,'ui_errors_final_session':u.errors,'evidence':['full-app-final.txt','shipping-finish.txt','final-fee-and-customer.txt','ui/bank-final-checkout.png','ui/wallet-final-checkout.png','ui/shipping-verified-total125.png'],'instrumentation_corrections':'Some initial attempts missed Flutter numeric input or exact menu/tooltip semantics; no ambiguous business save was retried. Prior rejected forms and fee5/total105 diagnostic preserved.'}
 (O/'full-app-settings-acceptance.json').write_text(json.dumps(result,ensure_ascii=False,indent=2));print(json.dumps(result,ensure_ascii=False,indent=2))
