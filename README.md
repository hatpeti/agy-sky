# agy-sky

An [Antigravity](https://antigravity.google) skill/plugin for operating, configuring, and troubleshooting the **OpenSky** desktop assistant on Windows.

## What's inside

```
agy-sky/
├── plugin.json              # Antigravity plugin manifest
├── skills/
│   └── opensky/
│       └── SKILL.md         # OpenSky operations & troubleshooting skill
├── README.md
└── LICENSE
```

## What the skill covers

- **Layout** — where OpenSky, its extracted source, launcher, CLI bridge, `preferences.json`, and FreeLLMAPI's `freeapi.db` live.
- **Provider wiring** — using a local OpenAI-compatible router (FreeLLMAPI on `http://127.0.0.1:31415/v1`) without ever exposing the key.
- **Live models (real-time video + voice)** — OpenSky's built-in live providers (`gemini` → `gemini-4-live` / `gemini-3.8-live`, `routerlive` → `google/gemini-3.8-live`, `api` → `gpt-realtime-2.1`), the **Live conversation** toggle, how screen frames + mic audio stream over WebSocket, and how to enable/disable it.
- **Start / restart / stop** — background daemon, WMI `Win32_Process.Create` persistence, safe UTF-8 (no BOM) settings edits.
- **Headless CLI** — flags (`--provider`, `--model`, `--json`, `--slow`), built-in commands, default model behavior.
- **Known limitations** — Windows screen-capture block (`ScriptContainedMaliciousContent`), the `Paused. You took over.` input guard, app allowlist, and review modes.
- **Troubleshooting checklist** and a map of the key OpenSky source files.

## Install (Antigravity)

Copy the `skills/opensky` folder into your Antigravity skills directory:

```
<project>/.agents/skills/opensky/SKILL.md
```

or install the whole plugin (contains `plugin.json` + `skills/opensky/SKILL.md`) into your plugins folder.

## Notes

- Never commit or paste API keys. The skill instructs agents to read FreeLLMAPI's unified key from `freeapi.db` at runtime only.
- Host security blocks (such as blocked screen capture) are documented as limitations, not bypassed.

## License

MIT © hatpeti
