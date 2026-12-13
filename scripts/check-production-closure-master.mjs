import fs from 'node:fs';
import path from 'node:path';
import { pathToFileURL } from 'node:url';

// This gate grants no deployment or signing permission. An audit pass only
// verifies the register; preview and production decisions are separate.
export function validateClosureMaster(master, snapshot, mode = 'audit') {
  const errors = [];
  if (!['audit', 'software', 'preview', 'production'].includes(mode)) return ['invalid_mode'];
  if (!Array.isArray(master?.tasks) || !Array.isArray(snapshot?.tasks)) return ['invalid_register'];
  const tasks = master.tasks;
  const ids = new Set(tasks.map(t => t.id));
  if (ids.size !== tasks.length || tasks.length !== master.master_tasks_count) errors.push('task_count_or_ids');
  const legacy = tasks.filter(t => t.legacy_id);
  const expected = new Set(snapshot.tasks.map(t => t.id));
  if (expected.size !== master.all_legacy_tasks_count || legacy.length !== expected.size ||
      legacy.some(t => !expected.has(t.legacy_id)) || new Set(legacy.map(t => t.legacy_id)).size !== expected.size) {
    errors.push('legacy_coverage_incomplete');
  }
  for (const task of tasks) {
    if (task.blocking_for_preview === false && !['PCM-REL-01', 'PCM-REL-02', 'PCM-REL-03'].includes(task.id)) errors.push(`unapproved_preview_exemption:${task.id}`);
    if (task.blocking_for_readiness === false && task.id !== 'PCM-REL-03') errors.push(`unapproved_readiness_exemption:${task.id}`);
    if (!Array.isArray(task.dependencies) || task.dependencies.some(id => !ids.has(id) || id === task.id)) errors.push(`invalid_dependencies:${task.id}`);
    if (task.software_complete === true && (!Array.isArray(task.evidence) || task.evidence.length === 0)) errors.push(`software_without_evidence:${task.id}`);
    if (task.production_accepted === true && (task.software_complete !== true || task.external_test?.state === 'NOT_EXECUTED')) errors.push(`unsupported_acceptance:${task.id}`);
  }
  const graph = new Map(tasks.map(t => [t.id, t.dependencies ?? []]));
  const visiting = new Set(), visited = new Set();
  function cycle(id) {
    if (visiting.has(id)) return true;
    if (visited.has(id) || !graph.has(id)) return false;
    visiting.add(id);
    if (graph.get(id).some(cycle)) return true;
    visiting.delete(id); visited.add(id);
    return false;
  }
  if (tasks.some(t => cycle(t.id))) errors.push('dependency_cycle');
  const softwareOpen = tasks.filter(t => t.blocking_for_preview !== false && t.software_complete !== true);
  const acceptanceOpen = tasks.filter(t => t.blocking_for_readiness !== false && t.production_accepted !== true);
  const externalOpen = (master.external_test_matrix ?? []).filter(t =>
    t.blocking_for_full_production !== false && t.state !== 'PASSED' &&
      !(t.state === 'NOT_APPLICABLE' && t.scope_approval));
  if ((master.production_ready === true || master.full_closure_declared === true) &&
      (softwareOpen.length || acceptanceOpen.length || externalOpen.length)) {
    errors.push('false_full_closure_claim');
  }
  if (mode !== 'audit') {
    for (const t of softwareOpen) errors.push(`software_open:${t.id}`);
  }
  if (mode === 'production') {
    for (const t of acceptanceOpen) errors.push(`acceptance_open:${t.id}`);
    for (const t of externalOpen) errors.push(`external_acceptance_open:${t.id}`);
    if (master.publication_authorized !== true) errors.push('publication_not_authorized');
    if (master.final_builds_authorized !== true) errors.push('final_builds_not_authorized');
  }
  return errors;
}

if (process.argv[1] && pathToFileURL(path.resolve(process.argv[1])).href === import.meta.url) {
  try {
    const dir = path.resolve('docs/production-closure-master');
    const master = JSON.parse(fs.readFileSync(path.join(dir, 'TASKS.json'), 'utf8'));
    const snapshot = JSON.parse(fs.readFileSync(path.join(dir, 'LEGACY-SNAPSHOT.json'), 'utf8'));
    const index = process.argv.indexOf('--mode');
    const mode = index < 0 ? 'audit' : process.argv[index + 1];
    const errors = validateClosureMaster(master, snapshot, mode);
    for (const task of master.tasks.filter(t => t.software_complete === true)) {
      for (const proof of task.evidence ?? []) {
        const resolved = typeof proof === 'string' ? path.resolve(dir, proof) : '';
        if (!resolved || !fs.existsSync(resolved) || !fs.statSync(resolved).isFile()) {
          errors.push(`missing_local_evidence:${task.id}`);
        }
      }
    }
    // Blocker classification is reported alongside the verdict. It never softens a
    // gate: preview/production still fail on every open item exactly as before.
    let blockerCounts = {};
    try {
      const cls = JSON.parse(fs.readFileSync(path.join(dir, 'rounds/101/BLOCKER-CLASSIFICATION.json'), 'utf8'));
      for (const row of cls.items) blockerCounts[row.blocker] = (blockerCounts[row.blocker] ?? 0) + 1;
    } catch { blockerCounts = { unclassified: -1 }; }
    console.log(JSON.stringify({ mode, passed: errors.length === 0, tasks: master.tasks.length,
      software_open: master.tasks.filter(t => t.blocking_for_preview !== false && !t.software_complete).length,
      production_ready: master.production_ready, blocker_counts: blockerCounts, errors }, null, 2));
    if (errors.length) process.exitCode = 1;
  } catch {
    console.error('Closure register is unavailable or invalid; no approval granted.');
    process.exitCode = 1;
  }
}
