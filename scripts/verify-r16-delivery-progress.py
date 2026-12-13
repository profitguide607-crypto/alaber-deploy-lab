"""Reproducible delivery-progress verification, never a final release approval.
Only the named non-financial sync probe tests are run; never execute legacy business tests.
"""
from pathlib import Path
import argparse
import json
import re
import shutil
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument('--flutter', default=shutil.which('flutter') or 'flutter')
parser.add_argument('--isolated-schema', help='Optional read-only schema SQL preparation, never migration or business data')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
output = root / 'docs/quality-round16-delivery-progress'
output.mkdir(parents=True, exist_ok=True)
base = subprocess.check_output(['git', 'rev-parse', '2d1c012'], cwd=root, text=True).strip()
checks = []


def run(name, command, cwd=root, category='static'):
    result = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    (output / (name + '.txt')).write_text('\n'.join(line.rstrip() for line in result.stdout.splitlines()) + '\n')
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
          'recovery-feature', 'cloud-delivery', 'aftercare', 'command-decisions',
          'commercial-settings', 'local-sales-tax', 'sales-tax-report', 'sync-delivery-safety', 'clean-product']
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
preserved = all((root / p).is_file() and (root / p).read_bytes() == subprocess.check_output(['git', 'show', base + ':' + p], cwd=root) for p in migrations)
checks.append({'name': 'all-prior-migration-sources-preserved', 'category': 'static', 'passed': preserved, 'count': len(migrations)})
result = run('nonfinancial-sync-tests', [args.flutter, 'test', '--no-pub', 'test/core/sync_delivery_safety_test.dart', '--reporter', 'expanded'], root / 'app', category='technical_regression')
counts = re.findall(r'\+(\d+): All tests passed!', result.stdout)
technical_count = int(counts[-1]) if result.returncode == 0 and counts else 0
schema = None
if args.isolated_schema:
    prepared = run('sales-tax-readonly-schema', ['node', 'scripts/check-sales-tax-report-schema.mjs', args.isolated_schema], category='readonly_schema_prepare')
    # Node may print its SQLite experimental warning on stderr alongside JSON.
    try:
        decoder = json.JSONDecoder()
        schema, _ = decoder.raw_decode(prepared.stdout[prepared.stdout.index('{'):])
    except (ValueError, json.JSONDecodeError):
        schema = None
summary = {
    'phase': 'R16-delivery-progress', 'date': '2026-11-02', 'baseline_commit': base,
    'checks': checks, 'static_gate_count': sum(c['category'] == 'static' for c in checks),
    'source_contract_count': contracts, 'nonfinancial_technical_tests_passed': technical_count,
    'all_executed_checks_passed': all(c['passed'] for c in checks),
    'readonly_schema_query_preparation': schema,
    'opened_inmemory_technical_probe_database': True,
    'opened_isolated_schema_readonly': args.isolated_schema is not None,
    'business_transactions_executed': False, 'business_cycle_accepted': False,
    'ui_click_tests_executed': False, 'runtime_tax_results_verified': False,
    'device_sync_accepted': False, 'migrations_executed': False,
    'application_release_build_performed': False, 'deployment_performed': False,
    'backup_or_restore_test_executed': False, 'source_contracts_are_not_functional_tests': True,
    'production_ready': False, 'whole_plan_completed': False, 'release_allowed': False,
}
(output / 'verification.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2) + '\n')
print(json.dumps({k: summary[k] for k in ['static_gate_count', 'source_contract_count', 'nonfinancial_technical_tests_passed', 'all_executed_checks_passed', 'business_cycle_accepted', 'release_allowed']}, ensure_ascii=False))
raise SystemExit(0 if summary['all_executed_checks_passed'] else 1)
