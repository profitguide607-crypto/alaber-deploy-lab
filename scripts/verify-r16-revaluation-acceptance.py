"""Verify persisted UI artifacts only; never generate financial transactions."""
from pathlib import Path
import hashlib,json,subprocess
R=Path(__file__).resolve().parents[1]
D=R/'docs/quality-round16-revaluation-acceptance'
BASE='ce2691042bd65972e6a9db258428d23a82989ac6'
checks=[]
def check(name,passed,**extra):checks.append({'name':name,'passed':bool(passed),**extra})
p=subprocess.run(['python3','scripts/reconcile-r16-cash-ui-exports.py'],cwd=R,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
(D/'numeric-reconciliation.txt').write_text('\n'.join(x.rstrip() for x in p.stdout.splitlines())+'\n')
check('read-only-UI-artifact-numeric-reconciliation',p.returncode==0,scope='9 UI journals, 22 journal lines, trial balance, income statement, balance sheet and currency position')
m=json.loads((D/'runtime-evidence-manifest.json').read_text());rec=json.loads((D/'ui/reconciliation.json').read_text())
check('actual-artifact-sha256-integrity',all((D/f['path']).stat().st_size==f['bytes'] and hashlib.sha256((D/f['path']).read_bytes()).hexdigest()==f['sha256'] for f in m['files']),file_count=len(m['files']))
check('four-distinct-new-UI-documents-not-nine-new-tests',m['new_successful_UI_documents']==4 and m['successful_UI_documents_total']==9 and len({x['journal_id'] for x in m['new_documents']})==4)
check('previous-five-UI-documents-still-visible',rec['old_five_documents_preserved_in_UI'])
changed=subprocess.check_output(['git','diff','--name-only',BASE,'--','app','server'],cwd=R,text=True).strip()
untracked=subprocess.check_output(['git','ls-files','--others','--exclude-standard','--','app','server'],cwd=R,text=True).strip()
check('tested-core-source-unchanged-after-local-O0-build',not changed and not untracked,tested_source_commit=m['tested_source_commit'])
old=subprocess.check_output(['git','ls-tree','-r','--name-only',BASE,'docs'],cwd=R,text=True).splitlines()
check('all-prior-recorded-docs-byte-preserved',all((R/name).read_bytes()==subprocess.check_output(['git','show',BASE+':'+name],cwd=R) for name in old),file_count=len(old))
cases=json.loads((D/'postponed-tests.json').read_text())['cases']
check('twelve-original-scenarios-retained-with-no-full-closure',len(cases)==12 and len({c['id'] for c in cases})==12 and all(c['status']!='PASS' for c in cases))
check('external-environment-gaps-distinct-from-software-blockers',next(c for c in cases if c['id']=='UI-M08')['status']=='BLOCKED_SOFTWARE' and all(next(c for c in cases if c['id']==name)['status']=='DEFERRED_EXTERNAL_ENVIRONMENT' for name in ['UI-M11','UI-M12']))
attempt=json.loads((D/'automation-attempts/partial-first-scroll-result.json').read_text())
check('failed-automation-attempt-kept-not-relabelled-success',attempt['request_trace']['validation_passed'] and not attempt['approval_clicked_once'] and attempt['preview_approval_button_count']==0)
check('same-year-FX-gain-reclassified-not-duplicated',rec['revaluation_gain_YER']==20 and rec['partial_reclassification_YER']+rec['remaining_reclassification_YER']==20 and rec['unrealized_FX_account_5220_net_YER']==0 and rec['realized_FX_account_5210_credit_YER']==20)
check('no-supplier-inventory-or-cross-year-acceptance-claim',all(rec[x] is False for x in ['supplier_statement_matched','inventory_statement_matched','closed_period_year_transition_tested','full_S06_S07_acceptance']))
p=subprocess.run(['git','diff','--check'],cwd=R,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
check('git-diff-check',p.returncode==0)
for name in ['reconcile-r16-cash-ui-exports.py','verify-r16-revaluation-acceptance.py']:compile((R/'scripts'/name).read_text(),name,'exec')
check('verification-scripts-syntax',True)
prior=json.loads((R/'docs/quality-round16-preview-acceptance/verification.json').read_text())
check('prior-static-source-verification-retained',prior['all_executed_checks_passed'] and prior['static_gate_count']==31 and prior['source_contract_count']==759)
result={'phase':'R16 same-year foreign cash revaluation actual UI acceptance subset','baseline_commit':BASE,'checks':checks,'evidence_verification_gate_count':len(checks),'all_executed_checks_passed':all(c['passed'] for c in checks),'inherited_static_source_verification':{'path':'../quality-round16-preview-acceptance/verification.json','gates':31,'source_contracts':759,'rerun_this_batch':False},'actual_new_UI_documents':4,'actual_UI_documents_total':9,'runtime_business_transactions_executed_by_this_script':0,'numeric_reconciliation_passed':rec['passed_for_observed_scope'],'same_year_cash_subcycle_accepted':True,'financial_acceptance':False,'S06_closed':False,'S07_closed':False,'S08_started':False,'S09_started':False,'surge_v24_deployed':False,'final_delivery_completed':False,'release_allowed':False}
(D/'verification.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({k:result[k] for k in ['evidence_verification_gate_count','all_executed_checks_passed','actual_new_UI_documents','actual_UI_documents_total','S06_closed','S07_closed']},indent=2))
raise SystemExit(0 if result['all_executed_checks_passed'] else 1)
