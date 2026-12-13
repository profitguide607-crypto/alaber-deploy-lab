import { readFileSync } from 'node:fs';
const data=JSON.parse(readFileSync(new URL('../docs/quality-round5/tasks.json',import.meta.url),'utf8'));
const invalid=data.tasks.filter(t=>t.status==='blocked'&&!t.evidence_or_reason);
if(invalid.length) { console.error('BLOCK_REASON_REQUIRED'); process.exit(1); }
console.log('REVIEW_CANDIDATE_ONLY; NOT_PRODUCTION_READY');
for(const t of data.tasks.filter(t=>t.status==='blocked')) console.log(t.id+': '+t.evidence_or_reason);
