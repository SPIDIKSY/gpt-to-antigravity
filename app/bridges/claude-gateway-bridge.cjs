const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');
const { timingSafeEqual } = require('node:crypto');

const ports = require('../switcher-ports.json');
const PORT = ports.claude;
const CREDS = path.join(process.env.APPDATA, 'cc-go-proxy', 'creds', 'profile-tokens.ktav');
const logDir = path.resolve(__dirname, '..', '..', 'runtime', 'logs');
fs.mkdirSync(logDir, { recursive: true });
const logFile = path.join(logDir, 'claude-gateway-bridge.log');
const statusFile = path.join(logDir, 'agy-openai-status.json');

function saveStatus(headers, code) {
  const status = {
    updated_at: new Date().toISOString(),
    http_status: code,
    plan: headers['x-codex-plan-type'] || null,
    balance: headers['x-codex-credits-balance'] || null,
    reset_at: headers['x-codex-primary-reset-at'] || null,
    reset_after_seconds: headers['x-codex-primary-reset-after-seconds'] || null,
  };
  fs.writeFileSync(statusFile, JSON.stringify(status, null, 2));
}

function log(line) {
  fs.appendFileSync(logFile, `${new Date().toISOString()} ${line}\n`);
}

function desktopRoute() {
  const route = JSON.parse(fs.readFileSync(path.join(logDir, '..', 'claude-desktop-route.json'), 'utf8'));
  if (typeof route.profile !== 'string' || !/^[a-zA-Z0-9][a-zA-Z0-9_-]*$/.test(route.profile) ||
      typeof route.key !== 'string' || !/^[a-f0-9]{64}$/.test(route.key)) throw new Error('Desktop connection is not configured');
  return route;
}

function allowed(req, key) {
  const token = (req.headers.authorization || '').replace(/^Bearer /i, '') || req.headers['x-api-key'];
  return typeof token === 'string' && token.length === key.length &&
    Buffer.byteLength(token) === key.length && timingSafeEqual(Buffer.from(token), Buffer.from(key));
}

function profileToken(profile) {
  const text = fs.readFileSync(CREDS, 'utf8');
  for (const [, name, token] of text.matchAll(/profile:\s*([^\s]+)\s+token:\s*([0-9a-f]+)/g)) {
    if (name === profile) return token;
  }
  throw new Error('No ccgp URL token for the selected connection');
}

const MODELS = [
  { type: 'model', id: 'claude-fable-4-5', display_name: 'Fable', created_at: '2025-11-01T00:00:00Z' },
  { type: 'model', id: 'claude-opus-4-5', display_name: 'Opus', created_at: '2025-11-01T00:00:00Z' },
  { type: 'model', id: 'claude-sonnet-4-5', display_name: 'Sonnet', created_at: '2025-09-29T00:00:00Z' },
  { type: 'model', id: 'claude-haiku-4-5', display_name: 'Haiku', created_at: '2025-10-01T00:00:00Z' },
];

function routeOf(url) {
  return url.split('?')[0].replace(/\/{2,}/g, '/').replace(/\/+$/, '') || '/';
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) });
  res.end(body);
}

const server = http.createServer((req, res) => {
  const route = routeOf(req.url);
  let connection;
  try { connection = desktopRoute(); } catch {
    return sendJson(res, 503, { type: 'error', error: { type: 'api_error', message: 'Configure the Desktop connection in Switcher' } });
  }
  if (!allowed(req, connection.key)) {
    return sendJson(res, 401, { type: 'error', error: { type: 'authentication_error', message: 'Invalid local gateway key' } });
  }
  log(req.method + " " + route);

  if (req.method === 'GET' && route === '/v1/models') {
    return sendJson(res, 200, {
      data: MODELS,
      has_more: false,
      first_id: MODELS[0].id,
      last_id: MODELS[MODELS.length - 1].id,
    });
  }

  if (req.method === 'HEAD' && route === '/api/hello') {
    res.writeHead(200, { 'Content-Type': 'application/json' });
    return res.end();
  }

  if (route !== '/v1/messages' && route !== '/v1/messages/count_tokens') {
    return sendJson(res, 404, { type: 'error', error: { type: 'not_found_error', message: 'Not found' } });
  }

  let upstreamPath;
  try {
    upstreamPath = `http://127.0.0.1:${ports.ccgp}/call/${profileToken(connection.profile)}${req.url}`;
  } catch (err) {
    return sendJson(res, 500, { type: 'error', error: { type: 'api_error', message: `bridge: ${err.message}` } });
  }

  const target = new URL(upstreamPath);
  const headers = { ...req.headers, host: target.host };
  delete headers.authorization;
  delete headers['x-api-key'];
  const upstream = http.request({
    hostname: target.hostname,
    port: target.port,
    path: target.pathname + target.search,
    method: req.method,
    headers,
  }, (upstreamRes) => {
    saveStatus(upstreamRes.headers, upstreamRes.statusCode);
    log(`  -> ${upstreamRes.statusCode} ${upstreamRes.headers['content-type'] || ''}`);
    res.writeHead(upstreamRes.statusCode, upstreamRes.headers);
    upstreamRes.pipe(res);
  });

  upstream.on('error', (err) => {
    log(`  !! ${err.message}`);
    if (!res.headersSent) {
      sendJson(res, 502, { type: 'error', error: { type: 'api_error', message: `bridge: ${err.message}` } });
    } else {
      res.end();
    }
  });

  req.on('aborted', () => upstream.destroy());
  req.pipe(upstream);
});

server.listen(PORT, '127.0.0.1', () => log(`bridge listening on http://127.0.0.1:${PORT}`));
