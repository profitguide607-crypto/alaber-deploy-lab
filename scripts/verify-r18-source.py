from pathlib import Path
import subprocess,json,sys
R=Path(__file__).resolve().parents[1];O=R/'.quality-r18-source-check';O.mkdir(exist_ok=True)
def read(p):return (R/p).read_text()
def run(name,args,cwd=R):
 p=subprocess.run(args,cwd=cwd,text=True,stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
 (O/(name+'.txt')).write_text(p.stdout)
 return {'name':name,'passed':p.returncode==0,'exit_code':p.returncode,'evidence':name+'.txt','kind':'static_source_or_typecheck_not_accounting_acceptance'}
checks=[]
checks.append(run('typescript',['npx','--no-install','tsc','--noEmit','-p','tsconfig.json'],R/'server'))
checks.append(run('line-limits',['python3','scripts/check-line-limits.py']))
for name in ['check-purchase-posting-source.mjs','check-supplier-monetary-source.mjs','check-foreign-cash-source.mjs','check-sync-delivery-safety-source.mjs','check-company-commerce-source.mjs','check-clean-product-source.mjs']:
 checks.append(run(name[:-4],['node','scripts/'+name]))
review=read('app/lib/features/accounting/local_fiscal_review.dart');panel=read('app/lib/features/account/local_fiscal_review_panel.dart');sync=read('app/lib/core/sync/sync_engine.dart');lock=read('app/lib/core/database/web_workspace_lock.dart');auth=read('app/lib/features/auth/auth_repository.dart');server=read('server/src/accounting/accounting.service.ts');bs=server.split('  balanceSheet(')[1].split('  closePeriod(')[0]
contracts={
'fiscal_read_only_no_writes':all(x not in review for x in ['store.put(','.execute(','.postReturn(','.postCash(']),
'fiscal_explicit_not_close_or_open_document':"'annual_close_posted': false" in review and "'opening_document_posted': false" in review,
'fiscal_no_synthetic_entry':"'opening_is_read_only_cumulative_balance_not_new_document': true" in review,
'fiscal_safe_integers_and_bigint':'9007199254740991' in review and 'BigInt.zero' in review,
'fiscal_dates_validate_round_trip':"parsed.toIso8601String().substring(0, 10) != value" in review,
'fiscal_year_end_blocks_real_clock':"'fiscal_year_not_ended'" in review and 'DateTime.now().toUtc()' in review,
'fiscal_current_positions_not_historical_snapshot':'current_cash_positions_not_historical_snapshot' in review and 'current_supplier_positions_not_historical_snapshot' in review,
'fiscal_FX_zero_net_not_claimed_accepted':"'FX_rollforward_accepted': false" in review and 'supplier_foreign_year_end_position_review_required' in review,
'fiscal_live_identity_scope_and_permission':all(x in panel for x in ['reports:read','_generation','selectedCompanyProvider',"store.get('session_user'",'identical(db,']),
'sync_serialize_across_engine_instances':all(x in sync for x in ['static final _databaseRuns = Expando<Object>', '_databaseRuns[database] != null','_databaseRuns[database] = runToken','identical(_databaseRuns[database], runToken)','_databaseRuns[database] = null']),
'sync_quarantine_not_removed':'database.requiresRestoreReview' in sync,
'web_lock_no_steal_or_fallback':'ifAvailable: true' in lock and 'steal:' not in lock and 'WorkspaceAccessError(WorkspaceAccessError.inUse)' in lock,
'lock_error_not_network':'if (error is WorkspaceAccessError) return error.message;' in auth,
'server_balance_sheet_expense_reduces_equity':'sum(l.credit_minor-l.debit_minor)' in bs and 'ELSE l.debit_minor-l.credit_minor END),0) AS net' not in bs,
'server_balance_sheet_company_scoped_lines_and_entries':'l.company_id=a.company_id' in bs and 'e.company_id=a.company_id' in bs,
}
for n,v in contracts.items(): checks.append({'name':n,'passed':v,'kind':'static_source_contract_not_runtime_acceptance'})
result={'baseline':'b0ef61d71f5f5d66ffa320e02e04c6c575259029','checks':checks,'check_count':len(checks),'all_passed':all(c['passed'] for c in checks),'new_business_documents_created':0,'all_accounting_acceptance_complete':False,'release_allowed':False}
(O/'source-verification.json').write_text(json.dumps(result,ensure_ascii=False,indent=2)+'\n')
print(json.dumps(result,ensure_ascii=False,indent=2))
sys.exit(0 if result['all_passed'] else 1)
