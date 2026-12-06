<div align="center">

<img src="assets/banner.svg" alt="GPT to Antigravity — Windows Tray Switcher" width="100%">

<br><br>

# GPT to Antigravity

**Run your ChatGPT (Codex) subscription inside Google Antigravity and Claude Desktop — in one command.**

*Native Antigravity (Gemini) always stays your system default. GPT mode runs strictly per launched window with zero global environment pollution.*

**English** · [Русский](README.ru.md)

<br>

[![Release](https://img.shields.io/github/v/release/SPIDIKSY/gpt-to-antigravity?style=for-the-badge&color=6366f1)](https://github.com/SPIDIKSY/gpt-to-antigravity/releases/latest)
[![Platform](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D6?style=for-the-badge&logo=windows&logoColor=white)](https://github.com/SPIDIKSY/gpt-to-antigravity)
[![Clients](https://img.shields.io/badge/Antigravity%20%26%20Claude-Desktop-10b981?style=for-the-badge)](https://github.com/SPIDIKSY/gpt-to-antigravity)
[![License](https://img.shields.io/badge/MIT-License-f59e0b?style=for-the-badge)](LICENSE)

[![Telegram](https://img.shields.io/badge/Telegram-Support%20%26%20Bugs-26A5E4?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/spididyanty)
[![Donate](https://img.shields.io/badge/Support-Donate-8b5cf6?style=for-the-badge&logo=heart&logoColor=white)](#support)

</div>

---

## One-Command Install (PowerShell)

```powershell
irm https://raw.githubusercontent.com/SPIDIKSY/gpt-to-antigravity/main/bootstrap.ps1 | iex
```

**Interactive Console Menu (PowerShell):**
When run interactively, `bootstrap.ps1` opens a console menu where you can configure everything before or after installation:
- `[1]` Install / reinstall
- `[2]` Check & install update from GitHub Releases
- `[3]` Toggle auto-update (`ON` / `OFF`, saved in `runtime/settings.json`)
- `[4]` Toggle Windows autostart (`ON` / `OFF`)
- `[5]` Uninstall autostart & shortcut (preserving `runtime/` and `app/profiles.json`)

For non-interactive / scripted installs, set `$env:SWITCHER_NONINTERACTIVE = '1'` (or pass `-Install`, `-Update`, `-Uninstall`, `-NoLaunch`).

---

## Features & Overview

| Area | Details |
| :--- | :--- |
| **Native Gemini Baseline** | Opening Antigravity from regular shortcuts always launches standard Gemini. Global `AGY_LLM_GATEWAY_*` vars are cleaned on install, startup, and launch. |
| **Antigravity GPT Mode** | Switch to any saved ChatGPT (`codex`) account in 1 click. Gateway variables are injected only into that launched Antigravity process. |
| **Codex Quota Monitor** | Displays live primary and secondary rate-limit windows and reset times for the selected ChatGPT account. |
| **Claude Desktop Gateway** | Select a `ccgp` connection, apply, and restart Claude Desktop, or view the local Gateway URL (`127.0.0.1:18769`) and bearer key. |
| **ChatGPT (Codex) Accounts** | Add and manage ChatGPT OAuth connections via `ccgp`; uses your single standard Antigravity profile (no Google multi-accounting). |
| **Release Auto-Updates** | Checks GitHub Releases in the background every 6 hours, updates cleanly while keeping `runtime/`, and restarts only the tray app. |

---

## How Releases & Auto-Updates Work

- **Release-first updates:** On startup (throttled to once every 6 hours by `app/repo.json`), `app/check-update.ps1` compares `runtime/installed-version.txt` against the latest GitHub Release tag (`releases/latest`), falling back to `main` if no release exists.
- **Zero data loss:** When a new release is published, `bootstrap.ps1` updates only application files, preserves `runtime/` (tokens, profiles, WebView2, logs) and `app/profiles.json`, and restarts only the tray utility—never closing your running IDE windows.
- **Manual check & toggle:** Right-click the tray icon to check for updates (**Проверить обновления**) or toggle **Автообновление: вкл/выкл** anytime, or re-run the 1-line console manager.
- **Git clones:** If `.git` is present in the folder, automatic archive updates are skipped so your local repository is never overwritten—use `git pull` instead.
- **For maintainers:** Pushing any `v*` tag (for example `git tag v1.0.1; git push origin v1.0.1`) triggers [release.yml](.github/workflows/release.yml) to publish a new GitHub Release automatically.

---

## Uninstall

Remove the Windows Startup entry and Start Menu shortcut while keeping `runtime/` and `app/profiles.json`:

```powershell
.\install.ps1 -Uninstall
```

---

<details>
<summary><b>Prerequisites, Manual Git Install & npm Scripts</b></summary>
<br>

**Prerequisites:**
- Windows 10 or Windows 11
- [Node.js LTS](https://nodejs.org/) (`winget install OpenJS.NodeJS.LTS`)
- Antigravity and/or Claude Desktop installed separately

**Manual Install from Git:**
```powershell
git clone https://github.com/SPIDIKSY/gpt-to-antigravity.git
cd gpt-to-antigravity
npm run install:app
```

Available scripts in `package.json`:
- `npm run install:app` — install dependencies, WebView2, autostart, and launch Switcher
- `npm run uninstall:app` — remove autostart and Start Menu shortcut
- `npm start` — start the tray utility
- `npm run check` — verify WPF tabs, modes, and profile config
- `npm run check-update` — check whether a newer GitHub Release is available

`app/profiles.json` is created from `profiles.example.json` only if missing and is ignored by Git.

</details>

<details>
<summary><b>Architecture, Local Ports & Security</b></summary>
<br>

- `ccgp` listens on `127.0.0.1:60093`
- Antigravity OpenAI-to-Anthropic bridge (`app/bridges/agy-openai-bridge.cjs`) listens on `127.0.0.1:18768`
- Claude Desktop Gateway bridge (`app/bridges/claude-gateway-bridge.cjs`) listens on `127.0.0.1:18769`
- All bridges bind strictly to `127.0.0.1`. OAuth credentials stay locally in `%APPDATA%\cc-go-proxy\creds` and `runtime/`.

</details>

<details>
<summary><b>FAQ</b></summary>
<br>

- **Why did my Antigravity shortcut open GPT mode before?** Previous tools wrote `AGY_LLM_GATEWAY_URL` into Windows user environment variables. This app clears those global variables automatically so normal shortcuts always open plain Gemini.
- **Will updating overwrite my accounts or `profiles.json`?** No — `runtime/` and existing `app/profiles.json` are always preserved.
- **Does closing the window (`X`) stop the bridges?** No, it minimizes Switcher to the system tray. Use the tray menu **Закрыть Switcher** to exit completely.

</details>

---

<a id="support"></a>
## Support the Project

<div align="center">

[![Tribute Telegram](https://img.shields.io/badge/Tribute-Telegram-229ED9?style=for-the-badge&logo=telegram&logoColor=white)](https://t.me/tribute/app?startapp=dVri)
[![Tribute Browser](https://img.shields.io/badge/Tribute-Browser-10b981?style=for-the-badge&logo=heart&logoColor=white)](https://web.tribute.tg/d/Vri)
[![daLink](https://img.shields.io/badge/daLink-Support-8b5cf6?style=for-the-badge&logo=heart&logoColor=white)](https://dalink.to/spidiksy)

<br>

<a href="https://dalink.to/spidiksy">
  <img src="assets/donate-qr.png" alt="Support on daLink QR Code" width="220">
</a>

</div>
