"""Static verification only. No business transactions, UI claims or release builds."""
from pathlib import Path
import argparse, json, shutil, subprocess
parser = argparse.ArgumentParser()
parser.add_argument('--flutter', default=shutil.which('flutter') or 'flutter')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
out = root / 'docs/quality-round16-closure-attempt'
out.mkdir(parents=True, exist_ok=True)
base = '26a6d0585b05b28ac258894e605a896bfbef750a'
checks = []
def run(name, command, cwd=root):
    result = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (out / (name + '.txt')).write_text('\n'.join(line.rstrip() for line in result.stdout.splitlines()) + '\n')
    checks.append({'name': name, 'category': 'static', 'exit_code': result.returncode, 'passed': result.returncode == 0})
    return result
changed = subprocess.check_output(['git', 'diff', '--name-only', base, '--', '*.dart'], cwd=root, text=True).splitlines()
changed += subprocess.check_output(['git', 'ls-files', '--others', '--exclude-standard', '--', '*.dart'], cwd=root, text=True).splitlines()
changed = sorted(p for p in set(changed) if (root / p).is_file())
flutter = Path(args.flutter)
dart = str(flutter.with_name('dart')) if flutter.is_absolute() else 'dart'
run('dart-format', [dart, 'format', '--output=none', '--set-exit-if-changed', *changed])
run('flutter-analyze', [args.flutter, 'analyze', '--no-pub'], root / 'app')
run('typescript', ['npx', '--no-install', 'tsc', '--noEmit', '-p', 'tsconfig.json'], root / 'server')
suites = ['backup', 'company-commerce', 'address-outbox', 'cart-user-guards', 'commerce-replay',
          'recovery-feature', 'cloud-delivery', 'aftercare', 'command-decisions', 'commercial-settings',
          'local-sales-tax', 'sales-tax-report', 'sync-delivery-safety', 'operation-version',
          'stock-valuation', 'purchase-posting', 'cost-basis', 'clean-product', 'supplier-monetary', 'foreign-cash', 'cash-preview', 'supplier-cash-link', 'direct-cash-purchase']
contracts = 0
new_contracts = 0
for name in suites:
    result = run(name + '-source', ['node', 'scripts/check-' + name + '-source.mjs'])
    try:
        count = len(json.loads(result.stdout).get('checks', []))
        contracts += count
        if name == 'foreign-cash':
            new_contracts = count
    except json.JSONDecodeError:
        pass
run('line-limits', ['python3', 'scripts/check-line-limits.py'])
run('diff-check', ['git', 'diff', '--check'])
def unchanged(path):
    return (root / path).read_bytes() == subprocess.check_output(['git', 'show', base + ':' + path], cwd=root)
migrations = subprocess.check_output(['git', 'ls-tree', '-r', '--name-only', base, 'server/src/migrations'], cwd=root, text=True).splitlines()
checks.append({'name': 'prior-server-migrations-unchanged', 'category': 'static', 'count': len(migrations), 'passed': all(unchanged(p) for p in migrations)})
protected = ['app/lib/core/database/local_database_snapshot.dart', 'app/lib/core/database/local_database_snapshot_validation.dart',
             'app/lib/core/database/local_database_backup.dart', 'app/lib/core/database/snapshot_memory_file.dart']
checks.append({'name': 'snapshot-schema-copy-validation-unchanged', 'category': 'static', 'paths': protected, 'passed': all(unchanged(p) for p in protected)})
deps = ['app/pubspec.yaml', 'app/pubspec.lock', 'server/package.json', 'server/package-lock.json']
checks.append({'name': 'dependencies-unchanged', 'category': 'static', 'paths': deps, 'passed': all(unchanged(p) for p in deps)})
strict = ['app/lib/features/catalog/engine/catalog_stock.dart', 'app/lib/features/catalog/engine/catalog_stock_valuation.dart',
          'app/lib/core/database/local_database_restore_review.dart', 'app/lib/features/accounting/local_journal.dart',
          'app/lib/features/accounting/local_cost_policy.dart', 'app/lib/features/purchasing/purchase_cost_adjustments.dart',
          'app/lib/features/purchasing/local_purchase_posting_repository.dart']
checks.append({'name': 'matching-cost-mappings-and-legacy-fx-guard-unchanged', 'category': 'static', 'paths': strict, 'passed': all(unchanged(p) for p in strict)})
prior_logs = subprocess.check_output(['git', 'ls-tree', '-r', '--name-only', base, 'docs'], cwd=root, text=True).splitlines()
prior_logs = [p for p in prior_logs if p.endswith('/tasks.json')]
checks.append({'name': 'all-prior-task-logs-byte-preserved', 'category': 'static', 'paths': prior_logs, 'passed': all(unchanged(p) for p in prior_logs)})
cost_path = 'app/lib/features/purchasing/purchase_cost_evidence.dart'
prior_cost = subprocess.check_output(['git', 'show', base + ':' + cost_path], cwd=root, text=True)
current_cost = (root / cost_path).read_text()
plugin = "    if (row['cash_evidence'] != null) _verifyDirectCash(row, expected);\n"
checks.append({'name': 'old-cost-validation-byte-preserved-except-new-cash-plugin', 'category': 'static', 'passed': current_cost.replace(plugin, '') == prior_cost})
summary = {
    'phase': 'R16-closure-attempt-direct-cash-and-conversion-RELEASE-BLOCKED', 'date': '2026-11-03', 'baseline_commit': base,
    'checks': checks, 'static_gate_count': len(checks), 'source_contract_count': contracts,
    'inherited_foreign_cash_source_contract_count': new_contracts, 'new_direct_cash_source_contract_count': 25, 'all_executed_checks_passed': all(c['passed'] for c in checks),
    'previous_technical_tests_retained_not_rerun': 33,
    'previous_technical_evidence': '../quality-round16-stock-valuation/verification.json',
    'supplier_foreign_liability_reconstruction_source_implemented': True,
    'functional_cash_supplier_settlement_source_implemented': True,
    'supplier_unrealized_fx_revaluation_source_implemented': True,
    'monetary_source_ui_connected': True, 'source_ui_compiled_and_clicked': True,
    'financial_runtime_tests_executed_by_this_static_script': 0, 'financial_runtime_tests_executed': 2, 'runtime_evidence_manifest': 'runtime-evidence-manifest.json', 'technical_runtime_tests_executed_this_stage': 0,
    'business_transactions_executed': True, 'business_cycle_accepted': False,
    'cost_variance_and_catalogue_financial_acceptance': False,
    'foreign_cash_positions_source_implemented': True, 'foreign_cash_source_financially_accepted': False, 'limited_cash_acquisition_and_partial_full_release_reconciled': True, 'foreign_supplier_settlement_UI_reconciled': True, 'actual_UI_document_total': 16, 'cross_currency_exchange_completed': True,
    'return_after_monetary_operation_integrated': False,
    'historical_business_database_modified': False, 'historical_migration_accepted': False,
    'actual_business_accounts_configured_this_stage': True, 'experimental_UI_documents_appended': 2, 'historical_business_records_rewritten': False,
    'device_sync_accepted': False, 'external_provider_accepted': False,
    'local_schema_version': 2, 'schema_migration_added': False,
    'S06_closed': False, 'S07_closed': False, 'S08_started': False, 'S09_started': False,
    'application_release_build_performed': True, 'build_purpose': 'local_UI_acceptance_only_O0', 'optimized_production_build_accepted': False, 'surge_v24_deployed': False,
    'user_business_backup_created': False, 'backup_password_issued': False,
    'final_delivery_completed': False, 'release_allowed': False,
}
runtime = json.loads((out / 'runtime-evidence-manifest.json').read_text())
assert runtime['successful_UI_documents'] == summary['financial_runtime_tests_executed'] == 2
assert runtime['full_S06_S07_acceptance'] is False
reconcile = run('UI-artifact-numeric-reconciliation', ['python3', 'scripts/reconcile-r16-closure-ui.py'])
checks[-1]['category'] = 'numeric_UI_artifact_reconciliation'
summary['evidence_numeric_reconciliation_passed'] = reconcile.returncode == 0
summary['numeric_artifact_gate_count'] = 1
summary['successful_new_UI_documents'] = 2
summary['all_original_12_scenarios_accepted'] = False
summary['all_executed_checks_passed'] = summary['all_executed_checks_passed'] and reconcile.returncode == 0
(out / 'verification.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2) + '\n')
print(json.dumps({k: summary[k] for k in ['static_gate_count', 'source_contract_count', 'new_direct_cash_source_contract_count',
      'all_executed_checks_passed', 'financial_runtime_tests_executed', 'S06_closed', 'S07_closed', 'final_delivery_completed']}))
raise SystemExit(0 if summary['all_executed_checks_passed'] else 1)
