import { createHash } from 'node:crypto';
import { existsSync, readFileSync, statSync, writeFileSync } from 'node:fs';
import { isAbsolute, join, resolve } from 'node:path';
import { execFileSync } from 'node:child_process';

const root = resolve(new URL('..', import.meta.url).pathname);
const sha = execFileSync('git', ['rev-parse', 'HEAD'], { cwd: root, encoding: 'utf8' }).trim();
const files = ['server/package-lock.json', 'app/pubspec.lock', 'app/build/web/main.dart.js', 'app/build/web/index.html'];
const artifacts = files.filter((file) => existsSync(join(root, file))).map((file) => {
  const path = join(root, file);
  const digest = createHash('sha256').update(readFileSync(path)).digest('hex');
  return { path, bytes: statSync(path).size, sha256: digest };
});
const manifest = { generatedAt: new Date().toISOString(), gitSha: sha, packageManager: 'npm', artifacts };
const output = process.argv[2] ?? 'release-manifest.json';
writeFileSync(isAbsolute(output) ? output : join(root, output), `${JSON.stringify(manifest, null, 2)}\n`, { mode: 0o600 });
console.log(JSON.stringify(manifest, null, 2));
