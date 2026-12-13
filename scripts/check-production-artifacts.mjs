import { execFileSync } from 'node:child_process';
import {
  existsSync,
  lstatSync,
  readFileSync,
  readdirSync,
} from 'node:fs';
import { extname, join, relative, resolve, sep } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const forbiddenDirectoryNames = new Set([
  'test',
  'tests',
  'fixtures',
  '__tests__',
  '__fixtures__',
]);

function readLocalAdminPassword() {
  const source = readFileSync(
    resolve(root, 'app/lib/core/local_offline/local_offline_seed.dart'),
    'utf8',
  );
  const match = source.match(
    /const defaultAdminPassword\s*=\s*(['"])([^'"]+)\1\s*;/,
  );
  if (!match) {
    throw new Error('Protected local administrator credential is missing.');
  }
  return { source, password: match[2] };
}

export function validateProtectedLocalAdminException() {
  const { source } = readLocalAdminPassword();
  const auth = readFileSync(
    resolve(root, 'app/lib/core/session/local_auth_service.dart'),
    'utf8',
  );
  const packageJson = JSON.parse(
    readFileSync(resolve(root, 'server/package.json'), 'utf8'),
  );
  const hasPasswordChangeGate =
    /['"]must_change_password['"]\s*:\s*true/.test(source);
  const hashesLocally =
    /rememberVerifiedPassword\([\s\S]*?defaultAdminPassword\s*,?\s*\)/.test(source) &&
    /Argon2id/.test(auth) &&
    /writeLocalCredential/.test(auth) &&
    /jsonEncode\(\{\s*'salt':[^}]*'hash':/s.test(auth);
  const hasCatalogDemoSeedCommand = Object.entries(packageJson.scripts ?? {}).some(
    ([name, command]) =>
      /(?:catalog|demo).*seed|seed.*(?:catalog|demo)/i.test(`${name} ${command}`),
  );
  if (!hasPasswordChangeGate || !hashesLocally || hasCatalogDemoSeedCommand) {
    throw new Error(
      'Protected local administrator exception or server seed boundary is invalid.',
    );
  }

  for (const directory of ['app/assets/offline', 'app/assets/products', 'app/assets/demo', 'fixtures/catalog-products']) {
    const path = resolve(root, directory);
    if (!existsSync(path)) continue;
    if (walkFiles(path).length > 0) {
      throw new Error(`Bundled catalog seed assets are present under ${directory}.`);
    }
  }
}

function walkFiles(directory, base = directory) {
  const files = [];
  for (const name of readdirSync(directory)) {
    const absolutePath = join(directory, name);
    const stat = lstatSync(absolutePath);
    if (stat.isSymbolicLink()) {
      throw new Error('Artifact contains an unexpected symbolic link.');
    }
    if (stat.isDirectory()) {
      files.push(...walkFiles(absolutePath, base));
    } else if (stat.isFile()) {
      files.push({
        absolutePath,
        relativePath: relative(base, absolutePath).split(sep).join('/'),
      });
    }
  }
  return files;
}

function zipEntries(archivePath) {
  try {
    return execFileSync('unzip', ['-Z1', archivePath], {
      encoding: 'utf8',
      stdio: ['ignore', 'pipe', 'pipe'],
    })
      .split(/\r?\n/)
      .filter(Boolean)
      .map((relativePath) => ({ absolutePath: null, relativePath }));
  } catch {
    throw new Error('APK artifact is not a readable ZIP archive.');
  }
}

function catalogAssetPath(path) {
  const segments = path.toLowerCase().split('/');
  return segments.some((segment, index) =>
    segment === 'assets' &&
    (segments[index + 1] === 'products' || segments[index + 1] === 'offline' || segments[index + 1] === 'demo'),
  );
}

function forbiddenPath(kind, path) {
  const normalized = path.replaceAll('\\', '/');
  const segments = normalized.toLowerCase().split('/');
  if (segments.some((segment) => forbiddenDirectoryNames.has(segment))) {
    return 'test or fixture content';
  }
  if (catalogAssetPath(normalized)) return 'bundled catalog assets';
  if (
    kind === 'server' &&
    /(^|\/)(?:seed|demo[-_]seed)(?:[-_][^/]*)?\.(?:js|mjs|cjs|json)$/i.test(
      normalized,
    )
  ) {
    return 'catalog/demo seed file';
  }
  return null;
}

export function scanArtifact(kind, inputPath) {
  if (!['server', 'web', 'apk'].includes(kind)) {
    throw new Error('Artifact kind must be server, web, or apk.');
  }
  const target = resolve(process.cwd(), inputPath);
  if (!existsSync(target)) throw new Error(`Artifact path does not exist: ${inputPath}`);

  const stat = lstatSync(target);
  let files;
  if (kind === 'apk' && stat.isFile()) {
    if (extname(target).toLowerCase() !== '.apk') {
      throw new Error('APK scan requires an .apk file or a directory of APKs.');
    }
    files = zipEntries(target);
  } else {
    if (!stat.isDirectory()) {
      throw new Error(`Artifact path must be a directory: ${inputPath}`);
    }
    const collected = walkFiles(target);
    if (kind === 'apk') {
      const archives = collected.filter(
        ({ absolutePath }) => extname(absolutePath).toLowerCase() === '.apk',
      );
      files = archives.flatMap(({ absolutePath, relativePath }) =>
        zipEntries(absolutePath).map((entry) => ({
          ...entry,
          relativePath: `${relativePath}!/${entry.relativePath}`,
        })),
      );
    } else {
      files = collected;
    }
  }

  if (files.length === 0) throw new Error(`Artifact is empty: ${inputPath}`);
  for (const file of files) {
    const reason = forbiddenPath(kind, file.relativePath);
    if (reason) {
      throw new Error(`Artifact contains ${reason} at ${file.relativePath}.`);
    }
  }

  if (kind === 'server') {
    const { password } = readLocalAdminPassword();
    for (const file of files) {
      if (!file.absolutePath || !/\.(?:js|mjs|cjs|json|map)$/i.test(file.relativePath)) {
        continue;
      }
      const contents = readFileSync(file.absolutePath, 'utf8');
      if (contents.includes(password) || contents.includes('defaultAdminPassword')) {
        throw new Error(
          `Server artifact contains local administrator credential material at ${file.relativePath}.`,
        );
      }
    }
  }

  return { filesScanned: files.length };
}

function parseArguments(args) {
  const targets = [];
  const flags = {
    '--server-dist': 'server',
    '--web-dir': 'web',
    '--apk': 'apk',
  };
  for (let index = 0; index < args.length; index += 1) {
    const kind = flags[args[index]];
    const target = args[index + 1];
    if (!kind || !target || target.startsWith('--')) {
      throw new Error(
        'Usage: node check-production-artifacts.mjs --server-dist DIR [--web-dir DIR] [--apk FILE_OR_DIR]',
      );
    }
    targets.push({ kind, target });
    index += 1;
  }
  if (targets.length === 0) throw new Error('At least one artifact path is required.');
  return targets;
}

function main() {
  validateProtectedLocalAdminException();
  const targets = parseArguments(process.argv.slice(2));
  for (const { kind, target } of targets) {
    const result = scanArtifact(kind, target);
    console.log(`${kind}: scanned ${result.filesScanned} artifact entries; no prohibited payloads.`);
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  try {
    main();
  } catch (error) {
    console.error(error instanceof Error ? error.message : 'Artifact scan failed.');
    process.exitCode = 1;
  }
}
