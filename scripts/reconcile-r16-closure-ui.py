"""Read-only numerical reconciliation of actual UI exports, not a transaction test driver."""
from pathlib import Path
from decimal import Decimal
import csv,json,re,collections
R=Path(__file__).resolve().parents[1];D=R/'docs/quality-round16-closure-attempt';U=D/'ui'
j=json.loads((U/'ledger-reports.json').read_text());assert j['journal_entry_count']==16 and not j['page_errors']
pattern=r'· (\d{4}) مدين ([\d,]+) ر\.ي دائن ([\d,]+) ر\.ي'
lines=[{'code':m[1],'debit_minor':int(m[2].replace(',','')),'credit_minor':int(m[3].replace(',',''))} for m in re.finditer(pattern,j['expanded_journals_UI'])]
assert len(lines)==39,len(lines)
accounts={}
for line in lines:
 a=accounts.setdefault(line['code'],{'debit_minor':0,'credit_minor':0});a['debit_minor']+=line['debit_minor'];a['credit_minor']+=line['credit_minor']
def exported(name):
 rows={};total=None
 for cells in csv.reader((U/name).read_text(encoding='utf-8-sig').splitlines()):
  row=dict(c.split('=',1) for c in cells if '=' in c)
  if 'code' in row:rows[row['code']]=row
  else:total=row
 return rows,total
tb,tt=exported('trial-balance.csv');pl,pt=exported('profit-and-loss.csv');bs,bt=exported('balance-sheet.csv')
assert set(accounts)==set(tb)
for code,a in accounts.items():
 assert a['debit_minor']==int(tb[code]['debitMinor']) and a['credit_minor']==int(tb[code]['creditMinor'])
 a['debit_minus_credit']=a['debit_minor']-a['credit_minor']
 assert Decimal(tb[code]['balanceMinor'])==(-a['debit_minus_credit'] if code in ['2110','3100'] else a['debit_minus_credit'])
assert sum(a['debit_minor'] for a in accounts.values())==sum(a['credit_minor'] for a in accounts.values())==int(tt['debitMinor'])==int(tt['creditMinor'])==2184
assert tt['balanced']=='true' and accounts['1110']['debit_minus_credit']==148
assert accounts['1310']['debit_minus_credit']==152 and accounts['1160']['debit_minus_credit']==638
assert accounts['2110']['debit_minor']==accounts['2110']['credit_minor']==120
assert accounts['5210']['debit_minus_credit']==-48 and accounts['5220']['debit_minus_credit']==0
assert int(pt['expenseMinor'])==62 and int(pt['netIncomeMinor'])==-62
assert int(bt['assetsMinor'])==int(bt['equityMinor'])==int(bt['liabilitiesAndEquityMinor'])==938 and int(bt['liabilitiesMinor'])==0 and bt['balanced']=='true'
prior=json.loads((R/'docs/quality-round16-supplier-cash-link/ui/ledger-reports.json').read_text())
assert not(collections.Counter(re.findall(pattern,prior['expanded_journals_UI']))-collections.Counter(re.findall(pattern,j['expanded_journals_UI'])))
assert '1110 · USD الكمية: 0 · الدفترية: 0 YER' in j['currency_position_UI']
assert '1110 · EUR الكمية: 300 · الدفترية: 48 YER' in j['currency_position_UI']
assert 'receipt · 10 × 12 YER' in j['inventory_movement_UI'] and 'receipt · 2 × 16 YER' in j['inventory_movement_UI']
statement=json.loads((U/'supplier-statement-readback.json').read_text())['text'];assert 'الرصيد الجاري 0 رصيد دفتر الأستاذ 0' in statement and 'الكشف مطابق مع القيود' in statement
cash=json.loads((U/'closure-direct-cash-posted.json').read_text());assert '200 EUR' in cash['text'] and 'مدين = دائن = 32 YER' in cash['text']
invoice=re.search(r'PI-\d+',cash['text'])[0];assert j['currency_position_UI'].count('القيد: purchase:local-admin-company:'+invoice)==1
conversion=json.loads((U/'foreign-convert-posted.json').read_text())['text'];assert 'EUR الكمية: 500 · الدفترية: 80 YER' in conversion
for name,error in [('closure-paid-supplier-return','purchase_return_after_monetary_operation_requires_review'),('closure-direct-cash-return','purchase_foreign_cash_return_requires_linked_refund')]:assert error in json.loads((U/(name+'.json')).read_text())['text']
r={'passed_for_observed_scope':True,'actual_UI_document_count':16,'new_successful_UI_documents':2,'actual_journal_line_count':39,'prior_fourteen_journals_preserved':True,'accounts':accounts,'trial_balance_totals':tt,'profit_and_loss_totals':pt,'balance_sheet_totals':bt,'conversion':{'released_USD_minor':600,'released_carrying_YER':72,'received_EUR_minor':500,'received_carrying_YER':80,'realized_gain_YER':8},'direct_cash_purchase':{'invoice_id':invoice,'paid_EUR_minor':200,'paid_carrying_YER':32,'inventory_received_quantity':2,'inventory_received_value_YER':32,'journal_count':1,'additional_supplier_liability':0},'remaining_EUR_minor':300,'remaining_EUR_carrying_YER':48,'bank_functional_cash_YER':100,'inventory_quantity':12,'inventory_value_YER':152,'weighted_average_calculated_YER':'152/12 = 12.6666666667; no stock issue or count accepted in this attempt','supplier_statement_matched':True,'stock_receipts_matched':True,'inventory_count_or_variance_accepted':False,'supplier_return_accepted':False,'fiscal_year_transition_accepted':False,'S06_closed':False,'S07_closed':False,'S08_closed':False,'S09_closed':False,'release_allowed':False}
(U/'reconciliation.json').write_text(json.dumps(r,ensure_ascii=False,indent=2)+'\n');print(json.dumps(r,ensure_ascii=False,indent=2))
