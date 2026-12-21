---
name: opensky
description: Operate, configure, and troubleshoot the OpenSky desktop assistant (voice/text desktop control). Use when the user asks to open/restart OpenSky, run an OpenSky request via CLI, switch its model or settings, check why OpenSky paused ("You took over"), or why screen capture / mouse control / app launching fails.
---

# OpenSky desktop control

OpenSky is an Electron desktop bar that controls the PC by voice or text (screenshot → model → click/type/scroll). This skill covers a typical Windows install wired to a local OpenAI-compatible router (FreeLLMAPI).

## Layout
| Path | What it is |
|---|---|
| `opensky\app\Opensky.exe` | Packaged Electron app |
| `opensky\asar_full\app\` | Extracted app source (read this to debug behavior) |
| `opensky\start-opensky.js` | Launcher: wires FreeLLMAPI as the `custom` provider and spawns `Opensky.exe` |
| `opensky\opensky-cli.js` | One-shot headless CLI bridge using the same FreeLLMAPI provider |
| `%APPDATA%\Opensky\preferences.json` | Saved settings (provider, model, language, reviewMode, …) |
| `%APPDATA%\FreeLLMAPI\freeapi.db` | FreeLLMAPI SQLite DB; `settings.unified_api_key` is the router key |

## Provider wiring (FreeLLMAPI)
- Both scripts read `unified_api_key` from `freeapi.db` at runtime and set `OPENSKY_CUSTOM_BASE_URL=http://127.0.0.1:31415/v1` + `OPENSKY_CUSTOM_API_KEY` in the child env. **Never print, echo, or write this key anywhere.**
- FreeLLMAPI must be running (`%LOCALAPPDATA%\Programs\freellmapi-desktop\FreeLLMAPI.exe`) so `127.0.0.1:31415` answers.
- Typical `preferences.json`: `provider: "custom"`, `models.custom: "<model>"`, `customBaseUrl: "http://127.0.0.1:31415/v1"`, `language: "si"`, `reviewMode: "matters"`, `voice: false`, `autoListen: false`.
- Free-tier models can return 429 once daily quota is spent. If a model fails, probe another FreeLLMAPI model with a tiny chat completion before switching `models.custom`, then restart OpenSky.

## Start / restart the desktop app
- Start as a background daemon (keeps running across tool calls):
  `node "<path>\opensky\start-opensky.js"`
- Stop: kill `Opensky` processes (`Get-Process -Name Opensky | Stop-Process`) and the daemon task.
- If the app needs to persist beyond the shell session, launch via WMI `Win32_Process.Create` (plain `Start-Process` dies with the shell).
- Edit `preferences.json` **while OpenSky is closed** (it rewrites the file on settings change). In PowerShell 5.1 write UTF-8 **without BOM**: `[IO.File]::WriteAllText($p, $json, [Text.UTF8Encoding]::new($false))`.
- `start-opensky.js --settings` opens the settings window.

## Headless CLI
```powershell
node "<path>\opensky\opensky-cli.js" --model gemini-flash-lite-latest "open notepad"
node "<path>\opensky\opensky-cli.js" --json --slow "scroll down"
echo "click the Save button" | node "<path>\opensky\opensky-cli.js"
```
- Flags: `--provider <id>` (`openrouter, vercel, custom, ollama, chatgpt`), `--model <id>`, `--json` (NDJSON events), `--slow`, `-h`.
- `opensky-cli.js` defaults to `--provider custom --model gemini-3.1-flash-lite` unless overridden; pass `--model` or set `OPENSKY_DEFAULT_MODEL` to a model that currently works.
- Progress goes to stderr; final answer on stdout. Exit 130 on cancel, 2 on usage error.
- Local built-in commands (no model call, no review): `open chrome|edge|word|excel|vscode|whatsapp|teams`, `click`, `scroll`, `press <shortcut>`, `type <text>`, plus localized forms. Workflows and numbered controls require the desktop app.

## Known limitations (do NOT try to bypass)
1. **Screen capture blocked:** on some Windows machines the PowerShell + ffmpeg screen grab in `asar_full\app\headless\capture.js` fails with `ScriptContainedMaliciousContent` → OpenSky reports `Windows security software blocked screen capture.` Without screenshots the model cannot see the screen, so vision-driven mouse control and label clicking do not work. This is a host security boundary — report it, do not attempt workarounds.
2. **Takeover guard:** `arm()` in `main.js` (and `cli.js`) polls every 45 ms (100 ms in CLI) and stops the turn with `Paused. You took over.` / `Paused · You took control` if the user types on the keyboard, or (CLI/Linux) moves the real mouse more than the pointer-mode tolerance (`standard` = 10 px on Windows). Do not send keys or move the mouse while an OpenSky request is running. The desktop app shows its own overlay pointer and only borrows the real cursor briefly for clicks.
3. **App allowlist:** `asar_full\app\windows-apps.js` only allows `chrome, edge, word, excel, vscode, whatsapp, teams`. Other apps (e.g. Aegisub) cannot be launched via OpenSky `open`; launch them directly (WMI `Win32_Process.Create`) instead.
4. **Review prompts:** `reviewMode` (`matters` | `all` | `never`) decides which clicks/opens ask for approval. CLI review uses a terminal prompt (`headless\approve.js`); in non-interactive runs sensitive steps can block.

## Useful source files (inside `asar_full\app\`)
- `main.js` — Electron main process: config, overlay, `arm()` guard, `Pointer`, IPC.
- `headless\cli.js` — headless session, providers, approval flow.
- `headless\capture.js` — screen capture via PowerShell + ffmpeg.
- `headless\runner.js`, `headless\target.js` — action execution and focus binding.
- `native.js` + `input-guard.js` — Windows input driver (`SetCursorPos`, `mouse_event`, `SendInput`, `GetAsyncKeyState`) and pointer-move thresholds.
- `pointer.js` — overlay pointer and real-cursor borrow/restore logic.
- `commands.js` — built-in command matcher and model tool schema.
- `providers.js` — provider/model defaults and key handling.

## Troubleshooting checklist
1. `Get-Process -Name Opensky, FreeLLMAPI` — is the bar and the router running?
2. Is `http://127.0.0.1:31415/v1` up? (FreeLLMAPI window running)
3. If a request returns 429/error: probe the model, switch `models.custom` in `preferences.json` (UTF-8 no BOM), restart.
4. If "Paused. You took over.": retry without touching keyboard/mouse; close other input-injecting scripts.
5. If screen capture error: report the Windows security block honestly — do not modify security tooling or bypass.
6. Never log or paste API keys; read them only from `freeapi.db` at runtime.
