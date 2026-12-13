"""Read-only checks of source and actual UI evidence; no business transaction generation."""
from pathlib import Path
import subprocess,json,hashlib
R=Path(__file__).resolve().parents[1];D=R/'docs/quality-round17-closure-progress';D.mkdir(parents=True,exist_ok=True)
BASE='3020031de595dbb7a25b9b50dbd2a67252cff6ab';checks=[]
def check(name,ok,detail=None):checks.append({'name':name,'passed':bool(ok),'detail':detail})
def run(name,cmd,cwd=R):
 p=subprocess.run(cmd,cwd=cwd,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (D/(name+'.txt')).write_text('\n'.join(x.rstrip() for x in p.stdout.splitlines())+'\n');check(name,p.returncode==0,{'exit_code':p.returncode});return p
run('analyze',['/home/user/sdk/flutter/bin/flutter','analyze','--no-pub'],R/'app')
run('typescript',['npx','--no-install','tsc','--noEmit','-p','tsconfig.json'],R/'server')
run('line-limits',['python3','scripts/check-line-limits.py'])
run('diff-check',['git','diff','--check'])
suites=['backup','company-commerce','address-outbox','cart-user-guards','commerce-replay','recovery-feature','cloud-delivery','aftercare','command-decisions','commercial-settings','local-sales-tax','sales-tax-report','sync-delivery-safety','operation-version','stock-valuation','purchase-posting','cost-basis','clean-product','supplier-monetary','foreign-cash','cash-preview','supplier-cash-link','direct-cash-purchase'];contracts=0
for suite in suites:
 p=run(suite+'-source',['node','scripts/check-'+suite+'-source.mjs'])
 try:contracts+=len(json.loads(p.stdout)['checks'])
 except (ValueError,KeyError):pass
changed=subprocess.check_output(['git','diff','--name-only',BASE,'--','docs','server/src/migrations','app/lib/core/database/local_database_snapshot.dart'],cwd=R,text=True).splitlines()
check('historical-evidence-and-migrations-preserved',all(x.startswith('docs/quality-round17-closure-progress/') for x in changed),changed)
reports=json.loads((D/'ui/ledger-reports.json').read_text());rows={}
for line in (D/'ui/trial-balance.csv').read_text(encoding='utf-8-sig').splitlines():
 row=dict(c.split('=',1) for c in line.split(',') if '=' in c)
 if 'code' in row:rows[row['code']]={k:int(row[k]) for k in ['debitMinor','creditMinor','amountMinor']}
expected={'1160':638,'1110':164,'2110':0,'1310':115,'5210':-48,'5220':0,'5320':110,'5341':9,'5342':0,'5343':12,'3100':-1000}
check('trial-balance-exact-rows',all(rows.get(k,{}).get('amountMinor')==v for k,v in expected.items()),rows)
check('trial-balance-total-2396',sum(x['debitMinor'] for x in rows.values())==sum(x['creditMinor'] for x in rows.values())==2396)
check('actual-journal-count-28',reports['journal_entry_count']==28)
j=reports['expanded_journals_UI'];check('supplier-revaluation-and-explicit-reclassification',all(t in j for t in ['إعادة تقييم ذمة مورد أجنبية','5210 مدين 2 ر.ي دائن 0','5220 مدين 0 ر.ي دائن 2']))
check('nonzero-rounding-then-release',rows['5342']['debitMinor']==rows['5342']['creditMinor']==1)
check('weighted-stock-count-ledger',rows['5343']['debitMinor']==12 and 'حركة مخزون issue · 1 × 12' in j)
supplier=reports['supplier_statement_UI'];check('detailed-supplier-statement-reconciles','الكشف مطابق مع القيود' in supplier and 'الرصيد الجاري 0 رصيد دفتر الأستاذ 0' in supplier and '1612' in supplier and '512' in supplier and '1100' in supplier)
check('profit-loss-and-balance-sheet','صافي الدخل -83 YER' in reports['profit-and-loss_UI'] and 'الأصول 917 YER' in reports['balance-sheet_UI'] and 'حقوق الملكية 917 YER' in reports['balance-sheet_UI'])
for mode in ['paid','direct']:
 d=json.loads((D/'ui'/(mode+'-duplicate-refund-rejected.json')).read_text());check(mode+'-duplicate-refund-rejected','purchase_actual_refund_reference_already_used' in d['text'] and d['approval_clicked'] is False)
restore=json.loads((D/'backup-roundtrip-comparison.json').read_text());check('encrypted-SQLite-roundtrip-all-222-entities',restore['all_business_entity_rows_identical'] and restore['business_entity_count']==222 and restore['sync_rows_identical'] and restore['images_identical'] and restore['private_entity_types_absent'])
b=json.loads((D/'backup-integrity.json').read_text());check('actual-SQLite-integrity-and-media',b['SQLite_integrity_check']=='ok' and b['AES_GCM_authenticated'] and b['images_count']==1 and b['external_images_count']==0)
for name in ['trial-balance-during-outage','trial-balance-repeated-offline']:
 d=json.loads((D/'ui'/(name+'.json')).read_text());check(name,'2,396 YER' in d['text'] and 'متوازن نعم' in d['text'])
d=json.loads((D/'ui/journals-after-resume.json').read_text());check('resume-no-new-journals','28 قيد' in d['text'])
check('report-capture-no-page-errors',reports['page_errors']==[])
# Do not count the second tab login screen as proof that the origin lock passed.
source=(R/'app/lib/features/purchasing/purchase_invoice_lifecycle.dart').read_text();check('prefill-scope-guard-source','generation != _scopeGeneration' in source and 'widget.returnAgainstInvoiceId != invoiceId' in source)
secret=Path('/home/user/r17-private/SQLite-backup-password.txt').read_text().strip().encode();leaks=[]
for p in D.rglob('*'):
 if p.is_file() and secret in p.read_bytes():leaks.append(str(p.relative_to(D)))
check('backup-password-not-in-evidence',not leaks,leaks)
rec={'currency':'YER','journal_count':28,'new_UI_documents':10,'total_debit':2396,'total_credit':2396,'accounts':rows,'stock_quantity':10,'stock_value':115,'bank_functional_cash':88,'USD_quantity':1,'USD_carrying':12,'EUR_quantity':4,'EUR_carrying':64,'bank_reconciled':88+12+64==rows['1110']['amountMinor'],'supplier_control':0,'supplier_document_receipts_minor_USD':1612,'supplier_document_returns_offset_minor_USD':512,'supplier_payments_minor_USD':1100,'supplier_statement_reconciles':True,'period_income':-83,'assets':917,'equity':917,'synthetic_entries_created':False,'prior_year_transition_accepted':False,'S06_closed':False,'S07_closed':False}
(D/'reconciliation.json').write_text(json.dumps(rec,ensure_ascii=False,indent=2)+'\n')
v={'baseline_commit':BASE,'source_commit':subprocess.check_output(['git','rev-parse','HEAD'],cwd=R,text=True).strip(),'checks':checks,'verification_gate_count':len(checks),'source_contract_count':contracts,'all_executed_verification_checks_passed':all(c['passed'] for c in checks),'new_UI_documents':10,'UI_journals_total':28,'encrypted_SQLite_restore_accepted_for_observed_scope':True,'all_financial_acceptance_complete':False,'second_tab_lock_UI_accepted':False,'remote_sync_accepted':False,'S06_closed':False,'S07_closed':False,'S08_closed':False,'S09_closed':False,'release_allowed':False}
(D/'verification.json').write_text(json.dumps(v,ensure_ascii=False,indent=2)+'\n');print(json.dumps({k:x for k,x in v.items() if k!='checks'},indent=2));print('FAILED',json.dumps([c for c in checks if not c['passed']],ensure_ascii=False))
