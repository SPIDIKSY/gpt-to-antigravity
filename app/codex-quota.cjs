'use strict';

const fs = require('node:fs/promises');
const https = require('node:https');
const net = require('node:net');
const path = require('node:path');
const tls = require('node:tls');

const usageUrl = 'https://chatgpt.com/backend-api/wham/usage';
const maxBodyBytes = 65536;
const timeoutMs = 8000;

function reading(raw, name) {
  const match = raw.match(new RegExp('^\\s*' + name + '\\s*:\\s*"?([A-Za-z0-9._~-]+)"?\\s*$', 'm'));
  return match?.[1];
}

function ccgpDir() {
  return path.join(process.env.APPDATA || '', 'cc-go-proxy');
}

async function credentials(provider) {
  const dir = path.join(ccgpDir(), 'creds');
  const current = path.join(dir, 'oauth-' + provider + '.ktav');
  try {
    const raw = await fs.readFile(current, 'utf8');
    return { access_token: reading(raw, 'access_token'), account_id: reading(raw, 'account_id') };
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    return JSON.parse(await fs.readFile(path.join(dir, 'oauth-' + provider + '.json'), 'utf8'));
  }
}

function findEntryProxy(lines, sectionName, entryName) {
  if (!entryName) return '';
  let inSection = false;
  let depth = 0;
  let currentName = '';
  let currentProxy = '';
  for (const line of lines) {
    if (!inSection) {
      if (new RegExp('^' + sectionName + '\\s*:\\s*\\[').test(line)) { inSection = true; depth = 1; }
      continue;
    }
    const opens = (line.match(/\[/g) || []).length;
    const closes = (line.match(/\]/g) || []).length;
    if (depth === 1) {
      const mName = line.match(/^\s*name\s*:\s*"?([^\s"]+)"?/);
      if (mName) {
        if (currentName === entryName && currentProxy) return currentProxy;
        currentName = mName[1];
        currentProxy = '';
      }
      const mProxy = line.match(/^\s*proxy\s*:\s*"?([^\s"]+)"?/);
      if (mProxy) currentProxy = mProxy[1];
    }
    depth += opens - closes;
    if (depth <= 0) break;
  }
  return currentName === entryName ? currentProxy : '';
}

function resolveProxyFromConfig(rawConfig, provider, profile) {
  const lines = String(rawConfig || '')
    .split(/\r?\n/)
    .filter((l) => !/^\s*#/.test(l));
  let globalProxy = '';
  for (const line of lines) {
    const m = line.match(/^\s*connections\.proxy\s*:\s*"?([^\s"]+)"?/);
    if (m) globalProxy = m[1];
  }
  const providerProxy = findEntryProxy(lines, 'providers', provider);
  const profileProxy = findEntryProxy(lines, 'profiles', profile);
  const chosen = profileProxy || providerProxy || globalProxy;
  if (chosen) return chosen.toLowerCase() === 'none' ? null : chosen;
  return process.env.HTTPS_PROXY || process.env.https_proxy || process.env.ALL_PROXY || process.env.all_proxy || null;
}

function openSocks5Tunnel(proxyUrl, targetHost, targetPort, ms) {
  return new Promise((resolve, reject) => {
    const port = Number(proxyUrl.port) || 1080;
    const sock = net.connect({ host: proxyUrl.hostname, port });
    const user = decodeURIComponent(proxyUrl.username || '');
    const pass = decodeURIComponent(proxyUrl.password || '');
    let settled = false;
    const fail = (err) => {
      if (settled) return;
      settled = true;
      sock.destroy();
      reject(err);
    };
    sock.setTimeout(ms, () => fail(new Error('SOCKS5 timeout')));
    sock.on('error', fail);

    let step = 'greeting';
    let buf = Buffer.alloc(0);
    const sendConnect = () => {
      step = 'connect';
      const hostBuf = Buffer.from(targetHost, 'utf8');
      const req = Buffer.alloc(7 + hostBuf.length);
      req[0] = 0x05; req[1] = 0x01; req[2] = 0x00; req[3] = 0x03; req[4] = hostBuf.length;
      hostBuf.copy(req, 5);
      req.writeUInt16BE(targetPort, 5 + hostBuf.length);
      sock.write(req);
    };

    sock.once('connect', () => {
      sock.write(user ? Buffer.from([0x05, 0x02, 0x00, 0x02]) : Buffer.from([0x05, 0x01, 0x00]));
    });

    sock.on('data', (chunk) => {
      buf = Buffer.concat([buf, chunk]);
      if (step === 'greeting' && buf.length >= 2) {
        const method = buf[1];
        if (buf[0] !== 0x05 || method === 0xff) return fail(new Error('SOCKS5 auth rejected'));
        buf = buf.subarray(2);
        if (method === 0x02) {
          step = 'auth';
          const u = Buffer.from(user, 'utf8');
          const p = Buffer.from(pass, 'utf8');
          const authBuf = Buffer.alloc(3 + u.length + p.length);
          authBuf[0] = 0x01; authBuf[1] = u.length; u.copy(authBuf, 2);
          authBuf[2 + u.length] = p.length; p.copy(authBuf, 3 + u.length);
          sock.write(authBuf);
        } else {
          sendConnect();
        }
      } else if (step === 'auth' && buf.length >= 2) {
        if (buf[1] !== 0x00) return fail(new Error('SOCKS5 credentials failed'));
        buf = buf.subarray(2);
        sendConnect();
      } else if (step === 'connect' && buf.length >= 4) {
        if (buf[0] !== 0x05 || buf[1] !== 0x00) return fail(new Error('SOCKS5 connect failed: ' + buf[1]));
        const atyp = buf[3];
        const needed = atyp === 1 ? 10 : atyp === 4 ? 22 : atyp === 3 && buf.length >= 5 ? 7 + buf[4] : 9999;
        if (buf.length < needed) return;
        settled = true;
        sock.removeAllListeners('data');
        sock.removeAllListeners('error');
        sock.setTimeout(0);
        resolve(sock);
      }
    });
  });
}

function openHttpConnectTunnel(proxyUrl, targetHost, targetPort, ms) {
  return new Promise((resolve, reject) => {
    const useTls = proxyUrl.protocol === 'https:';
    const port = Number(proxyUrl.port) || (useTls ? 443 : 8080);
    const sock = useTls
      ? tls.connect({ host: proxyUrl.hostname, port, servername: proxyUrl.hostname })
      : net.connect({ host: proxyUrl.hostname, port });
    let settled = false;
    const fail = (err) => {
      if (settled) return;
      settled = true;
      sock.destroy();
      reject(err);
    };
    sock.setTimeout(ms, () => fail(new Error('HTTP proxy timeout')));
    sock.on('error', fail);

    const auth = proxyUrl.username || proxyUrl.password
      ? 'Proxy-Authorization: Basic ' + Buffer.from(decodeURIComponent(proxyUrl.username) + ':' + decodeURIComponent(proxyUrl.password)).toString('base64') + '\r\n'
      : '';
    const onReady = () => {
      sock.write(`CONNECT ${targetHost}:${targetPort} HTTP/1.1\r\nHost: ${targetHost}:${targetPort}\r\n${auth}\r\n`);
    };
    sock.once(useTls ? 'secureConnect' : 'connect', onReady);

    let head = '';
    sock.on('data', (chunk) => {
      head += chunk.toString('latin1');
      if (head.length > 8192) return fail(new Error('Proxy response too large'));
      if (!head.includes('\r\n\r\n')) return;
      const statusLine = head.split('\r\n')[0];
      if (!/^HTTP\/1\.[01]\s+200\b/i.test(statusLine)) return fail(new Error('Proxy CONNECT failed: ' + statusLine));
      settled = true;
      sock.removeAllListeners('data');
      sock.removeAllListeners('error');
      sock.setTimeout(0);
      resolve(sock);
    });
  });
}

function decodeChunked(raw) {
  let out = '';
  let pos = 0;
  while (pos < raw.length) {
    const end = raw.indexOf('\r\n', pos);
    if (end === -1) break;
    const size = parseInt(raw.slice(pos, end).split(';')[0].trim(), 16);
    if (!Number.isFinite(size) || size <= 0) break;
    const start = end + 2;
    out += raw.slice(start, start + size);
    pos = start + size + 2;
  }
  return out;
}

function requestOverTls(socket, host, reqPath, headers, ms) {
  return new Promise((resolve, reject) => {
    const tlsSock = tls.connect({ socket, servername: host });
    let settled = false;
    const fail = (err) => {
      if (settled) return;
      settled = true;
      tlsSock.destroy();
      reject(err);
    };
    tlsSock.setTimeout(ms, () => fail(new Error('TLS timeout')));
    tlsSock.on('error', fail);
    tlsSock.once('secureConnect', () => {
      const headerLines = Object.entries(headers).map(([k, v]) => `${k}: ${v}`).join('\r\n');
      tlsSock.write(`GET ${reqPath} HTTP/1.1\r\nHost: ${host}\r\nConnection: close\r\n${headerLines}\r\n\r\n`);
    });
    let raw = '';
    tlsSock.setEncoding('utf8');
    tlsSock.on('data', (chunk) => {
      raw += chunk;
      if (raw.length > maxBodyBytes + 8192) fail(new Error('Response too large'));
    });
    tlsSock.on('end', () => {
      if (settled) return;
      settled = true;
      const splitIdx = raw.indexOf('\r\n\r\n');
      if (splitIdx === -1) return reject(new Error('Invalid HTTP response'));
      const head = raw.slice(0, splitIdx);
      const bodyRaw = raw.slice(splitIdx + 4);
      const statusMatch = head.match(/^HTTP\/1\.[01]\s+(\d{3})\b/i);
      const status = statusMatch ? Number(statusMatch[1]) : 0;
      const body = /transfer-encoding\s*:\s*chunked/i.test(head) ? decodeChunked(bodyRaw) : bodyRaw;
      resolve({ status, body });
    });
  });
}

async function httpsGet(urlString, headers, proxyString, ms) {
  const target = new URL(urlString);
  const port = Number(target.port) || 443;
  if (proxyString) {
    const proxyUrl = new URL(proxyString);
    const tunnel = /^socks5h?:$/i.test(proxyUrl.protocol)
      ? await openSocks5Tunnel(proxyUrl, target.hostname, port, ms)
      : await openHttpConnectTunnel(proxyUrl, target.hostname, port, ms);
    return requestOverTls(tunnel, target.hostname, target.pathname + target.search, headers, ms);
  }
  const options = {
    hostname: target.hostname,
    port,
    path: target.pathname + target.search,
    method: 'GET',
    headers,
    timeout: ms,
  };
  return new Promise((resolve, reject) => {
    const req = https.request(options, (res) => {
      let body = '';
      res.setEncoding('utf8');
      res.on('data', (chunk) => {
        body += chunk;
        if (body.length > maxBodyBytes) { res.destroy(); reject(new Error('Response too large')); }
      });
      res.on('end', () => resolve({ status: res.statusCode || 0, body }));
      res.on('error', reject);
    });
    req.on('timeout', () => req.destroy(new Error('Request timeout')));
    req.on('error', reject);
    req.end();
  });
}

function windowSnapshot(data) {
  if (!data || !Number.isFinite(data.used_percent)) return null;
  return {
    used: Math.max(0, Math.min(100, data.used_percent)),
    seconds: Number.isFinite(data.limit_window_seconds) ? data.limit_window_seconds : null,
    resets: Number.isFinite(data.reset_at) ? data.reset_at : null,
  };
}

async function readUsage(provider, profile) {
  if (!/^[a-zA-Z0-9][a-zA-Z0-9_-]{0,39}$/.test(provider)) return { state: 'unavailable' };
  let auth;
  try { auth = await credentials(provider); } catch { return { state: 'signIn' }; }
  if (!/^[A-Za-z0-9._~-]+$/.test(auth.access_token || '')) return { state: 'signIn' };

  let rawConfig = '';
  try { rawConfig = await fs.readFile(path.join(ccgpDir(), 'config.ktav'), 'utf8'); } catch (error) {
    if (error.code !== 'ENOENT') throw error;
  }
  const proxyUrl = resolveProxyFromConfig(rawConfig, provider, profile);

  const headers = {
    Authorization: 'Bearer ' + auth.access_token,
    Accept: 'application/json',
    'User-Agent': 'codex_cli_rs/0.169.0',
  };
  if (/^[A-Za-z0-9._-]+$/.test(auth.account_id || '')) headers['ChatGPT-Account-Id'] = auth.account_id;

  const response = await httpsGet(usageUrl, headers, proxyUrl, timeoutMs);
  if (response.status === 401) return { state: 'signIn' };
  if (response.status !== 200) return { state: 'unavailable' };
  const result = JSON.parse(response.body);
  return {
    state: 'ready',
    plan: typeof result.plan_type === 'string' && /^[a-z0-9_-]{1,24}$/i.test(result.plan_type) ? result.plan_type : null,
    primary: windowSnapshot(result.rate_limit?.primary_window),
    secondary: windowSnapshot(result.rate_limit?.secondary_window),
  };
}

if (require.main === module) {
  readUsage(process.argv[2] || '', process.argv[3] || '')
    .then((result) => process.stdout.write(JSON.stringify(result)))
    .catch(() => process.stdout.write('{"state":"unavailable"}'));
}

module.exports = { reading, windowSnapshot, resolveProxyFromConfig };
