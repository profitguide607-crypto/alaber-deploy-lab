import assert from 'node:assert/strict';
import { DatabaseSync } from 'node:sqlite';

const base = process.env.STAGING_API_URL;
const databasePath = process.env.STAGING_DB;
if (!base || !databasePath) throw new Error('STAGING_API_URL and STAGING_DB are required');

async function request(path, options = {}) {
  const response = await fetch(`${base}${path}`, {
    ...options,
    headers: { 'content-type': 'application/json', ...(options.headers ?? {}) },
  });
  const text = await response.text();
  let body;
  try { body = JSON.parse(text); } catch { body = text; }
  return { response, body };
}

const suffix = Date.now();
const registration = await request('/auth/register', {
  method: 'POST',
  body: JSON.stringify({
    email: `staging-sync-${suffix}@example.test`,
    displayName: 'Staging Sync Operator',
    password: 'secure-staging-password-123',
  }),
});
assert.equal(registration.response.status, 201, JSON.stringify(registration.body));
const accessToken = registration.body.accessToken;
assert.equal(typeof accessToken, 'string');

const db = new DatabaseSync(databasePath);
try {
  const user = db.prepare('SELECT id FROM users WHERE email=?').get(`staging-sync-${suffix}@example.test`);
  assert.ok(user?.id);
  db.prepare('INSERT OR IGNORE INTO user_company_access(user_id,company_id) VALUES(?,?)').run(user.id, 'company-alaber');
  db.prepare('INSERT OR IGNORE INTO user_company_roles(user_id,company_id,role_id,granted_by) VALUES(?,?,?,?)')
    .run(user.id, 'company-alaber', 'role-admin', user.id);
} finally { db.close(); }

const headers = { authorization: `Bearer ${accessToken}` };
const operation = {
  operationId: `staging-bank-${suffix}`,
  entityType: 'bank_account',
  entityId: `staging-bank-${suffix}`,
  operation: 'create',
  version: 1,
  requestHash: `hash-${suffix}`,
  payload: {
    companyId: 'company-alaber',
    id: `staging-bank-${suffix}`,
    code: `9${String(suffix).slice(-3)}`,
    nameAr: 'حساب اختبار staging',
    nameEn: 'Staging Test Bank',
    bankName: 'Synthetic Bank',
    accountLast4: '1234',
  },
};
const first = await request('/sync/push', { method: 'POST', headers, body: JSON.stringify({ deviceId: `staging-device-${suffix}`, operations: [operation] }) });
assert.equal(first.response.status, 201, JSON.stringify(first.body));
assert.equal(first.body.accepted?.[0]?.status, 'accepted');

const duplicate = await request('/sync/push', { method: 'POST', headers, body: JSON.stringify({ deviceId: `staging-device-${suffix}`, operations: [operation] }) });
assert.equal(duplicate.response.status, 201, JSON.stringify(duplicate.body));
assert.equal(duplicate.body.accepted?.[0]?.operationId, operation.operationId);

const reused = { ...operation, requestHash: `${operation.requestHash}-different` };
const hashConflict = await request('/sync/push', { method: 'POST', headers, body: JSON.stringify({ deviceId: `staging-device-${suffix}`, operations: [reused] }) });
assert.equal(hashConflict.response.status, 409, JSON.stringify(hashConflict.body));

const crossCompany = { ...operation, operationId: `${operation.operationId}-cross`, entityId: `${operation.entityId}-cross`, requestHash: `${operation.requestHash}-cross`, payload: { ...operation.payload, companyId: 'company-novaclear', code: `8${String(suffix).slice(-3)}` } };
const denied = await request('/sync/push', { method: 'POST', headers, body: JSON.stringify({ deviceId: `staging-device-${suffix}`, operations: [crossCompany] }) });
assert.ok([403, 404].includes(denied.response.status), JSON.stringify(denied.body));

const unsupported = { ...operation, operationId: `${operation.operationId}-unsupported`, entityId: `${operation.entityId}-unsupported`, requestHash: `${operation.requestHash}-unsupported`, entityType: 'unsupported_staging_type' };
const rejected = await request('/sync/push', { method: 'POST', headers, body: JSON.stringify({ deviceId: `staging-device-${suffix}`, operations: [unsupported] }) });
assert.equal(rejected.response.status, 400, JSON.stringify(rejected.body));

console.log(JSON.stringify({ status: 'passed', checks: ['sync_apply', 'duplicate_idempotency', 'request_hash_conflict', 'cross_company_denial', 'unsupported_type_rejection'] }));
