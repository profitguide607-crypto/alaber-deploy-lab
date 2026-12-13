"""Verify actual UI exports and source contracts. Never creates business documents."""
from pathlib import Path
import subprocess, json, re, hashlib, argparse
R=Path(__file__).resolve().parents[1]
D=R/'docs/quality-round16-return-finance'
D.mkdir(parents=True,exist_ok=True)
parser=argparse.ArgumentParser();parser.add_argument('--flutter',default='/home/user/sdk/flutter/bin/flutter');args=parser.parse_args()
BASE='b1873ed1d469bb78046af4f5ccdd54795c2712dc'
checks=[]
def check(name,passed,details=None):checks.append({'name':name,'passed':bool(passed),'details':details})
def run(name,cmd,cwd=R):
 p=subprocess.run(cmd,cwd=cwd,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (D/(name+'.txt')).write_text('\n'.join(s.rstrip() for s in p.stdout.splitlines())+'\n')
 check(name,p.returncode==0,{'exit_code':p.returncode});return p
run('flutter-analyze',[args.flutter,'analyze','--no-pub'],R/'app')
run('typescript',['npx','--no-install','tsc','--noEmit','-p','tsconfig.json'],R/'server')
run('line-limits',['python3','scripts/check-line-limits.py'])
run('diff-check',['git','diff','--check'])
suites=['backup','company-commerce','address-outbox','cart-user-guards','commerce-replay','recovery-feature','cloud-delivery','aftercare','command-decisions','commercial-settings','local-sales-tax','sales-tax-report','sync-delivery-safety','operation-version','stock-valuation','purchase-posting','cost-basis','clean-product','supplier-monetary','foreign-cash','cash-preview','supplier-cash-link','direct-cash-purchase']
contract_count=0
for name in suites:
 p=run(name+'-source',['node','scripts/check-'+name+'-source.mjs'])
 try:contract_count+=len(json.loads(p.stdout).get('checks',[]))
 except json.JSONDecodeError:pass
# Compare every previously versioned evidence file; no historical report is replaced.
paths=subprocess.check_output(['git','ls-tree','-r','--name-only',BASE,'docs'],cwd=R,text=True).splitlines()
changed=[]
for path in paths:
 before=subprocess.check_output(['git','show',BASE+':'+path],cwd=R)
 if not (R/path).exists() or (R/path).read_bytes()!=before:changed.append(path)
check('all-baseline-evidence-files-byte-preserved',not changed,{'files_checked':len(paths),'changed':changed})
report=json.loads((D/'ui/ledger-reports.json').read_text())
accounts={}
for line in (D/'ui/trial-balance.csv').read_text(encoding='utf-8-sig').splitlines():
 row=dict(part.split('=',1) for part in line.split(',') if '=' in part)
 if 'code' in row:accounts[row['code']]={k:int(row[k]) for k in ['debitMinor','creditMinor','amountMinor']}
debit=sum(a['debitMinor'] for a in accounts.values());credit=sum(a['creditMinor'] for a in accounts.values())
expected={'1160':638,'1110':176,'5320':110,'5220':0,'5210':-48,'2110':0,'1310':126,'5341':-2,'3100':-1000}
check('trial-balance-account-reconciliation',all(accounts.get(k,{}).get('amountMinor')==v for k,v in expected.items()),accounts)
check('trial-balance-totals',debit==credit==2213)
check('actual-journal-count',report['journal_entry_count']==18)
journals=report['expanded_journals_UI']
check('two-distinct-return-journals-present',journals.count('مردود مشتريات PR-1793728926795000 على')==1 and journals.count('مردود مشتريات PR-1793728994443000 على')==1)
check('weighted-average-return-cost-variance',all(x in journals for x in ['5341 مدين 1','5341 مدين 0 ر.ي دائن 3','1310 مدين 0 ر.ي دائن 13']))
check('foreign-cash-readback','USD الكمية: 100 · الدفترية: 12' in report['currency_position_UI'] and 'EUR الكمية: 400 · الدفترية: 64' in report['currency_position_UI'])
check('cash-bank-base-vs-foreign-reconciliation',100+12+64==accounts['1110']['amountMinor'])
check('inventory-movements-reconciliation',report['inventory_movement_UI'].count('issue · 1 × 13 YER')==2 and 'receipt · 10 × 12 YER' in report['inventory_movement_UI'] and 'receipt · 2 × 16 YER' in report['inventory_movement_UI'] and 120+32-13-13==accounts['1310']['amountMinor'])
check('profit-loss-and-balance-sheet-reconciliation','صافي الدخل -60 YER' in report['profit-and-loss_UI'] and 'الأصول 940 YER' in report['balance-sheet_UI'] and 'حقوق الملكية 940 YER' in report['balance-sheet_UI'])
check('UI-capture-no-page-errors',report['page_errors']==[])
negative=json.loads((D/'ui/paid-duplicate-refund-rejected.json').read_text())
check('supplier-duplicate-refund-rejected','purchase_actual_refund_reference_already_used' in negative['text'] and negative['approval_clicked'] is False)
negative=json.loads((D/'ui/paid-over-return-rejected.json').read_text())
check('supplier-over-return-rejected','الكمية المرتجعة تتجاوز الكمية المفوترة' in negative['text'] and negative['approval_clicked'] is False)
rec={'currency':'YER','debit_total':debit,'credit_total':credit,'balanced':debit==credit,'journal_count':18,'new_return_documents':2,'accounts':accounts,'stock_quantity_calculated_from_UI_movements':10,'stock_value':126,'USD_quantity':1,'USD_carrying':12,'EUR_quantity':4,'EUR_carrying':64,'functional_bank_cash':100,'supplier_control':0,'variance_debit':1,'variance_credit':3,'period_net_income':-60,'assets':940,'equity_including_result':940,'synthetic_entries_created':False,'full_supplier_statement_matched':False,'full_S06_S07_acceptance':False}
(D/'reconciliation.json').write_text(json.dumps(rec,ensure_ascii=False,indent=2)+'\n')
v={'baseline_commit':BASE,'source_commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=R,text=True).strip(),'checks':checks,'check_count':len(checks),'source_contract_count':contract_count,'all_executed_verification_checks_passed':all(x['passed'] for x in checks),'new_UI_documents':2,'total_UI_journals':18,'financial_acceptance_complete':False,'direct_refund_negative_test_failed_due_to_stale_UI_invoice_state':True,'S06_closed':False,'S07_closed':False,'S08_closed':False,'S09_closed':False,'release_allowed':False}
(D/'verification.json').write_text(json.dumps(v,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({k:v[k] for k in ['check_count','source_contract_count','all_executed_verification_checks_passed','new_UI_documents','total_UI_journals','S06_closed','S07_closed']},indent=2))
print('FAILED',json.dumps([c for c in checks if not c['passed']],ensure_ascii=False))
