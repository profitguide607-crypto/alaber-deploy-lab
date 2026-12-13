import assert from 'node:assert/strict';
import test from 'node:test';
import { validateClosureMaster } from './check-production-closure-master.mjs';

function sample() {
  return {
    master: { master_tasks_count: 1, all_legacy_tasks_count: 1,
      production_ready: false, full_closure_declared: false,
      publication_authorized: false, final_builds_authorized: false,
      external_test_matrix: [], tasks: [{ id: 'LEGACY-ONE', legacy_id: 'ONE',
        dependencies: [], software_complete: true, production_accepted: true,
        evidence: ['verified-source-proof'] }] },
    snapshot: { tasks: [{ id: 'ONE' }] },
  };
}

test('audit is not a production or publication grant', () => {
  const { master, snapshot } = sample();
  assert.deepEqual(validateClosureMaster(master, snapshot), []);
  const errors = validateClosureMaster(master, snapshot, 'production');
  assert(errors.includes('publication_not_authorized'));
  assert(errors.includes('final_builds_not_authorized'));
});
test('open software blocks preview even when its device test is external', () => {
  const { master, snapshot } = sample();
  master.tasks[0].software_complete = false;
  master.tasks[0].production_accepted = false;
  master.tasks[0].external_test = { state: 'NOT_EXECUTED' };
  assert.deepEqual(validateClosureMaster(master, snapshot, 'audit'), []);
  assert(validateClosureMaster(master, snapshot, 'preview').includes('software_open:LEGACY-ONE'));
});
test('an unresolved external acceptance blocks production but not software-complete preview', () => {
  const { master, snapshot } = sample();
  master.external_test_matrix.push({ id: 'PHONE', blocking_for_full_production: true, state: 'NOT_EXECUTED' });
  assert.deepEqual(validateClosureMaster(master, snapshot, 'preview'), []);
  assert(validateClosureMaster(master, snapshot, 'production').includes('external_acceptance_open:PHONE'));
});
test('a final readiness statement does not itself authorize final builds', () => {
  const { master, snapshot } = sample();
  master.production_ready = true;
  master.full_closure_declared = true;
  assert.deepEqual(validateClosureMaster(master, snapshot, 'audit'), []);
  assert(validateClosureMaster(master, snapshot, 'production').includes('final_builds_not_authorized'));
});
test('a false full closure claim is rejected even during audit', () => {
  const { master, snapshot } = sample();
  master.production_ready = true;
  master.tasks[0].production_accepted = false;
  assert(validateClosureMaster(master, snapshot).includes('false_full_closure_claim'));
});
test('legacy tasks cannot disappear or be replaced by duplicates', () => {
  const { master, snapshot } = sample();
  master.tasks[0].legacy_id = 'DIFFERENT';
  assert(validateClosureMaster(master, snapshot).includes('legacy_coverage_incomplete'));
});
test('software completion requires evidence and cannot self-exempt from preview', () => {
  const { master, snapshot } = sample();
  master.tasks[0].evidence = [];
  master.tasks[0].blocking_for_preview = false;
  const errors = validateClosureMaster(master, snapshot);
  assert(errors.includes('software_without_evidence:LEGACY-ONE'));
  assert(errors.includes('unapproved_preview_exemption:LEGACY-ONE'));
});
test('candidate creation is not a circular prerequisite for creating that candidate', () => {
  const { master, snapshot } = sample();
  master.tasks.push({ id: 'PCM-REL-01', dependencies: [], software_complete: false,
    production_accepted: false, blocking_for_preview: false, evidence: [] });
  master.master_tasks_count++;
  assert.deepEqual(validateClosureMaster(master, snapshot, 'preview'), []);
  assert(validateClosureMaster(master, snapshot, 'production').includes('acceptance_open:PCM-REL-01'));
});
test('invalid dependencies and accepted-but-incomplete work fail closed', () => {
  const { master, snapshot } = sample();
  master.tasks[0].dependencies = ['MISSING'];
  master.tasks[0].software_complete = false;
  const errors = validateClosureMaster(master, snapshot);
  assert(errors.includes('invalid_dependencies:LEGACY-ONE'));
  assert(errors.includes('unsupported_acceptance:LEGACY-ONE'));
});
test('circular task dependencies are rejected instead of stalling future rounds', () => {
  const { master, snapshot } = sample();
  master.tasks[0].dependencies = ['SECOND'];
  master.tasks.push({ id: 'SECOND', dependencies: ['LEGACY-ONE'],
    software_complete: false, production_accepted: false, evidence: [] });
  master.master_tasks_count++;
  assert(validateClosureMaster(master, snapshot).includes('dependency_cycle'));
});

test('only completed acceptance and explicit approval can pass production mode', () => {
  const { master, snapshot } = sample();
  master.publication_authorized = true;
  master.final_builds_authorized = true;
  assert.deepEqual(validateClosureMaster(master, snapshot, 'production'), []);
  assert.deepEqual(validateClosureMaster(master, snapshot, 'anything'), ['invalid_mode']);
});
