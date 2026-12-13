from pathlib import Path
import json,re,csv,collections
O=Path(__file__).resolve().parents[1]/'docs/quality-round16-revaluation-acceptance';U=O/'ui';j=json.loads((U/'ledger-reports.json').read_text())
assert j['journal_entry_count']==9 and not j['page_errors']
lines=[{'code':m[1],'debit_minor':int(m[2].replace(',','')),'credit_minor':int(m[3].replace(',',''))} for m in re.finditer(r'· (\d{4}) مدين ([\d,]+) ر\.ي دائن ([\d,]+) ر\.ي',j['expanded_journals_UI'])]
assert len(lines)==22,len(lines)
accounts={}
for x in lines:
 a=accounts.setdefault(x['code'],{'debit_minor':0,'credit_minor':0});a['debit_minor']+=x['debit_minor'];a['credit_minor']+=x['credit_minor']
def exported(name):
 rows={};totals=None
 for cells in csv.reader((U/name).read_text(encoding='utf-8-sig').splitlines()):
  r=dict(x.split('=',1) for x in cells if '=' in x)
  if 'code' in r:rows[r['code']]=r
  else:totals=r
 return rows,totals
tb,total=exported('trial-balance.csv');pl,pt=exported('profit-and-loss.csv');bs,bt=exported('balance-sheet.csv')
assert set(accounts)==set(tb)
for code,a in accounts.items():
 assert a['debit_minor']==int(tb[code]['debitMinor']) and a['credit_minor']==int(tb[code]['creditMinor'])
 a['debit_minus_credit']=a['debit_minor']-a['credit_minor']
 a['exported_balance_minor']=int(tb[code]['balanceMinor'])
 assert a['exported_balance_minor']==(a['debit_minus_credit'] if code!='3100' else -a['debit_minus_credit'])
assert sum(a['debit_minor'] for a in accounts.values())==sum(a['credit_minor'] for a in accounts.values())==int(total['debitMinor'])==int(total['creditMinor'])==1660
assert total['balanced']=='true'
assert accounts['5220']['debit_minus_credit']==0 and accounts['5210']['debit_minus_credit']==-20
assert accounts['5320']['debit_minus_credit']==110 and accounts['1160']['debit_minus_credit']==810 and accounts['1110']['debit_minus_credit']==100
assert int(pt['expenseMinor'])==sum(accounts[k]['debit_minus_credit'] for k in ['5320','5210','5220'])==90
assert int(pt['netIncomeMinor'])==int(pt['revenueMinor'])-int(pt['expenseMinor'])==-90
assert set(pl)=={'5320','5210','5220'}
for code in pl:assert int(pl[code]['amountMinor'])==accounts[code]['debit_minus_credit']
assets=sum(accounts[k]['debit_minus_credit'] for k in ['1160','1110'])
assert assets==int(bt['assetsMinor'])==int(bt['liabilitiesAndEquityMinor'])==int(bt['equityMinor'])==910
assert int(bt['liabilitiesMinor'])==0 and bt['balanced']=='true'
assert int(bs['']['balanceMinor'])==-90
assert '1110 · USD الكمية: 0 · الدفترية: 0 YER' in j['currency_position_UI']
prior=json.loads((O.parent/'quality-round16-preview-acceptance/ui/reconciliation.json').read_text())
newlines=collections.Counter(tuple(x.values()) for x in lines);oldlines=collections.Counter(tuple(x.values()) for x in prior['observed_lines'])
assert not (oldlines-newlines),'Previously observed original journal lines missing'
cycle=[]
for mode in ['reversal','revalue','partial','full']:
 r=json.loads((U/f'{mode}-result.json').read_text());assert r['approval_clicked_once'] and r['approval_button_after']==0 and not r['page_errors']
 assert r['reference'] in r['after_UI']
 ids=re.findall(r'القيد: (cash:[^\s]+)',r['after_UI']);assert len(set(ids))>=5
 ref=r['reference'];m=re.search(re.escape(ref)+r' القيد: (cash:[^\s]+)',r['after_UI']);assert m
 preview=[{'code':m[1],'debit_minor':int(m[2]),'credit_minor':int(m[3])} for m in re.finditer(r'(\d{4}) مدين (\d+) · دائن (\d+) YER',r['preview_UI'])]
 assert len(preview)==(2 if mode in ['reversal','revalue'] else 4),(mode,preview)
 if mode!='reversal':assert r['request_trace']['validation_passed'] and r['request_trace']['authorization_at_preview']
 cycle.append({'mode':mode,'reference':ref,'journal_id':m[1],'UI_reviewed_lines':preview,'saved_visible_in_UI':True,'evidence':f'ui/{mode}-result.json'})
result={'passed_for_observed_scope':True,'execution':'actual UI only; reconciliation reads exported artifacts and does not post or mutate data','scope':'nine actual experimental cash/capital journals; four newly appended documents; same fiscal year only','journal_count':9,'observed_line_count':22,'old_five_documents_preserved_in_UI':True,'new_documents':cycle,'accounts':accounts,'trial_balance_totals':total,'income_statement_totals':pt,'balance_sheet_totals':bt,'remaining_USD_quantity_minor':0,'remaining_USD_carrying_YER_minor':0,'unrealized_FX_account_5220_net_YER':0,'realized_FX_account_5210_credit_YER':20,'revaluation_gain_YER':20,'partial_reclassification_YER':10,'remaining_reclassification_YER':10,'synthetic_balancing_entries_used':False,'supplier_statement_matched':False,'inventory_statement_matched':False,'foreign_to_foreign_conversion_tested':False,'closed_period_year_transition_tested':False,'full_currency_report_accepted':False,'full_S06_S07_acceptance':False}
(U/'reconciliation.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print(json.dumps(result,ensure_ascii=False,indent=2))
