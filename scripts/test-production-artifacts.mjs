import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { test } from 'node:test';
import { scanArtifact, validateProtectedLocalAdminException } from './check-production-artifacts.mjs';

function withTempDirectory(run) {
  const directory = mkdtempSync(join(tmpdir(), 'alaber-artifact-scan-'));
  try {
    run(directory);
  } finally {
    rmSync(directory, { recursive: true, force: true });
  }
}

function makeZip(path, entry) {
  execFileSync(
    'python3',
    [
      '-c',
      'import sys, zipfile; archive = zipfile.ZipFile(sys.argv[1], "w"); archive.writestr(sys.argv[2], b"fixture"); archive.close()',
      path,
      entry,
    ],
    { stdio: 'pipe' },
  );
}

test('protected local admin remains local, Argon2id-backed, and forced to change password', () => {
  assert.doesNotThrow(() => validateProtectedLocalAdminException());
});

test('scanner accepts safe server, Web, and APK artifacts', () => {
  withTempDirectory((directory) => {
    const server = join(directory, 'server');
    const web = join(directory, 'web');
    const apk = join(directory, 'safe.apk');
    mkdirSync(server);
    mkdirSync(web);
    writeFileSync(join(server, 'main.js'), 'export const ready = true;');
    writeFileSync(join(web, 'index.html'), '<!doctype html>');
    makeZip(apk, 'assets/flutter_assets/assets/fonts/font.ttf');

    assert.equal(scanArtifact('server', server).filesScanned, 1);
    assert.equal(scanArtifact('web', web).filesScanned, 1);
    assert.equal(scanArtifact('apk', apk).filesScanned, 1);
  });
});

test('scanner rejects bundled offline catalog payloads in Web artifacts', () => {
  withTempDirectory((directory) => {
    const web = join(directory, 'web');
    const seed = join(web, 'assets', 'assets', 'offline');
    mkdirSync(seed, { recursive: true });
    writeFileSync(join(web, 'index.html'), '<!doctype html>');
    writeFileSync(join(seed, 'catalog.json'), '{"items":[]}');

    assert.throws(() => scanArtifact('web', web), /bundled catalog assets/);
  });
});

test('scanner rejects test fixtures and local admin credentials in server artifacts', () => {
  withTempDirectory((directory) => {
    const server = join(directory, 'server');
    const fixtures = join(server, 'fixtures');
    mkdirSync(fixtures, { recursive: true });
    writeFileSync(join(fixtures, 'purchase.json'), '{}');
    assert.throws(() => scanArtifact('server', server), /test or fixture content/);
  });

  withTempDirectory((directory) => {
    const server = join(directory, 'server');
    mkdirSync(server);
    writeFileSync(join(server, 'main.js'), 'const defaultAdminPassword = "not-for-server";');
    assert.throws(
      () => scanArtifact('server', server),
      /local administrator credential material/,
    );
  });
});

test('scanner checks entries inside APK archives, not only the archive filename', () => {
  withTempDirectory((directory) => {
    const apk = join(directory, 'catalog.apk');
    makeZip(apk, 'assets/flutter_assets/assets/products/item.png');
    assert.throws(() => scanArtifact('apk', apk), /bundled catalog assets/);
  });
});
