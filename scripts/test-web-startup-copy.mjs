import test from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';
import vm from 'node:vm';

const html = readFileSync(new URL('../app/web/index.html', import.meta.url), 'utf8');
const startup = readFileSync(new URL('../app/web/alaber_startup.js', import.meta.url), 'utf8');
function splashFixture() {
  const events = new Map(), timers = [];
  const error = { style: {}, textContent: '' };
  const splash = { classList: { add() {} } };
  const document = { getElementById: id => id === 'alaber-splash' ? splash : error, querySelector: () => null };
  vm.runInNewContext(html.match(/<script>([\s\S]*?)<\/script>/)[1], {
    document, window: { addEventListener: (name, fn) => events.set(name, fn) },
    setTimeout: (fn, delay) => timers.push({ fn, delay }), setInterval: () => 1, clearInterval() {},
  });
  return { events, timers, error };
}

test('startup errors show public recovery text, never internal error details', () => {
  const { events, error } = splashFixture();
  events.get('error')({ message: 'TypeError: SQLite API private-secret-sentinel at /internal/path' });
  assert.equal(error.style.display, 'block');
  assert.equal(error.textContent, 'تعذر تشغيل التطبيق. تحقق من الاتصال ثم أعد المحاولة.');
  for (const forbidden of ['TypeError', 'SQLite', 'API', 'private-secret-sentinel', '/internal/path', 'بياناتك محفوظة']) {
    assert.ok(!error.textContent.includes(forbidden));
  }
});

test('slow startup message remains understandable and is not a readiness claim', () => {
  const { timers, error } = splashFixture();
  timers.find(t => t.delay === 40000).fn();
  assert.equal(error.style.display, 'block');
  assert.match(error.textContent, /^التحميل يستغرق/);
  assert.ok(!error.textContent.includes('جاهز'));
});

test('first rendered frame still hands control to the existing Flutter interface', () => {
  const { events, error } = splashFixture();
  events.get('flutter-first-frame')();
  events.get('error')({ message: 'PRIVATE-LATE-ERROR' });
  assert.equal(error.textContent, '');
});

test('bootstrap failure is public text without an unsupported data-safety promise', async () => {
  const error = { style: {}, textContent: '' }, scripts = [];
  await vm.runInNewContext(startup, {
    navigator: {}, window: { addEventListener() {} }, setTimeout() {},
    document: { querySelector: () => ({ content: 'test-release' }), createElement: () => ({}),
      body: { appendChild: node => scripts.push(node) }, getElementById: () => error },
  });
  assert.equal(scripts.length, 1);
  assert.equal(scripts[0].src, 'flutter_bootstrap.js?v=test-release');
  scripts[0].onerror();
  assert.equal(error.textContent, 'تعذر تحميل التطبيق. تحقق من الاتصال ثم أعد المحاولة.');
});

test('copy cleanup adds no application-data deletion or lock bypass', () => {
  for (const code of [html, startup]) {
    assert.doesNotMatch(code, /(?:localStorage|indexedDB)\s*\.\s*(?:clear|deleteDatabase)\s*\(/);
    assert.doesNotMatch(code, /\bsteal\s*:\s*true/);
  }
});
