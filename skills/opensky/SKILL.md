---
name: opensky
description: Operate, configure, and troubleshoot the OpenSky desktop assistant (voice/text desktop control), including real-time live vision models. Use when the user asks to open/restart OpenSky, run an OpenSky request via CLI, switch its model or settings, enable a live video/voice model, check why OpenSky paused ("You took over"), or why screen capture / mouse control / app launching fails.
---

# OpenSky desktop control

OpenSky is an Electron desktop bar that controls the PC by voice or text (screenshot → model → click/type/scroll). This skill covers a typical Windows install wired to a local OpenAI-compatible router (FreeLLMAPI) and/or a direct provider key, plus OpenSky's built-in **live** (real-time voice + screen) models.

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
- The `custom` provider is **request/response only** — it does not support live streaming.

## Live models (real-time video + voice)
OpenSky has built-in live providers. A live model hears the microphone and sees screen frames continuously over a WebSocket, and calls the desktop tool as it goes.

| Provider id | Model ids | Key / auth | Endpoint |
|---|---|---|---|
| `gemini` | `gemini-4-live`, `gemini-3.8-live` | Google AI key (`AIza…` or `AQ.…`) in Settings | `wss://generativelanguage.googleapis.com/ws/.../BidiGenerateContent?key=…` |
| `routerlive` | `google/gemini-3.8-live` | OpenRouter key (`sk-or-…`) | OpenRouter live WebSocket |
| `api` | `gpt-realtime-2.1`, `gpt-realtime-2.1-mini` | OpenAI key | `wss://api.openai.com/v1/realtime` |
| `minicpm` | `MiniCPM-o 4.5` | local | on-device |

How it works (source in `asar_full\app\`):
- `providers.js` — `liveModels` allowlist (`gemini`, `routerlive`); `saveConfig()` rejects unsupported models for those providers.
- `ai.js` — `isLive(connection)` and `livePair(connection)`: for the same key there is usually a live model and a non-live model. Settings → AI → **"Live conversation"** toggle switches between the pair.
- `gemini.js` — `Gemini` class + `ScreenStream`: sends a JPEG screen frame about once per second (`frameInterval = 1000`), 16 kHz PCM mic audio, handles session resumption (`sessionResumption` / `reconnect` handle), and maps the `desktop` tool call to OpenSky actions.
- `gemini-wire.js` — two protocol wires: `google()` (Google endpoint) and `router()` (OpenRouter endpoint). The Google key never goes to OpenRouter.
- `main.js` — picks the client class from `{gemini: Gemini, routerlive: Gemini, api: Live, minicpm: MiniCPM, …}`; desktop app captures the screen with Electron's `navigator.mediaDevices.getDisplayMedia` in `bar.js` (`media()`), **not** PowerShell/ffmpeg.
- `headless\cli.js` — supports only `openrouter, vercel, custom, ollama, chatgpt`; **live models run in the desktop app, not the headless CLI.**

Enable a live model (desktop app):
1. Close OpenSky. Edit `%APPDATA%\Opensky\preferences.json` (UTF-8, no BOM): set `"provider": "gemini"` (or `"routerlive"`), `"models": {"gemini": "gemini-4-live"}`, and `"voice": true` if the mic should be always available. The API key is stored encrypted in `geminiSecret`/`routerSecret` — better to enter it once in Settings → AI instead of editing JSON.
2. Start OpenSky (`node "<path>\opensky\start-opensky.js"`), open Settings → AI, verify the model shows **Live conversation** toggled on, and allow microphone access.
3. Talk: the model streams mic audio + ~1 fps screen frames and acts via the `desktop` tool. `autoListen: true` keeps listening on open.
4. To go back to a cheaper request/response model, switch **Live conversation** off (returns to the quiet pair) or set `provider` back to `custom`.

Caveats:
- Live models cost more (continuous audio + video streaming) and send voice + screen to the provider.
- Needs a working microphone and a provider key with Live API access; FreeLLMAPI (`custom`) cannot be used for live mode.
- Live streaming still uses the same takeover guard and review/approval rules as normal turns.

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
1. **Headless screen capture blocked on some PCs:** `asar_full\app\headless\capture.js` (used by the CLI) captures via PowerShell + ffmpeg; on machines with strict PowerShell/AMSI policy it fails with `ScriptContainedMaliciousContent` → `Windows security software blocked screen capture.` The desktop app uses Electron `getDisplayMedia` (`bar.js`) instead, which is a different path — test the desktop app separately before assuming capture is blocked everywhere. This is a host security boundary — report it, do not attempt workarounds.
2. **Takeover guard:** `arm()` in `main.js` (and `cli.js`) polls every 45 ms (100 ms in CLI) and stops the turn with `Paused. You took over.` / `Paused · You took control` if the user types on the keyboard, or (CLI/Linux) moves the real mouse more than the pointer-mode tolerance (`standard` = 10 px on Windows). Do not send keys or move the mouse while an OpenSky request is running. The desktop app shows its own overlay pointer and only borrows the real cursor briefly for clicks.
3. **App allowlist:** `asar_full\app\windows-apps.js` only allows `chrome, edge, word, excel, vscode, whatsapp, teams`. Other apps (e.g. Aegisub) cannot be launched via OpenSky `open`; launch them directly (WMI `Win32_Process.Create`) instead.
4. **Review prompts:** `reviewMode` (`matters` | `all` | `never`) decides which clicks/opens ask for approval. CLI review uses a terminal prompt (`headless\approve.js`); in non-interactive runs sensitive steps can block.

## Useful source files (inside `asar_full\app\`)
- `main.js` — Electron main process: config, overlay, `arm()` guard, `Pointer`, client selection, IPC.
- `ai.js` — service list, `isLive()`, `livePair()` (live ↔ quiet model toggle).
- `providers.js` — provider/model defaults, `liveModels` allowlist, key handling.
- `gemini.js` + `gemini-wire.js` — Gemini Live client, `ScreenStream`, Google/OpenRouter wires.
- `realtime.js` — OpenAI Realtime (`api`) live client.
- `settings.js` — Settings UI sections, Live conversation toggle, model picker.
- `headless\cli.js` — headless session, providers, approval flow (no live models).
- `headless\capture.js` — CLI screen capture via PowerShell + ffmpeg.
- `headless\runner.js`, `headless\target.js` — action execution and focus binding.
- `native.js` + `input-guard.js` — Windows input driver (`SetCursorPos`, `mouse_event`, `SendInput`, `GetAsyncKeyState`) and pointer-move thresholds.
- `pointer.js` — overlay pointer and real-cursor borrow/restore logic.
- `commands.js` — built-in command matcher and model tool schema.
- `bar.js` — renderer UI, `getDisplayMedia` desktop capture, mic capture.

## Troubleshooting checklist
1. `Get-Process -Name Opensky, FreeLLMAPI` — is the bar and the router running?
2. Is `http://127.0.0.1:31415/v1` up? (FreeLLMAPI window running)
3. If a request returns 429/error: probe the model, switch `models.custom` in `preferences.json` (UTF-8 no BOM), restart.
4. If "Paused. You took over.": retry without touching keyboard/mouse; close other input-injecting scripts.
5. If live model fails: confirm provider is `gemini`/`routerlive`/`api`, model is in `liveModels`/supported list, key has Live API access, and mic permission is granted.
6. If screen capture error in CLI: report the Windows security block honestly — do not modify security tooling or bypass. For vision-driven tasks try the desktop app's `getDisplayMedia` path instead.
7. Never log or paste API keys; read them only from `freeapi.db` at runtime.
