import { createServer } from 'node:https';
import { request as httpRequest } from 'node:http';
import { request as httpsRequest } from 'node:https';
import { createReadStream } from 'node:fs';
import { stat, realpath } from 'node:fs/promises';
import { resolve, relative, extname } from 'node:path';
import { pathToFileURL } from 'node:url';
import { edgeConfig, webSecurityHeaders, API_SECURITY_HEADERS } from './edge-policy.mjs';

const mime = { '.html': 'text/html; charset=UTF-8', '.js': 'application/javascript; charset=UTF-8',
  '.mjs': 'application/javascript; charset=UTF-8', '.css': 'text/css; charset=UTF-8',
  '.json': 'application/json; charset=UTF-8', '.wasm': 'application/wasm',
  '.png': 'image/png', '.jpg': 'image/jpeg', '.jpeg': 'image/jpeg', '.webp': 'image/webp',
  '.svg': 'image/svg+xml', '.ico': 'image/x-icon', '.woff': 'font/woff', '.woff2': 'font/woff2',
  '.ttf': 'font/ttf', '.otf': 'font/otf', '.bin': 'application/octet-stream' };
const bodyLimit = 1024 * 1024;
export function createSecureEdge(config) {
  const headers = webSecurityHeaders({ hsts: config.mode === 'production' });
  const server = createServer(config.tls, async (req, res) => {
    for (const [key, value] of Object.entries(headers)) res.setHeader(key, value);
    const fail = (status, text) => { if (!res.headersSent) { res.writeHead(status, { 'Content-Type': 'text/plain; charset=UTF-8', 'Cache-Control': 'no-store' }); res.end(text); } else res.destroy(); };
    try {
      if (req.headers.host !== config.origin.host) return fail(421, 'Origin host mismatch');
      if (!['GET', 'HEAD', 'POST', 'PATCH', 'PUT', 'DELETE', 'OPTIONS'].includes(req.method)) return fail(405, 'Method not allowed');
      const raw = (req.url ?? '/').split('?')[0];
      const path = decodeURIComponent(raw);
      if (!path.startsWith('/') || path.includes('\\') || path.includes('\0') || path.split('/').some(p => p === '..' || p.startsWith('.')) || /%[0-9a-f]{2}/i.test(path)) return fail(400, 'Invalid path');
      if (path === '/v1' || path.startsWith('/v1/')) {
        for (const [key, value] of Object.entries(API_SECURITY_HEADERS)) res.setHeader(key, value);
        if (req.headers.origin && req.headers.origin !== config.origin.origin) return fail(403, 'Origin not allowed');
        if (req.method === 'OPTIONS') {
          res.writeHead(204, { 'Access-Control-Allow-Origin': config.origin.origin,
            'Access-Control-Allow-Methods': 'GET,HEAD,POST,PUT,PATCH,DELETE,OPTIONS',
            'Access-Control-Allow-Headers': 'Authorization,Content-Type,Idempotency-Key,If-Match,X-Cart-Revision',
            'Vary': 'Origin' }); return res.end();
        }
        const buffers = []; let length = 0;
        for await (const chunk of req) {
          length += chunk.length;
          if (length > bodyLimit) return fail(413, 'Payload too large');
          buffers.push(chunk);
        }
        const forwarded = {};
        for (const key of ['authorization', 'accept', 'content-type', 'idempotency-key', 'if-match', 'x-cart-revision']) {
          if (typeof req.headers[key] === 'string') forwarded[key] = req.headers[key];
        }
        if (length) forwarded['content-length'] = String(length);
        const target = new URL(req.url, config.upstream);
        // The target host is configuration, never a query/header-selected proxy.
        if (target.origin !== config.upstream.origin) return fail(400, 'Invalid upstream');
        const send = target.protocol === 'https:' ? httpsRequest : httpRequest;
        const upstream = send(target, { method: req.method, headers: forwarded,
          timeout: 15000, rejectUnauthorized: true }, response => {
          if ((response.statusCode ?? 502) >= 300 && (response.statusCode ?? 502) < 400) {
            response.resume(); return fail(502, 'Upstream redirect blocked');
          }
          for (const key of ['content-type', 'content-disposition', 'x-cart-revision', 'retry-after']) {
            const value = response.headers[key]; if (value) res.setHeader(key, value);
          }
          res.statusCode = response.statusCode ?? 502;
          let received = 0;
          response.on('data', chunk => { received += chunk.length; if (received > 16 * 1024 * 1024) { response.destroy(); fail(502, 'Upstream response limit'); } });
          response.on('error', () => fail(502, 'Upstream unavailable'));
          response.pipe(res);
        });
        upstream.on('timeout', () => upstream.destroy(new Error('deadline')));
        upstream.on('error', () => fail(502, 'API unavailable'));
        res.on('close', () => upstream.destroy());
        upstream.end(length ? Buffer.concat(buffers) : undefined); return;
      }
      if (!['GET', 'HEAD'].includes(req.method)) return fail(405, 'Static resource is read only');
      const root = await realpath(config.root);
      let file = resolve(root, '.' + path);
      if (relative(root, file).startsWith('..')) return fail(403, 'Path outside web root');
      let info;
      try { info = await stat(file); } catch {
        if (extname(path)) return fail(404, 'Asset not found');
        file = resolve(root, 'index.html'); info = await stat(file);
      }
      if (info.isDirectory()) { file = resolve(file, 'index.html'); info = await stat(file); }
      const resolved = await realpath(file);
      if (relative(root, resolved).startsWith('..') || !info.isFile()) return fail(403, 'Forbidden file');
      if (info.size > 64 * 1024 * 1024) return fail(413, 'Asset too large');
      const type = mime[extname(file).toLowerCase()];
      if (!type) return fail(404, 'Asset type not published');
      res.writeHead(200, { 'Content-Type': type, 'Content-Length': info.size,
        'Cache-Control': 'no-cache, max-age=0, must-revalidate' });
      if (req.method === 'HEAD') return res.end();
      createReadStream(resolved).on('error', () => res.destroy()).pipe(res);
    } catch { fail(400, 'Invalid request'); }
  });
  server.requestTimeout = 30000; server.headersTimeout = 10000;
  server.keepAliveTimeout = 5000; server.maxHeadersCount = 50;
  return server;
}
if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href) {
  const config = edgeConfig(process.env);
  createSecureEdge(config).listen(config.port, config.host, () =>
    console.log(JSON.stringify({ event: 'secure_edge_listening', mode: config.mode, origin: config.origin.origin })));
}
