const http = require('node:http');
const fs = require('node:fs');
const path = require('node:path');

const PORT = require('../switcher-ports.json').antigravity;
const CREDS = path.join(process.env.APPDATA, 'cc-go-proxy', 'creds', 'profile-tokens.ktav');
const logDir = path.resolve(__dirname, '..', '..', 'runtime', 'logs');
fs.mkdirSync(logDir, { recursive: true });
const logFile = path.join(logDir, 'agy-openai-bridge.log');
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

const MODELS = (process.env.AGY_BRIDGE_MODELS || 'gpt-6.2-astra,gpt-6.2-sol,gpt-6.1-terra,gpt-6-luna')
  .split(',')
  .map((s) => s.trim())
  .filter(Boolean);

function log(line) {
  fs.appendFileSync(logFile, `${new Date().toISOString()} ${line}\n`);
}

function selectedProfile() {
  try {
    const { profile } = JSON.parse(fs.readFileSync(path.join(logDir, '..', 'antigravity-route.json'), 'utf8'));
    if (typeof profile !== 'string' || !/^[a-zA-Z0-9][a-zA-Z0-9_-]*$/.test(profile)) {
      throw new Error('Invalid Antigravity connection name');
    }
    return profile;
  } catch (error) {
    if (error.code === 'ENOENT') return 'codex';
    throw error;
  }
}

function profileToken() {
  const profile = selectedProfile();
  const text = fs.readFileSync(CREDS, 'utf8');
  const rows = text.matchAll(/profile:\s*([^\s]+)\s+token:\s*([0-9a-f]+)/g);
  for (const [, name, token] of rows) {
    if (name === profile) return token;
  }
  throw new Error('No ccgp URL token for the selected connection');
}

function routeOf(url) {
  return url.split('?')[0].replace(/\/{2,}/g, '/').replace(/\/+$/, '') || '/';
}

function sendJson(res, status, payload) {
  const body = JSON.stringify(payload);
  res.writeHead(status, { 'Content-Type': 'application/json', 'Content-Length': Buffer.byteLength(body) });
  res.end(body);
}

function openAiError(message, type = 'api_error', code = null) {
  return { error: { message, type, code } };
}

function readBody(req) {
  return new Promise((resolve, reject) => {
    const chunks = [];
    req.on('data', (c) => chunks.push(c));
    req.on('end', () => resolve(Buffer.concat(chunks).toString('utf8')));
    req.on('error', reject);
  });
}

function contentToAnthropic(content) {
  if (content == null) return [];
  if (typeof content === 'string') return [{ type: 'text', text: content }];
  if (!Array.isArray(content)) return [{ type: 'text', text: String(content) }];
  const out = [];
  for (const part of content) {
    if (!part || typeof part !== 'object') continue;
    if (part.type === 'text') {
      out.push({ type: 'text', text: part.text || '' });
    } else if (part.type === 'image_url' && part.image_url) {
      const url = part.image_url.url || '';
      const m = url.match(/^data:([^;]+);base64,(.*)$/s);
      if (m) {
        out.push({ type: 'image', source: { type: 'base64', media_type: m[1], data: m[2] } });
      } else if (url) {
        out.push({ type: 'image', source: { type: 'url', url } });
      }
    } else if (part.type === 'input_text' && part.text) {
      out.push({ type: 'text', text: part.text });
    }
  }
  return out;
}

function convertTools(tools) {
  if (!Array.isArray(tools)) return undefined;
  const out = [];
  for (const t of tools) {
    if (!t || t.type !== 'function' || !t.function) continue;
    out.push({
      name: t.function.name,
      description: t.function.description || '',
      input_schema: t.function.parameters || { type: 'object', properties: {} },
    });
  }
  return out.length ? out : undefined;
}

function convertToolChoice(choice) {
  if (!choice) return undefined;
  if (choice === 'auto') return { type: 'auto' };
  if (choice === 'required') return { type: 'any' };
  if (choice === 'none') return undefined;
  if (typeof choice === 'object' && choice.function && choice.function.name) {
    return { type: 'tool', name: choice.function.name };
  }
  return undefined;
}

function openAiToAnthropic(body, model) {
  const systemParts = [];
  const messages = [];

  for (const msg of body.messages || []) {
    if (!msg || !msg.role) continue;
    if (msg.role === 'system' || msg.role === 'developer') {
      const text = typeof msg.content === 'string'
        ? msg.content
        : (Array.isArray(msg.content) ? msg.content.map((p) => p.text || '').join('\n') : '');
      if (text) systemParts.push(text);
      continue;
    }

    if (msg.role === 'tool') {
      const block = {
        type: 'tool_result',
        tool_use_id: msg.tool_call_id,
        content: typeof msg.content === 'string' ? msg.content : JSON.stringify(msg.content),
      };
      const last = messages[messages.length - 1];
      if (last && last.role === 'user' && Array.isArray(last.content) && last.content.every((b) => b.type === 'tool_result')) {
        last.content.push(block);
      } else {
        messages.push({ role: 'user', content: [block] });
      }
      continue;
    }

    if (msg.role === 'assistant') {
      const blocks = [];
      if (typeof msg.content === 'string' && msg.content) {
        blocks.push({ type: 'text', text: msg.content });
      } else if (Array.isArray(msg.content)) {
        blocks.push(...contentToAnthropic(msg.content));
      }
      if (Array.isArray(msg.tool_calls)) {
        for (const call of msg.tool_calls) {
          if (!call || !call.function) continue;
          let input = {};
          try { input = JSON.parse(call.function.arguments || '{}'); } catch (e) { input = {}; }
          blocks.push({
            type: 'tool_use',
            id: call.id || `toolu_${Math.random().toString(36).slice(2)}`,
            name: call.function.name,
            input,
          });
        }
      }
      if (blocks.length) messages.push({ role: 'assistant', content: blocks });
      continue;
    }

    if (msg.role === 'user') {
      const blocks = contentToAnthropic(msg.content);
      if (blocks.length) messages.push({ role: 'user', content: blocks });
    }
  }

  const out = {
    model,
    max_tokens: body.max_completion_tokens || body.max_tokens || 8192,
    messages,
  };
  if (systemParts.length) out.system = systemParts.join('\n\n');
  if (typeof body.temperature === 'number') out.temperature = body.temperature;
  if (typeof body.top_p === 'number') out.top_p = body.top_p;
  if (Array.isArray(body.stop) && body.stop.length) out.stop_sequences = body.stop;
  else if (typeof body.stop === 'string' && body.stop) out.stop_sequences = [body.stop];
  const tools = convertTools(body.tools);
  if (tools) out.tools = tools;
  const toolChoice = convertToolChoice(body.tool_choice);
  if (toolChoice) out.tool_choice = toolChoice;
  if (body.stream) out.stream = true;
  return out;
}

function anthropicToOpenAi(message, model) {
  const textParts = [];
  const toolCalls = [];
  for (const block of message.content || []) {
    if (block.type === 'text') textParts.push(block.text || '');
    if (block.type === 'tool_use') {
      toolCalls.push({
        id: block.id,
        type: 'function',
        function: { name: block.name, arguments: JSON.stringify(block.input || {}) },
      });
    }
  }
  const finish = message.stop_reason === 'tool_use' ? 'tool_calls'
    : message.stop_reason === 'max_tokens' ? 'length' : 'stop';
  const usage = message.usage || {};
  return {
    id: `chatcmpl-${Date.now()}`,
    object: 'chat.completion',
    created: Math.floor(Date.now() / 1000),
    model,
    choices: [{
      index: 0,
      message: {
        role: 'assistant',
        content: textParts.length ? textParts.join('') : null,
        ...(toolCalls.length ? { tool_calls: toolCalls } : {}),
      },
      finish_reason: finish,
    }],
    usage: {
      prompt_tokens: usage.input_tokens || 0,
      completion_tokens: usage.output_tokens || 0,
      total_tokens: (usage.input_tokens || 0) + (usage.output_tokens || 0),
    },
  };
}

function streamAnthropicAsOpenAi(upstreamRes, res, model, includeUsage) {
  const id = `chatcmpl-${Date.now()}`;
  const created = Math.floor(Date.now() / 1000);
  let sentRole = false;
  let finishReason = null;
  let closed = false;
  const toolIndexByBlock = new Map();
  let nextToolIndex = 0;
  const usage = { input_tokens: 0, output_tokens: 0 };

  res.writeHead(200, {
    'Content-Type': 'text/event-stream',
    'Cache-Control': 'no-cache',
    Connection: 'keep-alive',
    'X-Accel-Buffering': 'no',
  });

  const send = (payload) => {
    if (closed) return;
    res.write(`data: ${JSON.stringify(payload)}\n\n`);
  };

  const chunk = (delta, finish = null) => ({
    id,
    object: 'chat.completion.chunk',
    created,
    model,
    choices: [{ index: 0, delta, finish_reason: finish }],
  });

  const ensureRole = () => {
    if (sentRole) return;
    sentRole = true;
    send(chunk({ role: 'assistant' }));
  };

  const sendUsageChunk = () => {
    send({
      id,
      object: 'chat.completion.chunk',
      created,
      model,
      choices: [],
      usage: {
        prompt_tokens: usage.input_tokens,
        completion_tokens: usage.output_tokens,
        total_tokens: usage.input_tokens + usage.output_tokens,
      },
    });
  };

  let buffer = '';
  upstreamRes.setEncoding('utf8');
  upstreamRes.on('data', (data) => {
    buffer += data;
    let idx;
    while ((idx = buffer.indexOf('\n\n')) >= 0) {
      const raw = buffer.slice(0, idx);
      buffer = buffer.slice(idx + 2);
      const lines = raw.split('\n');
      let event = null;
      let payload = null;
      for (const line of lines) {
        if (line.startsWith('event:')) event = line.slice(6).trim();
        else if (line.startsWith('data:')) payload = line.slice(5).trim();
      }
      if (!payload) continue;
      let obj;
      try { obj = JSON.parse(payload); } catch (e) { continue; }
      const type = event || obj.type;

      if (type === 'message_start') {
        ensureRole();
        const u = (obj.message && obj.message.usage) || {};
        usage.input_tokens = u.input_tokens || usage.input_tokens;
      } else if (type === 'content_block_start') {
        ensureRole();
        const block = obj.content_block || {};
        if (block.type === 'tool_use') {
          const toolIndex = nextToolIndex++;
          toolIndexByBlock.set(obj.index, toolIndex);
          send(chunk({
            tool_calls: [{
              index: toolIndex,
              id: block.id,
              type: 'function',
              function: { name: block.name, arguments: '' },
            }],
          }));
        }
      } else if (type === 'content_block_delta') {
        const delta = obj.delta || {};
        if (delta.type === 'text_delta') {
          send(chunk({ content: delta.text || '' }));
        } else if (delta.type === 'input_json_delta') {
          const toolIndex = toolIndexByBlock.has(obj.index) ? toolIndexByBlock.get(obj.index) : 0;
          send(chunk({
            tool_calls: [{ index: toolIndex, function: { arguments: delta.partial_json || '' } }],
          }));
        }
      } else if (type === 'message_delta') {
        const stop = (obj.delta || {}).stop_reason;
        const u = obj.usage || {};
        if (typeof u.output_tokens === 'number') usage.output_tokens = u.output_tokens;
        finishReason = stop === 'tool_use' ? 'tool_calls'
          : stop === 'max_tokens' ? 'length' : 'stop';
      } else if (type === 'message_stop') {
        send(chunk({}, finishReason || 'stop'));
        if (includeUsage) sendUsageChunk();
        if (!closed) { res.write('data: [DONE]\n\n'); res.end(); closed = true; }
      } else if (type === 'error') {
        const msg = (obj.error && obj.error.message) || 'upstream error';
        send({ error: { message: msg, type: 'api_error', code: null } });
        if (!closed) { res.write('data: [DONE]\n\n'); res.end(); closed = true; }
      }
    }
  });

  upstreamRes.on('end', () => {
    if (!closed) {
      if (!sentRole) ensureRole();
      send(chunk({}, finishReason || 'stop'));
      if (includeUsage) sendUsageChunk();
      res.write('data: [DONE]\n\n');
      res.end();
      closed = true;
    }
  });

  upstreamRes.on('error', (err) => {
    log(`  !! upstream stream error: ${err.message}`);
    if (!closed) { res.end(); closed = true; }
  });

  res.on('close', () => { closed = true; });
}

async function handleChat(req, res) {
  const raw = await readBody(req);
  let body;
  try { body = JSON.parse(raw); } catch (e) {
    return sendJson(res, 400, openAiError('invalid JSON body', 'invalid_request_error'));
  }

  const requestedModel = body.model || MODELS[0];
  const model = requestedModel;
  const anthropicModel = model === 'gpt-6.2-astra' ? 'claude-fable-4-5'
    : model === 'gpt-6.2-sol' ? 'claude-opus-4-5'
    : model === 'gpt-6-luna' ? 'claude-haiku-4-5' : 'claude-sonnet-4-5';
  const anthropicBody = openAiToAnthropic(body, anthropicModel);
  log(`REQ model=${model} stream=${!!body.stream} messages=${(body.messages || []).length} tools=${(body.tools || []).length}`);

  let upstreamPath;
  try {
    upstreamPath = `http://127.0.0.1:60093/call/${profileToken()}/v1/messages`;
  } catch (err) {
    return sendJson(res, 500, openAiError(`bridge: ${err.message}`));
  }

  const payload = JSON.stringify(anthropicBody);
  const target = new URL(upstreamPath);
  const upstream = http.request({
    hostname: target.hostname,
    port: target.port,
    path: target.pathname + target.search,
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'content-length': Buffer.byteLength(payload),
      'anthropic-version': '2023-06-01',
      ...(body.stream ? { accept: 'text/event-stream' } : {}),
    },
  }, (upstreamRes) => {
    saveStatus(upstreamRes.headers, upstreamRes.statusCode);
    log(`  -> ${upstreamRes.statusCode} ${upstreamRes.headers['content-type'] || ''}`);
    if (body.stream && upstreamRes.statusCode === 200) {
      streamAnthropicAsOpenAi(upstreamRes, res, model, !!(body.stream_options && body.stream_options.include_usage));
      return;
    }
    const chunks = [];
    upstreamRes.on('data', (c) => chunks.push(c));
    upstreamRes.on('end', () => {
      const text = Buffer.concat(chunks).toString('utf8');
      if (upstreamRes.statusCode !== 200) {
        log(`  !! error body: ${text.slice(0, 1000)}`);
        let msg = text;
        try {
          const parsed = JSON.parse(text);
          msg = (parsed.error && parsed.error.message) || text;
        } catch (e) {}
        return sendJson(res, upstreamRes.statusCode, openAiError(msg, 'api_error'));
      }
      try {
        const parsed = JSON.parse(text);
        return sendJson(res, 200, anthropicToOpenAi(parsed, model));
      } catch (e) {
        log(`  !! bad upstream json: ${text.slice(0, 500)}`);
        return sendJson(res, 502, openAiError('bad upstream response'));
      }
    });
  });

  upstream.on('error', (err) => {
    log(`  !! ${err.message}`);
    if (!res.headersSent) sendJson(res, 502, openAiError(`bridge: ${err.message}`));
    else res.end();
  });

  req.on('aborted', () => upstream.destroy());
  upstream.write(payload);
  upstream.end();
}

const server = http.createServer(async (req, res) => {
  const route = routeOf(req.url);
  log(`${req.method} ${req.url}`);
  try {
    if (req.method === 'GET' && (route === '/v1/models' || route === '/models')) {
      return sendJson(res, 200, {
        object: 'list',
        data: MODELS.map((id) => ({ id, object: 'model', created: 0, owned_by: 'ccgp' })),
      });
    }
    if (req.method === 'POST' && (route === '/v1/chat/completions' || route === '/chat/completions')) {
      return await handleChat(req, res);
    }
    if (req.method === 'GET' && route === '/health') {
      return sendJson(res, 200, { ok: true, models: MODELS });
    }
    return sendJson(res, 404, openAiError('not found', 'invalid_request_error'));
  } catch (err) {
    log(`  !! handler error: ${err.stack || err.message}`);
    if (!res.headersSent) sendJson(res, 500, openAiError(err.message));
    else res.end();
  }
});

server.listen(PORT, '127.0.0.1', () => log(`agy bridge listening on http://127.0.0.1:${PORT} models=${MODELS.join(',')}`));
