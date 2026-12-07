'use strict';

const channel = window.chrome?.webview;
const selectIds = {
  AgyAccount: 'agy-account',
  ClaudeAccount: 'claude-account',
  SavedAccounts: 'saved-accounts',
};
const status = document.getElementById('result');
const modes = [...document.querySelectorAll('[data-mode]')];
const navigation = [...document.querySelectorAll('[data-page]')];
const accountName = document.getElementById('account-name');

function send(message) {
  if (channel) channel.postMessage(message);
  else status.textContent = 'Для управления открой приложение через Start.vbs.';
}

function selectPage(id) {
  for (const button of navigation) {
    if (button.dataset.page === id) button.setAttribute('aria-current', 'page');
    else button.removeAttribute('aria-current');
  }
  for (const page of document.querySelectorAll('.page')) page.hidden = page.id !== id;
}

function showMode(mode) {
  for (const button of modes) {
    const active = Number(button.dataset.mode) === mode;
    button.classList.toggle('active', active);
    button.setAttribute('aria-pressed', String(active));
  }
  document.getElementById('agy-account-row').hidden = mode !== 1;
  document.getElementById('quota').hidden = mode !== 1;
}

function updateSelect(node, data) {
  const values = Array.isArray(data.items) ? data.items : [];
  const existing = [...node.options].map((item) => item.value);
  if (JSON.stringify(existing) !== JSON.stringify(values)) {
    node.replaceChildren(...values.map((name) => {
      const option = document.createElement('option');
      option.value = name;
      option.textContent = name;
      return option;
    }));
  }
  if (data.selected !== null && data.selected !== undefined) node.value = data.selected;
}

function renderServices(text) {
  const list = document.getElementById('services');
  if (list.dataset.text === text) return;
  list.dataset.text = text;
  const rows = text.split(' | ').filter(Boolean).map((text) => {
    const item = document.createElement('li');
    const dot = document.createElement('span');
    dot.className = text.endsWith('работает') ? 'dot online' : 'dot';
    dot.setAttribute('aria-hidden', 'true');
    item.append(dot, document.createTextNode(text));
    return item;
  });
  list.replaceChildren(...rows);
}

function renderQuota(quota) {
  const hint = document.getElementById('quota-message');
  const list = document.getElementById('quota-windows');
  const stamp = JSON.stringify(quota);
  if (list.dataset.stamp === stamp) return;
  list.dataset.stamp = stamp;
  list.replaceChildren();
  if (quota?.state !== 'ready') {
    hint.textContent = {
      loading: 'Запрашиваю данные выбранного аккаунта…',
      signIn: 'Войди или обнови вход во вкладке «Аккаунты».',
      unavailable: 'Данные о лимитах сейчас недоступны.',
    }[quota?.state] || 'Выбери аккаунт ChatGPT.';
    return;
  }
  const windows = [quota.primary, quota.secondary].filter(Boolean);
  hint.textContent = windows.length ? (quota.plan ? 'Тариф: ' + quota.plan : '') : 'Для этого тарифа сроки и проценты не переданы.';
  for (const window of windows) {
    const row = document.createElement('div');
    row.className = 'quota-row';
    const header = document.createElement('header');
    const period = document.createElement('strong');
    const hours = window.seconds ? window.seconds / 3600 : null;
    period.textContent = hours === 168 ? 'Неделя' : hours ? hours + ' ч' : 'Период';
    const value = document.createElement('span');
    value.textContent = 'Осталось ' + Math.floor(100 - window.used) + '%';
    header.append(period, value);
    const bar = document.createElement('progress');
    bar.max = 100;
    bar.value = 100 - window.used;
    bar.setAttribute('aria-label', period.textContent + ' · остаток');
    const reset = document.createElement('small');
    if (window.resets) {
      const timestamp = new Date(window.resets * 1000);
      if (Number.isFinite(timestamp.getTime())) reset.textContent = 'Обновление ' + timestamp.toLocaleString('ru', { dateStyle: 'short', timeStyle: 'short' });
    }
    row.append(header, bar, reset);
    list.append(row);
  }
}

function renderUpdate(version, update) {
  const box = document.getElementById('app-update');
  const verEl = document.getElementById('app-version');
  const noteEl = document.getElementById('update-note');
  const installBtn = document.getElementById('install-update');
  const checkBtn = document.getElementById('check-update');
  if (!box || !verEl || !noteEl || !installBtn || !checkBtn) return;

  const info = update || {};
  const stateName = info.state || 'idle';
  const current = info.current || version || 'v…';
  const latest = info.latest || '';

  box.classList.toggle('has-update', stateName === 'available' || stateName === 'updating');
  verEl.textContent = stateName === 'available' && latest ? current + ' → ' + latest : current;

  if (stateName === 'checking') {
    noteEl.textContent = 'Проверка…';
    installBtn.hidden = true;
    checkBtn.hidden = false;
    checkBtn.disabled = true;
    checkBtn.textContent = 'Проверка…';
  } else if (stateName === 'available') {
    if (info.isGit) {
      noteEl.textContent = 'git pull';
      installBtn.hidden = true;
      checkBtn.hidden = false;
      checkBtn.disabled = false;
      checkBtn.textContent = 'Проверить снова';
    } else {
      noteEl.textContent = 'Доступно';
      installBtn.hidden = false;
      installBtn.disabled = false;
      installBtn.textContent = latest ? 'Обновить до ' + latest : 'Обновить';
      checkBtn.hidden = true;
    }
  } else if (stateName === 'updating') {
    noteEl.textContent = 'Обновление…';
    installBtn.hidden = false;
    installBtn.disabled = true;
    installBtn.textContent = 'Обновляю…';
    checkBtn.hidden = true;
  } else if (stateName === 'upToDate') {
    noteEl.textContent = 'Актуально';
    installBtn.hidden = true;
    checkBtn.hidden = false;
    checkBtn.disabled = false;
    checkBtn.textContent = 'Проверить обновления';
  } else if (stateName === 'error') {
    noteEl.textContent = 'Ошибка';
    installBtn.hidden = true;
    checkBtn.hidden = false;
    checkBtn.disabled = false;
    checkBtn.textContent = 'Повторить';
  } else {
    noteEl.textContent = '';
    installBtn.hidden = true;
    checkBtn.hidden = false;
    checkBtn.disabled = false;
    checkBtn.textContent = 'Проверить обновления';
  }
}

function render(state) {
  if (!state || state.type !== 'state') return;
  showMode(state.mode);
  for (const [name, id] of Object.entries(selectIds)) updateSelect(document.getElementById(id), state.selects[name]);
  renderServices(state.services);
  status.textContent = state.result;
  document.querySelector('[data-action="ApplyClaude"]').textContent = state.claudeLabel;
  document.querySelector('[data-action="SignIn"]').disabled = !state.canSignIn;
  document.querySelector('[data-action="AddAccount"]').disabled = !state.canAdd;
  document.querySelector('[data-action="CancelSignIn"]').hidden = !state.canCancel;
  if (state.clearName) accountName.value = '';
  renderQuota(state.quota);
  renderUpdate(state.version, state.update);
}

for (const button of navigation) button.addEventListener('click', () => selectPage(button.dataset.page));
for (const button of modes) button.addEventListener('click', () => {
  const mode = Number(button.dataset.mode);
  showMode(mode);
  send({ action: 'pickMode', mode });
});
for (const [name, id] of Object.entries(selectIds)) {
  const select = document.getElementById(id);
  select.addEventListener('change', () => send({ action: 'pickAccount', name, value: select.value }));
}
for (const button of document.querySelectorAll('[data-action]:not([type="submit"])')) {
  button.addEventListener('click', () => send({ action: button.dataset.action }));
}
document.getElementById('account-form').addEventListener('submit', (event) => {
  event.preventDefault();
  send({ action: 'AddAccount', name: accountName.value.trim() });
});
channel?.addEventListener('message', (event) => render(event.data));
send({ action: 'ready' });
