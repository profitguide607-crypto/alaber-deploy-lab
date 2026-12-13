"""Static verification only; never create financial transactions or release builds."""
from pathlib import Path
import argparse, json, re, shutil, subprocess
parser=argparse.ArgumentParser();parser.add_argument('--flutter',default=shutil.which('flutter') or 'flutter');args=parser.parse_args()
root=Path(__file__).resolve().parents[1]
out=root/'docs/quality-round16-cost-basis';out.mkdir(parents=True,exist_ok=True)
base='24a4b4d9bca0c139d52197e7f14160946fa5db56';checks=[]
def run(name,command,cwd=root):
 result=subprocess.run(command,cwd=cwd,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (out/(name+'.txt')).write_text('\n'.join(line.rstrip() for line in result.stdout.splitlines())+'\n')
 checks.append({'name':name,'category':'static','exit_code':result.returncode,'passed':result.returncode==0})
 return result
changed=subprocess.check_output(['git','diff','--name-only',base,'--','*.dart'],cwd=root,text=True).splitlines()
changed+=subprocess.check_output(['git','ls-files','--others','--exclude-standard','--','*.dart'],cwd=root,text=True).splitlines()
changed=sorted(p for p in set(changed) if (root/p).is_file())
flutter=Path(args.flutter);dart=str(flutter.with_name('dart')) if flutter.is_absolute() else 'dart'
run('dart-format',[dart,'format','--output=none','--set-exit-if-changed',*changed])
run('flutter-analyze',[args.flutter,'analyze','--no-pub'],root/'app')
run('typescript',['npx','--no-install','tsc','--noEmit','-p','tsconfig.json'],root/'server')
suites=['backup','company-commerce','address-outbox','cart-user-guards','commerce-replay','recovery-feature','cloud-delivery','aftercare','command-decisions','commercial-settings','local-sales-tax','sales-tax-report','sync-delivery-safety','operation-version','stock-valuation','purchase-posting','cost-basis','clean-product']
contracts=0;new_contracts=0
for name in suites:
 result=run(name+'-source',['node','scripts/check-'+name+'-source.mjs'])
 try:
  count=len(json.loads(result.stdout).get('checks',[]));contracts+=count
  if name=='cost-basis':new_contracts=count
 except json.JSONDecodeError:pass
run('line-limits',['python3','scripts/check-line-limits.py'])
run('diff-check',['git','diff','--check'])
def unchanged(path):return (root/path).read_bytes()==subprocess.check_output(['git','show',base+':'+path],cwd=root)
migrations=subprocess.check_output(['git','ls-tree','-r','--name-only',base,'server/src/migrations'],cwd=root,text=True).splitlines()
checks.append({'name':'prior-server-migrations-unchanged','category':'static','count':len(migrations),'passed':all(unchanged(p) for p in migrations)})
protected=['app/lib/core/database/local_database_snapshot.dart','app/lib/core/database/local_database_snapshot_validation.dart','app/lib/core/database/local_database_backup.dart','app/lib/core/database/snapshot_memory_file.dart']
checks.append({'name':'snapshot-schema-copy-validation-unchanged','category':'static','paths':protected,'passed':all(unchanged(p) for p in protected)})
deps=['app/pubspec.yaml','app/pubspec.lock','server/package.json','server/package-lock.json']
checks.append({'name':'dependencies-unchanged','category':'static','paths':deps,'passed':all(unchanged(p) for p in deps)})
strict=['app/lib/features/catalog/engine/catalog_stock.dart',
 'app/lib/features/catalog/engine/catalog_stock_valuation.dart',
 'app/lib/core/database/local_database_restore_review.dart']
checks.append({'name':'strict-stock-matching-and-restore-quarantine-byte-unchanged',
 'category':'static','paths':strict,'passed':all(unchanged(p) for p in strict)})
prior=json.loads((root/'docs/quality-round16-stock-valuation/verification.json').read_text())
summary={'phase':'R16-S06-S07-cost-basis','date':'2026-11-03','baseline_commit':base,
 'checks':checks,'static_gate_count':len(checks),'source_contract_count':contracts,
 'new_cost_basis_source_contract_count':new_contracts,
 'all_executed_checks_passed':all(c['passed'] for c in checks),
 'previous_technical_tests_retained_not_rerun':prior['nonfinancial_technical_tests_passed'],
 'previous_technical_evidence':'../quality-round16-stock-valuation/verification.json',
 'technical_runtime_tests_executed_this_stage':0,'financial_runtime_tests_executed':0,
 'business_transactions_executed':False,'historical_business_database_modified':False,
 'business_cycle_accepted':False,'purchase_financial_ui_accepted':False,
 'purchase_duplicate_inventory_posting_source_fixed':True,'fictional_BASE_journal_removed_for_new_documents':True,
 'historical_BASE_or_duplicate_journals_deleted':False,
 'net_discounted_stock_and_input_tax_separated':True,
 'foreign_rate_snapshot_source_implemented':True,
 'inventory_cost_variance_source_implemented':True,'catalog_adjustment_valuation_source_implemented':True,
 'independent_document_rounding_source_implemented':True,'frozen_basis_replay_verification_implemented':True,
 'dedicated_existing_account_mapping_source_implemented':True,
 'actual_business_accounts_configured_this_stage':False,'financial_cost_variance_accepted':False,
 'legacy_fictitious_fx_helper_blocked':True,
 'realized_unrealized_fx_completed':False,'historical_migration_accepted':False,
 'device_sync_accepted':False,'external_provider_accepted':False,
 'local_schema_version':2,'schema_migration_added':False,
 'backup_schema_validation_relaxed':False,'application_release_build_performed':False,
 'surge_v24_deployed':False,'frontend_backup_restore_accepted':False,
 'user_business_backup_created':False,'backup_password_issued':False,
 'final_delivery_completed':False,'production_ready':False,'release_allowed':False}
(out/'verification.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2)+'\n')
print(json.dumps({k:summary[k] for k in ['static_gate_count','source_contract_count','new_cost_basis_source_contract_count','all_executed_checks_passed','technical_runtime_tests_executed_this_stage','business_cycle_accepted','final_delivery_completed']},ensure_ascii=False))
raise SystemExit(0 if summary['all_executed_checks_passed'] else 1)
