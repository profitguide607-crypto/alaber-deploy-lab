import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

// Never equate a successful compiler/test run with business-cycle closure.
const path = process.argv[2] ?? fileURLToPath(new URL('../docs/quality-round4/tasks.json', import.meta.url));
const ledger = JSON.parse(readFileSync(path, 'utf8'));
const required = new Set(Array.from({ length: 16 }, (_, i) => `R4-${String(i + 1).padStart(2, '0')}`));
const byId = new Map(ledger.tasks.map(task => [task.id, task]));
const pending = [...required].filter(id => byId.get(id)?.status !== 'closed');
if (pending.length) {
  console.error('V23_RELEASE_BLOCKED: functional tasks remain open');
  for (const id of pending) console.error(`${id}: ${byId.get(id)?.status ?? 'missing'} — ${byId.get(id)?.task ?? ''}`);
  process.exitCode = 1;
} else {
  console.log('V23_PREBUILD_GATE_PASSED: proceed to build and post-build click/visual verification; not production certification.');
}
