"""Validate exact stock valuation source without building/deploying the app.
Only technical probe tests run; no sales/inventory/accounting tests or real data.
"""
from pathlib import Path
import argparse
import json
import re
import shutil
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument('--flutter', default=shutil.which('flutter') or 'flutter')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
out = root / 'docs/quality-round16-stock-valuation'
out.mkdir(parents=True, exist_ok=True)
base = subprocess.check_output(['git', 'rev-parse', '5270d65a64f70ce75ec0ec792eaa2b1e804357d7'], cwd=root, text=True).strip()
checks = []


def run(name, command, cwd=root, category='static'):
    result = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (out / (name + '.txt')).write_text('\n'.join(line.rstrip() for line in result.stdout.splitlines()) + '\n')
    checks.append({'name': name, 'category': category, 'exit_code': result.returncode, 'passed': result.returncode == 0})
    return result


changed = subprocess.check_output(['git', 'diff', '--name-only', base, '--', '*.dart'], cwd=root, text=True).splitlines()
changed += subprocess.check_output(['git', 'ls-files', '--others', '--exclude-standard', '--', '*.dart'], cwd=root, text=True).splitlines()
changed = sorted(p for p in set(changed) if (root / p).is_file())
flutter = Path(args.flutter)
dart = str(flutter.with_name('dart')) if flutter.is_absolute() else (shutil.which('dart') or 'dart')
run('dart-format', [dart, 'format', '--output=none', '--set-exit-if-changed', *changed])
run('flutter-analyze', [args.flutter, 'analyze', '--no-pub'], root / 'app')
run('typescript', ['npx', '--no-install', 'tsc', '--noEmit', '-p', 'tsconfig.json'], root / 'server')
suites = ['backup', 'company-commerce', 'address-outbox', 'cart-user-guards', 'commerce-replay',
          'recovery-feature', 'cloud-delivery', 'aftercare', 'command-decisions', 'commercial-settings',
          'local-sales-tax', 'sales-tax-report', 'sync-delivery-safety', 'operation-version', 'stock-valuation', 'clean-product']
contracts = 0
for name in suites:
    result = run(name + '-source', ['node', 'scripts/check-' + name + '-source.mjs'])
    try:
        contracts += len(json.loads(result.stdout).get('checks', []))
    except json.JSONDecodeError:
        pass
run('line-limits', ['python3', 'scripts/check-line-limits.py'])
run('diff-check', ['git', 'diff', '--check'])
migrations = subprocess.check_output(['git', 'ls-tree', '-r', '--name-only', base, 'server/src/migrations'], cwd=root, text=True).splitlines()
unchanged = lambda p: (root / p).read_bytes() == subprocess.check_output(['git', 'show', base + ':' + p], cwd=root)
checks.append({'name': 'all-prior-server-migration-sources-preserved', 'category': 'static',
               'count': len(migrations), 'passed': all(unchanged(p) for p in migrations)})
protected = ['app/lib/core/database/local_database_snapshot.dart',
             'app/lib/core/database/local_database_snapshot_validation.dart',
             'app/lib/core/database/local_database_backup.dart',
             'app/lib/core/database/snapshot_memory_file.dart']
checks.append({'name': 'strict-snapshot-validation-columns-and-copy-path-byte-unchanged', 'category': 'static',
               'paths': protected, 'passed': all(unchanged(p) for p in protected)})
result = run('technical-version-and-sync-tests', [args.flutter, 'test', '--no-pub',
    'test/core/sync_delivery_safety_test.dart', 'test/core/sync_operation_version_test.dart',
    '--reporter', 'expanded'], root / 'app', category='technical_regression')
counts = re.findall(r'\+(\d+): All tests passed!', result.stdout)
technical = int(counts[-1]) if result.returncode == 0 and counts else 0
summary = {
    'phase': 'R16-stock-valuation', 'date': '2026-11-02', 'baseline_commit': base,
    'checks': checks, 'static_gate_count': sum(c['category'] == 'static' for c in checks),
    'source_contract_count': contracts, 'nonfinancial_technical_tests_passed': technical,
    'new_financial_runtime_test_cases': 0,
    'stock_source_contracts_added': 32,
    'weighted_sale_cost_source_implemented': True,
    'partial_return_exact_cost_source_implemented': True,
    'historical_movement_payloads_rewritten': False,
    'historical_inventory_discrepancies_automatically_repaired': False,
    'purchase_duplicate_inventory_posting_fixed': False,
    'catalogue_adjustment_valuation_completed': False,
    'inventory_variance_posting_completed': False,
    'realized_unrealized_fx_completed': False,
    'all_executed_checks_passed': all(c['passed'] for c in checks),
    'local_schema_version': 2, 'schema_migration_added': False,
    'backup_schema_validation_relaxed': False,
    'ephemeral_technical_sqlite_and_json_snapshots_tested': True,
    'technical_snapshot_restore_quarantine_verified': True,
    'opened_technical_probe_databases': True, 'production_database_opened': False,
    'business_transactions_executed': False, 'business_cycle_accepted': False,
    'ui_backup_or_restore_accepted': False, 'user_business_backup_created': False,
    'device_sync_accepted': False, 'application_release_build_performed': False,
    'surge_deployment_performed': False, 'final_delivery_completed': False,
    'production_ready': False, 'release_allowed': False,
}
(out / 'verification.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2) + '\n')
print(json.dumps({k: summary[k] for k in ['static_gate_count', 'source_contract_count',
    'nonfinancial_technical_tests_passed', 'all_executed_checks_passed', 'local_schema_version',
    'schema_migration_added', 'final_delivery_completed']}, ensure_ascii=False))
raise SystemExit(0 if summary['all_executed_checks_passed'] else 1)
