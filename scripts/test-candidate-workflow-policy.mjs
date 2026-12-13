import { readFileSync } from 'node:fs';
import assert from 'node:assert/strict';
import { test } from 'node:test';
import { candidateWorkflowErrors, v25CandidateWorkflowErrors, v26CandidateWorkflowErrors } from './candidate-workflow-policy.mjs';
const valid=readFileSync(new URL('../.github/workflows/r20-owner-candidates.yml',import.meta.url),'utf8');
test('manual offline owner candidate passes its narrow policy',()=>assert.deepEqual(candidateWorkflowErrors(valid),[]));
for(const [label,patch]of [
 ['push trigger',x=>x+'\n  push:\n'],
 ['missing approval',x=>x.replaceAll("vars.ALABER_CANDIDATES_APPROVED == 'true'",'true')],
 ['production escalation',x=>x+'\n  ALABER_PRODUCTION_RELEASE: true\n'],
 ['business tests',x=>x+'\n  - run: npm test\n'],
 ['business server',x=>x+'\n  - run: npm run start\n'],
 ['missing offline',x=>x.replaceAll("ALABER_OFFLINE_REVIEW: 'true'",'')],
 ['unapproved flutter suite',x=>x+'\n - run: flutter test\n'],
 ['unknown node suite',x=>x+'\n - run: node --test server/test/api.test.mjs\n'],
])test('rejects '+label,()=>assert.ok(candidateWorkflowErrors(patch(valid)).length>0));

const v25=readFileSync(new URL('../.github/workflows/v25-review-candidates.yml',import.meta.url),'utf8');
test('v25 manual signed candidate preserves separate production authority',()=>assert.deepEqual(v25CandidateWorkflowErrors(v25),[]));
for(const [label,patch]of [
 ['missing approval',x=>x.replaceAll("vars.ALABER_CANDIDATES_APPROVED == 'true'",'true')],
 ['push trigger',x=>x+'\n  push:\n'],
 ['commercial test',x=>x+'\n  - run: npm test\n'],
 ['production escalation',x=>x+'\n  ALABER_PRODUCTION_RELEASE: true\n'],
 ['wrong signature',x=>x.replaceAll('fc713edbc2caf9df472bc987f8adca969e29b9e01d69b9a51e25e2182c36db32','other')],
])test('v25 rejects '+label,()=>assert.ok(v25CandidateWorkflowErrors(patch(v25)).length>0));

const v26=readFileSync(new URL('../.github/workflows/r23-review-candidates.yml',import.meta.url),'utf8');
test('V26 is manually approved signed offline review and keeps V25 separate',()=>assert.deepEqual(v26CandidateWorkflowErrors(v26),[]));
for(const [label,patch] of [
 ['missing approval',x=>x.replaceAll("vars.ALABER_CANDIDATES_APPROVED == 'true'",'true')],
 ['automatic push',x=>x+'\n  push:\n'],
 ['production escalation',x=>x+'\n ALABER_PRODUCTION_RELEASE: true\n'],
 ['V25 replacement',x=>x.replaceAll('https://alaber-v26.surge.sh','https://alaber-v25.surge.sh')],
 ['unapproved business tests',x=>x+'\n - run: npm test\n'],
 ['missing channel',x=>x.replaceAll('--channel v26','--channel v25')],
 ['hardcoded build number',x=>x.replaceAll('needs.verify.outputs.build_number','59')],
 ['missing Android version proof',x=>x.replaceAll('scripts/verify-review-version.py --kind android','echo skipped')],
 ['default publication', x=>x.replace('default: false','default: true')],
 ['publication without explicit opt-in', x=>x.replaceAll(' && inputs.publish_review == true','')],
 ['early publication',x=>x.replaceAll('needs: [verify, android, web, native_linux, native_windows]','needs: verify')],
 ['missing draft staging',x=>x.replaceAll('scripts/review-release-delivery.py stage','echo skipped')],
])test('V26 rejects '+label,()=>assert.ok(v26CandidateWorkflowErrors(patch(v26)).length>0));
