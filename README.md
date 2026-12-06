**English** | [Русский](README.ru.md)

# GPT to Antigravity

A lightweight Windows tray utility that lets you run your ChatGPT (Codex) subscription inside **Antigravity** and **Claude Desktop** while keeping standard **Antigravity (Gemini)** as the default for normal shortcuts.

Launching Antigravity from a regular desktop or Start Menu shortcut always opens the unpatched Gemini version. GPT mode is injected via process-scoped environment variables only for the window launched from this utility, and any global `AGY_LLM_GATEWAY_*` user environment variables are automatically cleared at startup, install, and profile launch.

## One-Command Install (PowerShell)

```powershell
irm https://raw.githubusercontent.com/SPIDIKSY/gpt-to-antigravity/main/bootstrap.ps1 | iex
```

What this does:
1. Downloads the latest `main` archive into `%LOCALAPPDATA%\GPT-to-Antigravity` (preserving `runtime/` and `app/profiles.json` on updates).
2. Verifies Node.js is installed and automatically installs `@cc-go-proxy/ccgp` via `npm` if missing.
3. Downloads Microsoft WebView2 runtime components into `runtime/webview2` if missing.
4. Clears global `AGY_LLM_GATEWAY_*` user environment variables.
5. Registers Windows Startup (`Startup\gpt-to-antigravity.vbs`) and a Start Menu shortcut (`GPT to Antigravity`).
6. Starts the local bridges and puts the Switcher icon in the Windows system tray.

## Prerequisites

- Windows 10 or Windows 11
- [Node.js LTS](https://nodejs.org/) (`winget install OpenJS.NodeJS.LTS`)
- Antigravity and/or Claude Desktop installed separately

## Manual / Local Install

```powershell
git clone https://github.com/SPIDIKSY/gpt-to-antigravity.git
cd gpt-to-antigravity
.\install.ps1
```

`app/profiles.json` is generated from `profiles.example.json` only if it does not already exist. You can edit it to match your local Antigravity installations and user data directories.

## How It Works

- **Antigravity tab:** Pick your Google profile, switch between **Gemini** (default Google account) and **GPT** (ChatGPT/Codex via local bridge on `127.0.0.1:18768`), view live Codex quota windows, or inspect available bridge models.
- **Claude Desktop tab:** Select a `ccgp` connection, apply and restart Claude Desktop, or open the local Gateway setup guide (`127.0.0.1:18769` + bearer key).
- **Accounts tab:** Add and sign in to ChatGPT (`codex`) accounts via `ccgp`, or create isolated Google profile directories for Antigravity.
- **Tray behavior:** Closing the window (`X`) hides it to the system tray; right-click the tray icon to open settings, check bridges, check for updates, or exit completely.

## Auto-Updates & Manual Updates

- **Background check:** On startup (throttled to once every 6 hours by `app/repo.json`), `app/check-update.ps1` compares `runtime/installed-commit.txt` against `SPIDIKSY/gpt-to-antigravity` (`main`). When a new commit is found, it downloads the update via `bootstrap.ps1` (keeping `runtime/` and `app/profiles.json`) and restarts only the tray utility.
- **Manual check:** Right-click the tray icon and choose **Проверить обновления** (Check for updates), or re-run the one-command installer.
- **Git clones:** If `.git` exists in the install folder, automatic ZIP updates are skipped—use `git pull` instead.

## Uninstall

To remove the Windows Startup entry and Start Menu shortcut while keeping your `runtime/` data and `app/profiles.json`:

```powershell
.\install.ps1 -Uninstall
```

## Security & Local Data

- Local bridges (`ccgp` on `60093`, Claude bridge on `18769`, Antigravity OpenAI bridge on `18768`) bind strictly to `127.0.0.1`.
- OAuth credentials and URL tokens are stored locally in `%APPDATA%\cc-go-proxy\creds` and `runtime/`.
- `runtime/` and `app/profiles.json` are excluded in `.gitignore`—never commit tokens or logs to Git.
