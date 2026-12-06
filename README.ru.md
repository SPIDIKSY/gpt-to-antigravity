<div align="center">

<img src="assets/banner.svg" alt="GPT to Antigravity — Переключатель для Windows" width="100%">

<br><br>

# GPT to Antigravity

**Запуск подписки ChatGPT (Codex) в Google Antigravity и Claude Desktop — одной командой.**

*Обычный Antigravity (Gemini) всегда остаётся системой по умолчанию. Режим GPT передаётся только конкретному окну из Switcher без загрязнения глобальных переменных Windows.*

[English](README.md) · **Русский**

<br>

[![Release](https://img.shields.io/github/v/release/SPIDIKSY/gpt-to-antigravity?style=for-the-badge&color=6366f1)](https://github.com/SPIDIKSY/gpt-to-antigravity/releases/latest)
[![Platform](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?style=for-the-badge&logo=windows&logoColor=white)](https://github.com/SPIDIKSY/gpt-to-antigravity)
[![Clients](https://img.shields.io/badge/Antigravity%20%26%20Claude-Desktop-10b981?style=for-the-badge)](https://github.com/SPIDIKSY/gpt-to-antigravity)
[![License](https://img.shields.io/badge/MIT-License-f59e0b?style=for-the-badge)](LICENSE)

[![Telegram](https://img.shields.io/badge/Telegram-Support%20%26%20Bugs-26A5E4?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/spididyanty)
[![Donate](https://img.shields.io/badge/Support-Donate-8b5cf6?style=for-the-badge&logo=heart&logoColor=white)](#support)

</div>

---

## Установка одной командой (PowerShell)

```powershell
irm https://raw.githubusercontent.com/SPIDIKSY/gpt-to-antigravity/main/bootstrap.ps1 | iex
```

**Интерактивное меню в консоли (PowerShell):**
При обычном запуске `bootstrap.ps1` открывает консольное меню управления, где можно сразу настроить нужные параметры:
- `[1]` Установить / переустановить
- `[2]` Проверить и установить обновление с GitHub Releases
- `[3]` Включить или отключить автообновление (`ВКЛ` / `ВЫКЛ`, сохраняется в `runtime/settings.json`)
- `[4]` Включить или отключить автозапуск Windows (`ВКЛ` / `ВЫКЛ`)
- `[5]` Удалить автозапуск и ярлык (сохраняя `runtime/` и `app/profiles.json`)

Для тихой установки без меню используйте `$env:SWITCHER_NONINTERACTIVE = '1'` (или флаги `-Install`, `-Update`, `-Uninstall`, `-NoLaunch`).

---

## Возможности

| Раздел | Описание |
| :--- | :--- |
| **Базовый Gemini по умолчанию** | Запуск Antigravity с обычных ярлыков всегда открывает стандартный Gemini. Глобальные `AGY_LLM_GATEWAY_*` очищаются при установке, старте и запуске профиля. |
| **Режим GPT в Antigravity** | Переключение на любой сохранённый аккаунт ChatGPT (`codex`) в 1 клик. Переменные моста передаются только запускаемому окну. |
| **Лимиты Codex** | Показывает текущие окна лимитов и время их сброса для выбранного аккаунта ChatGPT. |
| **Мост Claude Desktop** | Выбор подключения `ccgp`, перезапуск Claude Desktop и готовая инструкция по локальному Gateway (`127.0.0.1:18769` + bearer-ключ). |
| **Аккаунты ChatGPT (Codex)** | Подключение и переключение аккаунтов ChatGPT через `ccgp`; используется один стандартный профиль Antigravity (без мультиаккаунтов Google). |
| **Автообновление по релизам** | Проверяет GitHub Releases в фоне каждые 6 часов, обновляет код без потери `runtime/` и перезапускает только трей. |

---

## Как работают релизы и автообновление

- **Обновление через релизы:** при запуске (не чаще 1 раза в 6 часов, настраивается в `app/repo.json`) скрипт `app/check-update.ps1` сверяет `runtime/installed-version.txt` с последним тегом GitHub Release (`releases/latest`), а если релизов ещё нет — с веткой `main`.
- **Без потери данных:** при выходе новой версии `bootstrap.ps1` обновляет только файлы программы, сохраняя `runtime/` (токены, профили, WebView2, логи) и `app/profiles.json`, после чего перезапускает только утилиту в трее — открытые окна IDE не закрываются.
- **Ручная проверка и отключение:** нажмите правой кнопкой по значку в трее → **Проверить обновления** или переключите **Автообновление: вкл/выкл**; также можно в любой момент открыть консольное меню командой выше.
- **В Git-клонах:** если в папке есть `.git`, автообновление архивом отключается — обновляйте репозиторий через `git pull`.
- **Для автора репозитория:** достаточно запушить тег вида `v*` (например, `git tag v1.0.1; git push origin v1.0.1`) — GitHub Actions ([release.yml](.github/workflows/release.yml)) сам соберёт и опубликует новый релиз.

---

## Удаление автозапуска

Удалить автозапуск и ярлык из меню «Пуск», сохранив `runtime/` и `app/profiles.json`:

```powershell
.\install.ps1 -Uninstall
```

---

<details>
<summary><b>Требования, установка из Git и команды package.json</b></summary>
<br>

**Требования:**
- Windows 10 или Windows 11
- [Node.js LTS](https://nodejs.org/) (`winget install OpenJS.NodeJS.LTS`)
- Отдельно установленные Antigravity и/или Claude Desktop

**Ручная установка из Git:**
```powershell
git clone https://github.com/SPIDIKSY/gpt-to-antigravity.git
cd gpt-to-antigravity
npm run install:app
```

Команды в `package.json`:
- `npm run install:app` — установка зависимостей, WebView2, автозапуска и старт Switcher
- `npm run uninstall:app` — удаление автозапуска и ярлыка
- `npm start` — запуск утилиты в трее
- `npm run check` — проверка вкладок, режимов и профиля
- `npm run check-update` — проверка наличия нового релиза на GitHub

Файл `app/profiles.json` создаётся из `profiles.example.json` только при отсутствии и исключён из Git.

</details>

<details>
<summary><b>Архитектура, порты и безопасность</b></summary>
<br>

- `ccgp` работает на `127.0.0.1:60093`
- Мост Antigravity (`app/bridges/agy-openai-bridge.cjs`) работает на `127.0.0.1:18768`
- Мост Claude Desktop (`app/bridges/claude-gateway-bridge.cjs`) работает на `127.0.0.1:18769`
- Все мосты слушают только `127.0.0.1`. OAuth-токены и ключи хранятся локально в `%APPDATA%\cc-go-proxy\creds` и `runtime/`.

</details>

<details>
<summary><b>Частые вопросы (FAQ)</b></summary>
<br>

- **Почему раньше обычный ярлык Antigravity запускался с GPT?** Старые версии записывали `AGY_LLM_GATEWAY_URL` в глобальные переменные пользователя Windows. Теперь приложение автоматически очищает их, чтобы с ярлыка всегда открывался обычный Gemini.
- **Пропадут ли аккаунты или `profiles.json` при обновлении?** Нет — папка `runtime/` и существующий `app/profiles.json` не перезаписываются.
- **Закрытие окна (`X`) отключает мосты?** Нет, окно прячется в трей. Для полного выхода выберите **Закрыть Switcher** в меню значка.

</details>

---

<a id="support"></a>
## Поддержать проект

<div align="center">

[![Tribute Telegram](https://img.shields.io/badge/Tribute-Telegram-229ED9?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/tribute/app?startapp=dVri)
[![Tribute Browser](https://img.shields.io/badge/Tribute-Browser-10b981?style=for-the-badge&logo=heart&logoColor=white)](https://web.tribute.tg/d/Vri)
[![daLink](https://img.shields.io/badge/daLink-Support-8b5cf6?style=for-the-badge&logo=heart&logoColor=white)](https://dalink.to/spidiksy)

<br>

<a href="https://dalink.to/spidiksy">
  <img src="assets/donate-qr.png" alt="Support on daLink QR Code" width="220">
</a>

</div>
