const net = require('node:net');
const fs = require('node:fs');
const path = require('node:path');
const { spawn } = require('node:child_process');

const logDir = path.resolve(__dirname, '..', '..', 'runtime', 'logs');
const host = '127.0.0.1';
const ports = require('../switcher-ports.json');
const ccgpPort = ports.ccgp;
const pollDelay = 350;
const startupTimeout = 12_000;
fs.mkdirSync(logDir, { recursive: true });

function listening(port) {
  return new Promise((resolve) => {
    const socket = net.connect({ host, port });
    const finish = (result) => {
      socket.destroy();
      resolve(result);
    };
    socket.once('connect', () => finish(true));
    socket.once('error', () => finish(false));
    socket.setTimeout(pollDelay, () => finish(false));
  });
}

function waitUntilListening(port, name) {
  return new Promise((resolve, reject) => {
    const deadline = Date.now() + startupTimeout;
    async function check() {
      if (await listening(port)) return resolve();
      if (Date.now() >= deadline) return reject(new Error(name + ' unavailable on port ' + port));
      setTimeout(check, pollDelay);
    }
    check();
  });
}

function spawnHidden(script, args, name) {
  const log = fs.openSync(path.join(logDir, name + '.log'), 'a');
  return new Promise((resolve, reject) => {
    try {
      const child = spawn(process.execPath, [script, ...args], {
        cwd: __dirname,
        detached: true,
        windowsHide: true,
        stdio: ['ignore', log, log],
      });
      child.once('error', reject);
      child.once('spawn', () => {
        child.unref();
        resolve();
      });
    } catch (error) {
      reject(error);
    } finally {
      fs.closeSync(log);
    }
  });
}

async function ensureServer(port, name, script, args = []) {
  if (await listening(port)) return;
  await spawnHidden(script, args, name);
  await waitUntilListening(port, name);
}

async function main() {
  const ccgpScript = path.join(process.env.APPDATA, 'npm', 'node_modules', '@cc-go-proxy', 'ccgp', 'bin', 'ccgp.js');
  await ensureServer(ccgpPort, 'ccgp-start', ccgpScript, ['--start']);
  await Promise.all([
    ensureServer(ports.claude, 'claude-gateway-bridge', path.join(__dirname, 'claude-gateway-bridge.cjs')),
    ensureServer(ports.antigravity, 'agy-openai-bridge', path.join(__dirname, 'agy-openai-bridge.cjs')),
  ]);
}

main().catch((error) => {
  fs.appendFileSync(path.join(logDir, 'startup.log'), new Date().toISOString() + ' ' + error.message + '\n');
  process.exitCode = 1;
});
