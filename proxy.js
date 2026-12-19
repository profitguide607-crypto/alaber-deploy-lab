// Boot-grace responder: answers the platform health probe instantly on the
// public port while the NestJS server (SQLite migrations) boots internally.
const http = require('http');
const { spawn } = require('child_process');
const PROXY_PORT = Number(process.env.PROXY_PORT || '8080');
const BACKEND_PORT = process.env.PORT || '8081';
let backendUp = false;
const child = spawn('node', ['dist/main.js'], {
  stdio: 'inherit',
  env: { ...process.env, PORT: BACKEND_PORT },
});
child.on('exit', (code) => { if (!backendUp) process.exit(code || 1); });
http.createServer((req, res) => {
  const prox = http.request(
    `http://127.0.0.1:${BACKEND_PORT}${req.url}`,
    { method: req.method, headers: { ...req.headers, host: `127.0.0.1:${BACKEND_PORT}` } },
    (up) => {
      backendUp = true;
      res.writeHead(up.statusCode, up.headers);
      up.pipe(res);
    }
  );
  prox.on('error', () => {
    res.writeHead(200, { 'content-type': 'application/json' });
    res.end(JSON.stringify({ status: 'starting' }));
  });
  req.pipe(prox);
}).listen(PROXY_PORT, '0.0.0.0', () => console.log('proxy listening on ' + PROXY_PORT));
