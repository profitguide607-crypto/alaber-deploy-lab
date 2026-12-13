"""Reproducible STATIC checkpoint. Never opens business DBs, builds or deploys.
Usage: python3 scripts/verify-r16-live-source.py --flutter /path/to/flutter
"""
from pathlib import Path
import argparse
import json
import shutil
import subprocess

parser = argparse.ArgumentParser()
parser.add_argument('--flutter', default=shutil.which('flutter') or 'flutter')
args = parser.parse_args()
root = Path(__file__).resolve().parents[1]
output = root / 'docs/quality-round16-live'
output.mkdir(parents=True, exist_ok=True)
base = subprocess.check_output(['git', 'rev-parse', '42f7cbf'], cwd=root, text=True).strip()
checks = []


def run(name, command, cwd=root):
    result = subprocess.run(command, cwd=cwd, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    # Preserve output content while dropping CLI progress padding from tracked evidence.
    (output / (name + '.txt')).write_text('\n'.join(line.rstrip() for line in result.stdout.splitlines()) + '\n')
    checks.append({'name': name, 'exit_code': result.returncode, 'passed': result.returncode == 0})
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
          'commercial-settings', 'local-sales-tax', 'clean-product']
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
checks.append({'name': 'all-prior-migration-sources-preserved', 'passed': preserved, 'count': len(migrations)})
report = root / 'docs/quality-round16-live/baseline-report-sha256.json'
summary = {
    'phase': 'R16-live-development-checkpoint', 'baseline_commit': base,
    'checks': checks, 'source_contract_count': contracts,
    'all_static_checks_passed': all(c['passed'] for c in checks),
    'business_transactions_executed': False, 'business_cycle_accepted': False,
    'ui_click_tests_executed': False, 'runtime_tax_results_verified': False,
    'database_opened_by_this_verifier': False, 'migrations_executed': False,
    'build_performed': False, 'deployment_performed': False,
    'backup_or_restore_test_executed': False,
    'source_contracts_are_not_functional_tests': True,
    'production_ready': False, 'whole_plan_completed': False,
    'reference_report_hash_record': str(report.relative_to(root)),
}
(output / 'verification.json').write_text(json.dumps(summary, ensure_ascii=False, indent=2) + '\n')
print(json.dumps({'static_gates': len(checks), 'source_contracts': contracts,
                  'passed': summary['all_static_checks_passed'], 'business_acceptance': False,
                  'release_allowed': False}, ensure_ascii=False))
raise SystemExit(0 if summary['all_static_checks_passed'] else 1)
