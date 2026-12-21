import assert from 'node:assert/strict';
import { mkdtemp, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import test from 'node:test';
import { ValidationPipe } from '@nestjs/common';
import { NestFactory } from '@nestjs/core';
import { FastifyAdapter } from '@nestjs/platform-fastify';
import { AppModule } from '../dist/app.module.js';
import { DatabaseService } from '../dist/database.service.js';
import { grantCompanyRole } from './company-role-fixtures.mjs';

test('two officially paired devices transfer an update and retain it after server restart', async () => {
  const workspace = await mkdtemp(join(tmpdir(), 'alaber-sync-fixture-'));
  process.env.SQLITE_DATABASE_PATH = join(workspace, 'test.sqlite');
  process.env.AUTH_JWT_SECRET = 'isolated-sync-regression-fixture-secret-only';
  process.env.REQUIRE_PAIRED_DEVICES = 'true';
  let app, base;
  async function start() {
    app = await NestFactory.create(AppModule, new FastifyAdapter(), {logger: false});
    app.setGlobalPrefix('v1');
    app.useGlobalPipes(new ValidationPipe({whitelist: true, transform: true}));
    await app.listen(0, '127.0.0.1');
    base = `http://127.0.0.1:${app.getHttpServer().address().port}/v1`;
  }
  async function request(path, {payload, token, device} = {}) {
    const headers = {};
    if (payload) headers['content-type'] = 'application/json';
    if (token) headers.authorization = `Bearer ${token}`;
    if (device) Object.assign(headers, {
      'x-alaber-device': device.deviceId,
      'x-alaber-program': device.programId,
      'x-alaber-device-token': device.deviceToken,
    });
    const response = await fetch(base + path, {
      headers, method: payload ? 'POST' : 'GET', body: payload && JSON.stringify(payload),
    });
    const body = await response.json();
    assert.equal(response.status, payload ? 201 : 200, `${path}: ${JSON.stringify(body)}`);
    return body;
  }
  const email = 'sync-fixture@example.test', password = 'fixture-only-Password-987';
  try {
    await start();
    const {accessToken: token} = await request('/auth/register', {
      payload: {email, password, displayName: 'Sync test fixture'},
    });
    const db = app.get(DatabaseService).database;
    const {id} = db.prepare('SELECT id FROM users WHERE email=?').get(email);
    grantCompanyRole(db, id, 'role-admin', 'company-1');
    const programId = 'cross-device-regression', companyId = 'company-1';
    await request('/devices/register', {token, payload: {
      programId, companyId, deviceId: 'fixture-main', role: 'main_server',
    }});
    async function pair(deviceId) {
      const ticket = await request('/devices/pairing/invitations', {token, payload: {
        programId, companyId, targetUserId: id, role: 'employee_web',
      }});
      return request('/devices/pairing/claim', {token, payload: {deviceId, token: ticket.token}});
    }
    const first = await pair('fixture-device-a');
    const second = await pair('fixture-device-b');
    const pullPath = `/sync/pull?deviceId=${second.deviceId}&limit=25&cursor=`;
    const initial = await request(pullPath + '0', {token, device: second});
    const record = {companyId, nameAr: 'اختبار محلي', nameEn: 'Cross-device fixture'};
    const pushed = await request('/sync/push', {token, device: first, payload: {
      deviceId: first.deviceId, operations: [{
        operationId: 'cross-device-update-001', entityType: 'company_profile', entityId: companyId,
        operation: 'update', payload: record, requestHash: 'cross-device-fixture-hash', version: 1,
      }],
    }});
    assert.equal(pushed.accepted[0].status, 'accepted');
    const findRecord = (page) => page.entities.find((event) =>
      event.entityType === 'company_profile' && event.entityId === companyId);
    const delivered = findRecord(await request(pullPath + initial.cursor, {token, device: second}));
    assert.ok(delivered);
    await app.close();
    app = undefined;
    await start();
    const loggedIn = await request('/auth/login', {payload: {identifier: email, password}});
    const persisted = findRecord(await request(pullPath + initial.cursor, {
      token: loggedIn.accessToken, device: second,
    }));
    assert.deepEqual(persisted, delivered);
    const reopened = app.get(DatabaseService).database;
    assert.equal(reopened.prepare('SELECT name_en FROM companies WHERE id=?').get(companyId).name_en, record.nameEn);
    assert.equal(reopened.prepare('PRAGMA quick_check').get().quick_check, 'ok');
    assert.deepEqual(reopened.prepare('PRAGMA foreign_key_check').all(), []);
  } finally {
    if (app) await app.close();
    await rm(workspace, {recursive: true, force: true});
  }
});
