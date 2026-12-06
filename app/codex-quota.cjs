'use strict';

const fs = require('node:fs/promises');
const path = require('node:path');
const usageUrl = 'https://chatgpt.com/backend-api/wham/usage';

function reading(raw, name) {
  const match = raw.match(new RegExp('^\\s*' + name + '\\s*:\\s*"?([A-Za-z0-9._~-]+)"?\\s*$', 'm'));
  return match?.[1];
}

async function credentials(provider) {
  const dir = path.join(process.env.APPDATA, 'cc-go-proxy', 'creds');
  const current = path.join(dir, 'oauth-' + provider + '.ktav');
  try {
    const raw = await fs.readFile(current, 'utf8');
    return { access_token: reading(raw, 'access_token'), account_id: reading(raw, 'account_id') };
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    return JSON.parse(await fs.readFile(path.join(dir, 'oauth-' + provider + '.json'), 'utf8'));
  }
}

function windowSnapshot(data) {
  if (!data || !Number.isFinite(data.used_percent)) return null;
  return {
    used: Math.max(0, Math.min(100, data.used_percent)),
    seconds: Number.isFinite(data.limit_window_seconds) ? data.limit_window_seconds : null,
    resets: Number.isFinite(data.reset_at) ? data.reset_at : null,
  };
}

async function readUsage(provider) {
  if (!/^[a-zA-Z0-9][a-zA-Z0-9_-]{0,39}$/.test(provider)) return { state: 'unavailable' };
  let auth;
  try { auth = await credentials(provider); } catch { return { state: 'signIn' }; }
  if (!/^[A-Za-z0-9._~-]+$/.test(auth.access_token || '')) return { state: 'signIn' };
  const headers = { Authorization: 'Bearer ' + auth.access_token, Accept: 'application/json' };
  if (/^[A-Za-z0-9._-]+$/.test(auth.account_id || '')) headers['ChatGPT-Account-Id'] = auth.account_id;
  const response = await fetch(usageUrl, { headers, redirect: 'error', signal: AbortSignal.timeout(8000) });
  if (response.status === 401) return { state: 'signIn' };
  if (!response.ok) return { state: 'unavailable' };
  const result = await response.json();
  return {
    state: 'ready',
    plan: typeof result.plan_type === 'string' && /^[a-z0-9_-]{1,24}$/i.test(result.plan_type) ? result.plan_type : null,
    primary: windowSnapshot(result.rate_limit?.primary_window),
    secondary: windowSnapshot(result.rate_limit?.secondary_window),
  };
}

if (require.main === module) {
  readUsage(process.argv[2] || '')
    .then((result) => process.stdout.write(JSON.stringify(result)))
    .catch(() => process.stdout.write('{"state":"unavailable"}'));
}

module.exports = { reading, windowSnapshot };
