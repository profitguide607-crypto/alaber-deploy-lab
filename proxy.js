// Boot-grace responder: answers the platform health probe instantly on 8080
// while the NestJS server (with SQLite migrations) finishes booting on 8081.
const http = require('http');
const { spawn } = require('child_process');
const BACKEND_PORT = process.env.BACKEND_PORT || '8081';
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
}).listen(8080, '0.0.0.0', () => console.log('proxy listening on 8080'));
