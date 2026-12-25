import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join, relative, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { candidateWorkflowErrors, v25CandidateWorkflowErrors, v26CandidateWorkflowErrors } from './candidate-workflow-policy.mjs';

// Static source inspection only. Never import the application or open SQLite.
const root = fileURLToPath(new URL('../', import.meta.url));
const errors = [];
let inspected = 0;
function files(directory) {
  if (!existsSync(directory)) return [];
  return readdirSync(directory, { withFileTypes: true }).flatMap((entry) => {
    const path = join(directory, entry.name);
    if (entry.isSymbolicLink()) { errors.push(`Unexpected symlink: ${relative(root,path)}`); return []; }
    if (entry.isDirectory()) return files(path);
    return [path];
  });
}
const tenantNames = /company-(?:alaber|novaclear)|cmp-(?:alaber|novaclear)|Nova\s*Clear|نوفا\s*كلير|نوفاكلير|شركة\s+العابر/i;
const automaticSeed = /seedDemoCommerce|ensureDemoCatalog|DEMO_SEED|features\/demo\/|assets\/demo\//;
for (const directory of ['app/lib', 'src', '.github/workflows']) {
  for (const path of files(resolve(root,directory))) {
    if (!/\.(?:dart|ts|yml|yaml)$/.test(path)) continue;
    inspected++;
    const text = readFileSync(path,'utf8');
    if (tenantNames.test(text)) errors.push(`Tenant-specific demo content: ${relative(root,path)}`);
    if (automaticSeed.test(text)) errors.push(`Automatic business seed path: ${relative(root,path)}`);
  }
}
for (const directory of ['app/assets/demo','app/assets/products','fixtures/catalog-products','app/lib/features/demo']) {
  if (files(resolve(root,directory)).length) errors.push(`Removed demo directory is populated: ${directory}`);
}
for (const path of ['app/lib/features/catalog/local_catalog_source.dart','app/tool/build_demo_web.sh','scripts/prepare-demo-assets.mjs','.github/workflows/web-demo-build.yml']) {
  if (existsSync(resolve(root,path))) errors.push(`Obsolete demo entry point exists: ${path}`);
}
const pubspec = readFileSync(resolve(root,'app/pubspec.yaml'),'utf8');
if (/^\s*-\s*assets\/(?:demo|products)\//m.test(pubspec)) errors.push('Product asset manifest includes business demo files');
// CI tests and debug builds are verification, not release publication.
// Only a release APK/AAB is gated: it needs explicit approval and may not
// run on a push/pull_request trigger. Tests are never an error.
const releaseBuild = /flutter\s+build\s+(?:apk|appbundle)\b(?![^\n]*--debug)/;
for (const path of files(resolve(root,'.github/workflows'))) {
  const text = readFileSync(path,'utf8');
  if (relative(root,path) === '.github/workflows/r23-review-candidates.yml') {
    errors.push(...v26CandidateWorkflowErrors(text));
    continue; // Explicit manual offline review only; production approval stays separate.
  }
  if (relative(root,path) === '.github/workflows/v25-review-candidates.yml') {
    errors.push(...v25CandidateWorkflowErrors(text));
    continue; // Narrow explicit nonproduction owner approval; production gate unchanged.
  }
  if (relative(root,path) === '.github/workflows/r20-owner-candidates.yml') {
    errors.push(...candidateWorkflowErrors(text));
    continue; // Manual owner-approved offline candidates, never production acceptance.
  }
  if (releaseBuild.test(text)) {
    const push = text.match(/^  push:\\s*\\n((?:^    .*\\n)*)/m);
    const branchPush = push && /^    (?:branches|branches-ignore):/m.test(push[1]);
    if (branchPush || /^  pull_request:/m.test(text)) errors.push(`Release builds on a code push: ${relative(root,path)}`);
    // Owner order R96/D-21 replaced ALABER_RELEASES_APPROVED with
    // ALABER_CANDIDATES_APPROVED; either approval variable satisfies the gate.
    const approved =
      text.includes("vars.ALABER_RELEASES_APPROVED == 'true'") ||
      text.includes("vars.ALABER_CANDIDATES_APPROVED == 'true'");
    if (!approved) errors.push(`Release approval gate missing: ${relative(root,path)}`);
  }
}
const policy = readFileSync(resolve(root,'app/lib/features/cart/delivery_policy.dart'),'utf8');
const fallback = policy.match(/factory DeliveryPolicy\.fallback\(\) => const DeliveryPolicy\(([\s\S]*?)\n  \);/);
if (!fallback || !/tiers:\s*\[\]/.test(fallback[1]) || !/freeAboveMinor:\s*0/.test(fallback[1])) {
  errors.push('Clean workspace delivery policy invents prices or free-shipping thresholds');
}
const setup = readFileSync(resolve(root,'app/lib/core/local_offline/local_offline_seed.dart'),'utf8');
if (/DeliveryCategories\.seedDefaults/.test(setup)) errors.push('Startup seeds delivery prices');
const compatibility = readFileSync(resolve(root,'src/migration-compatibility.ts'),'utf8');
if (!compatibility.includes('expected===cleanBootstrapChecksum') || !compatibility.includes("id==='009_companies_accounts'")) {
  errors.push('Historical checksum exception is not pinned to the neutral canonical version');
}
const result = {
  static_only: true, inspected_runtime_files: inspected,
  opened_database: false, executed_business_transactions: false,
  built_or_deployed: false, passed: errors.length === 0, errors,
};
console.log(JSON.stringify(result,null,2));
process.exitCode = errors.length ? 1 : 0;
