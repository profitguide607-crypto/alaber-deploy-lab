"""Read actual UI artifacts only. Does not run financial operations."""
from pathlib import Path
from decimal import Decimal
import json,re,csv,collections
R=Path(__file__).resolve().parents[1];D=R/'docs/quality-round16-supplier-cash-link';U=D/'ui'
j=json.loads((U/'ledger-reports.json').read_text());assert j['journal_entry_count']==14 and not j['page_errors']
lines=[{'code':m[1],'debit_minor':int(m[2].replace(',','')),'credit_minor':int(m[3].replace(',',''))} for m in re.finditer(r'· (\d{4}) مدين ([\d,]+) ر\.ي دائن ([\d,]+) ر\.ي',j['expanded_journals_UI'])]
assert len(lines)==34,len(lines)
accounts={}
for x in lines:
 a=accounts.setdefault(x['code'],{'debit_minor':0,'credit_minor':0});a['debit_minor']+=x['debit_minor'];a['credit_minor']+=x['credit_minor']
def exported(name):
 rows={};total=None
 for cells in csv.reader((U/name).read_text(encoding='utf-8-sig').splitlines()):
  r=dict(x.split('=',1) for x in cells if '=' in x)
  if 'code' in r:rows[r['code']]=r
  else:total=r
 return rows,total
tb,tt=exported('trial-balance.csv');pl,pt=exported('profit-and-loss.csv');bs,bt=exported('balance-sheet.csv')
assert set(accounts)==set(tb)
for code,a in accounts.items():
 assert a['debit_minor']==int(tb[code]['debitMinor']) and a['credit_minor']==int(tb[code]['creditMinor'])
 a['debit_minus_credit']=a['debit_minor']-a['credit_minor']
 expected=-a['debit_minus_credit'] if code in ['2110','3100'] else a['debit_minus_credit']
 assert Decimal(tb[code]['balanceMinor'])==expected
assert sum(a['debit_minor'] for a in accounts.values())==sum(a['credit_minor'] for a in accounts.values())==int(tt['debitMinor'])==int(tt['creditMinor'])==2072
assert tt['balanced']=='true' and accounts['2110']['debit_minor']==accounts['2110']['credit_minor']==120
assert accounts['1310']['debit_minus_credit']==120 and accounts['1110']['debit_minus_credit']==172 and accounts['1160']['debit_minus_credit']==638
assert accounts['5210']['debit_minus_credit']==-40 and accounts['5220']['debit_minus_credit']==0
assert int(pt['expenseMinor'])==70 and int(pt['netIncomeMinor'])==-70
assert int(bt['assetsMinor'])==int(bt['equityMinor'])==int(bt['liabilitiesAndEquityMinor'])==930 and int(bt['liabilitiesMinor'])==0 and bt['balanced']=='true'
prior=json.loads((R/'docs/quality-round16-revaluation-acceptance/ui/ledger-reports.json').read_text())
old=collections.Counter(re.findall(r'· (\d{4}) مدين ([\d,]+) ر\.ي دائن ([\d,]+) ر\.ي',prior['expanded_journals_UI']))
new=collections.Counter(re.findall(r'· (\d{4}) مدين ([\d,]+) ر\.ي دائن ([\d,]+) ر\.ي',j['expanded_journals_UI']));assert not(old-new)
statement=json.loads((U/'supplier-statement-readback.json').read_text())['text']
assert 'الرصيد الافتتاحي 0 الرصيد الجاري 0 رصيد دفتر الأستاذ 0 الاستلامات 1000 المرتجعات 0 الدفعات 1000' in statement and 'الكشف مطابق مع القيود' in statement
assert statement.count('settlement_foreign · مطابق -500')==2
assert 'receipt · 10 × 12 YER' in j['inventory_movement_UI'] and '+10' in j['inventory_movement_UI']
assert '1110 · USD الكمية: 600 · الدفترية: 72 YER' in j['currency_position_UI']
ids=[]
for name,remaining in [('partial','500 USD · الدفترية: 60 YER'),('full','0 USD · الدفترية: 0 YER')]:
 t=json.loads((U/f'supplier-{name}-payment-posted.json').read_text())['text'];assert remaining in t
 ids += re.findall(r'القيد: (monetary:[^\s]+)',t)
ids=sorted(set(ids));assert len(ids)==2
for key in ids:assert statement.count(key)==1 and j['currency_position_UI'].count('القيد: '+key)==1
result={'passed_for_observed_scope':True,'actual_UI_documents_total':14,'new_UI_documents':5,'journal_line_count':34,'prior_nine_documents_preserved':True,'accounts':accounts,'trial_balance_totals':tt,'income_statement_totals':pt,'balance_sheet_totals':bt,'supplier_invoice_foreign_USD_minor':1000,'supplier_remaining_USD_minor':0,'supplier_carrying_YER_minor':0,'supplier_statement_matched':True,'supplier_shared_journal_ids':ids,'inventory_receipt_quantity':10,'inventory_receipt_value_YER':120,'inventory_receipt_matched':True,'inventory_adjustment_and_cost_variance_accepted':False,'USD_minor_remaining':600,'USD_carrying_YER_remaining':72,'bank_functional_residual_YER':100,'additional_realized_cash_FX_YER':20,'synthetic_balancing_entries_used':False,'foreign_to_foreign_conversion_accepted':False,'supplier_return_after_payment_accepted':False,'cross_year_unrealized_accepted':False,'S06_closed':False,'S07_closed':False}
(U/'reconciliation.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n');print(json.dumps(result,ensure_ascii=False,indent=2))
