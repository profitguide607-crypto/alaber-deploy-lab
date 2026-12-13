// Narrow exception for the owner-authorized manual non-production workflow.
// It never changes the separate protected production release approval.
export function candidateWorkflowErrors(text) {
  const errors = [];
  const required = [
    'workflow_dispatch:',
    "vars.ALABER_CANDIDATES_APPROVED == 'true'",
    "ALABER_OFFLINE_REVIEW: 'true'",
    "ALABER_OWNER_CANDIDATE_SIGNING: 'true'",
    '--dart-define=LOCAL_OFFLINE_REVIEW=true',
    'node scripts/run-r20-readonly-tests.mjs',
    'apksigner',
    'Get-AuthenticodeSignature',
  ];
  for (const token of required) if (!text.includes(token)) errors.push('Missing candidate safeguard: '+token);
  if (/^\s+(?:push|pull_request|schedule):/m.test(text)) errors.push('Candidate workflow is not manual-only');
  if (/ALABER_PRODUCTION_RELEASE\s*:\s*['"]?true|ALABER_PRODUCTION_RELEASE_ENABLED|ALABER_RELEASES_APPROVED/.test(text)) errors.push('Candidate workflow changes production authority');
  const allowed = 'node --test scripts/test-review-web.mjs scripts/test-web-startup.mjs scripts/test-production-release.mjs scripts/test-storefront-contract.mjs scripts/test-candidate-workflow-policy.mjs';
  const remaining = text.replace(allowed, 'read_only_contract_checks');
  if (/\b(?:flutter\s+test|npm\s+test|node\s+--test)\b/.test(remaining)) errors.push('Candidate workflow invokes an unapproved test runner');
  if (/npm\s+run\s+(?:seed|start)|node\s+server\/test|flutter\s+test\s+integration_test/.test(text)) errors.push('Candidate workflow invokes business runtime');
  return errors;
}

// Specific owner-authorized v25 Android candidate; no commercial tests in CI.
export function v25CandidateWorkflowErrors(text) {
  const errors = [];
  for (const token of [
    'workflow_dispatch:', 'expected_sha:',
    "vars.ALABER_CANDIDATES_APPROVED == 'true' && inputs.expected_sha != ''",
    'ref: ${{ inputs.expected_sha }}',
    'test "$(git rev-parse HEAD)" = "$EXPECTED_SHA"',
    "ALABER_OFFLINE_REVIEW: 'true'", "ALABER_OWNER_CANDIDATE_SIGNING: 'true'",
    '--dart-define=LOCAL_OFFLINE_REVIEW=true', 'apksigner',
    'R20_ANDROID_KEYSTORE_B64', 'fc713edbc2caf9df472bc987f8adca969e29b9e01d69b9a51e25e2182c36db32',
  ]) if (!text.includes(token)) errors.push('Missing v25 candidate safeguard: '+token);
  if (/^\s+(?:push|pull_request|schedule):/m.test(text)) errors.push('V25 candidate must be manual');
  if (/ALABER_PRODUCTION_RELEASE\s*:\s*['"]?true|ALABER_PRODUCTION_RELEASE_ENABLED|ALABER_RELEASES_APPROVED/.test(text)) errors.push('V25 candidate changes production authority');
  if (/\b(?:flutter\s+test|npm\s+test|node\s+--test)\b/.test(text)) errors.push('V25 CI must not run business tests');
  return errors;
}

// R23/V26 uses the same narrowly approved signed offline review safeguards.
// This does not grant ALABER_RELEASES_APPROVED or permit deployment on push.
export function v26CandidateWorkflowErrors(text) {
 const errors=v25CandidateWorkflowErrors(text);
 for(const token of ['--channel v26','https://alaber-v26.surge.sh','"production_ready":false',
  'steps.stage.outputs.build_number','needs.verify.outputs.build_number',
  'scripts/review-release-delivery.py stage','scripts/review-release-delivery.py publish',
  'scripts/verify-review-version.py --kind android','scripts/verify-review-version.py --kind web',
  'needs: [verify, android, web, native_linux, native_windows]', 'Get-AuthenticodeSignature', '8323A995CCBCF8EEB90876431D4FB2FF75812F61', 'flutter build appbundle', 'scripts/prepare-mobile-host.py --abis arm64-v8a armeabi-v7a'])
  if(!text.includes(token))errors.push('Missing V26 review safeguard: '+token);
 if (!/publish_review:\n        description:[^\n]+\n        type: boolean\n        default: false/.test(text) ||
     !/\n  publish_review:\n    if:[^\n]+&& inputs\.publish_review == true/.test(text)) {
   errors.push('V26 review publication must require explicit opt-in');
 }
 if(text.includes('https://alaber-v25.surge.sh'))errors.push('V26 candidate must preserve the V25 distribution URL');
 return errors;
}
