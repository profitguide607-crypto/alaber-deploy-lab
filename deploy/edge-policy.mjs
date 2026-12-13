import { createHash } from 'node:crypto';
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';

export function edgeConfig(env) {
  const mode = env.ALABER_EDGE_MODE ?? 'production';
  if (!['production', 'local-review'].includes(mode)) throw new Error('invalid_edge_mode');
  const origin = new URL(env.PUBLIC_ORIGIN ?? 'https://localhost:8443');
  if (origin.protocol !== 'https:' || origin.username || origin.password || origin.search || origin.hash || origin.pathname !== '/') throw new Error('explicit_https_origin_required');
  if (mode === 'local-review' && !['localhost', '127.0.0.1', '[::1]'].includes(origin.hostname)) throw new Error('review_is_loopback_only');
  if (mode === 'production' && !env.PUBLIC_ORIGIN) throw new Error('production_origin_required');
  const upstream = new URL(env.API_UPSTREAM ?? 'http://127.0.0.1:3000');
  if (!['https:', 'http:'].includes(upstream.protocol) || upstream.username || upstream.password || upstream.search || upstream.hash || upstream.pathname !== '/') throw new Error('fixed_api_upstream_required');
  const local = ['127.0.0.1', 'localhost', '[::1]', 'api'].includes(upstream.hostname);
  if (!local && upstream.protocol !== 'https:') throw new Error('upstream_requires_tls_outside_loopback');
  const root = resolve(env.WEB_ROOT ?? '');
  if (!env.WEB_ROOT || !env.TLS_CERT_FILE || !env.TLS_KEY_FILE) throw new Error('web_root_and_tls_files_required');
  const manifest = JSON.parse(readFileSync(resolve(root, 'release.json'), 'utf8'));
  const digest = createHash('sha256').update(readFileSync(resolve(root, 'main.dart.js'))).digest('hex');
  if (manifest.main_js_sha256 !== digest || !/^[a-f0-9]{40}$/.test(manifest.source_commit ?? '')) throw new Error('compiled_web_identity_mismatch');
  if (mode === 'production' && (manifest.production_allowed !== true || manifest.channel !== 'production' || manifest.local_offline_review !== false)) throw new Error('review_web_is_not_an_approved_online_production_build');
  const port = Number(env.PORT ?? (origin.port || (mode === 'production' ? '443' : '8443')));
  if (!Number.isInteger(port) || port < 1 || port > 65535) throw new Error('invalid_port');
  return { mode, origin, upstream, root, port,
    host: mode === 'local-review' ? '127.0.0.1' : (env.HOST ?? '0.0.0.0'),
    tls: { cert: readFileSync(env.TLS_CERT_FILE), key: readFileSync(env.TLS_KEY_FILE), minVersion: 'TLSv1.2' },
  };
}

export function webSecurityHeaders({ hsts = false } = {}) {
  return {
    'Content-Security-Policy': ["default-src 'self'", "script-src 'self' 'wasm-unsafe-eval'",
      "style-src 'self' 'unsafe-inline'", "img-src 'self' data: blob:",
      "font-src 'self' data:", "connect-src 'self'", "worker-src 'self' blob:",
      "object-src 'none'", "base-uri 'self'", "form-action 'none'", "frame-ancestors 'none'"].join('; '),
    'X-Content-Type-Options': 'nosniff', 'X-Frame-Options': 'DENY',
    'Referrer-Policy': 'no-referrer', 'Cross-Origin-Opener-Policy': 'same-origin',
    'Cross-Origin-Resource-Policy': 'same-origin',
    'Permissions-Policy': 'camera=(), microphone=(), geolocation=(), payment=(), usb=()',
    // No preload/includeSubDomains until the owner validates every subdomain.
    ...(hsts ? { 'Strict-Transport-Security': 'max-age=31536000' } : {}),
  };
}
export const API_SECURITY_HEADERS = {
  ...webSecurityHeaders(), 'Cache-Control': 'no-store',
  'Content-Security-Policy': "default-src 'none'; base-uri 'none'; frame-ancestors 'none'; form-action 'none'",
};
