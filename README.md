# agy-sky

Antigravity skills for **desktop control on Windows**: OpenSky (voice/text assistant + live vision models) and sky-hands (UI Automation + real mouse/keyboard with a visible pointer overlay).

## What's inside

```
agy-sky/
├── plugin.json                 # Antigravity plugin manifest
├── skills/
│   ├── opensky/
│   │   └── SKILL.md            # OpenSky operations & troubleshooting skill
│   └── sky-hands/
│       ├── SKILL.md            # Desktop control via UIA + Win32 input
│       └── scripts/
│           ├── sky-hands.js        # CLI
│           ├── sky-hands.ps1       # UIA + Win32 helper
│           └── cursor-overlay.ps1  # click-through cursor / ripple / badge overlay
├── README.md
└── LICENSE
```

## sky-hands

Control any Windows app with mouse & keyboard, with a live click-through overlay showing the cursor arrow, click ripples and an action badge.

```powershell
node skills/sky-hands/scripts/sky-hands.js windows
node skills/sky-hands/scripts/sky-hands.js look aegisub
node skills/sky-hands/scripts/sky-hands.js focus aegisub
node skills/sky-hands/scripts/sky-hands.js press 12 aegisub
node skills/sky-hands/scripts/sky-hands.js click 700 400
node skills/sky-hands/scripts/sky-hands.js type "hello"
node skills/sky-hands/scripts/sky-hands.js keys ctrl+p
```

- **No allowlist, no API key, no model** — UI Automation + Win32 `SendInput`/`mouse_event`/`keybd_event`
- `look` prints a numbered control list with center coordinates; `press` invokes by UIA pattern first, then falls back to a real click
- Overlay auto-starts on first action (WMI-spawned so it persists), auto-exits after 300 s idle
- See [`skills/sky-hands/SKILL.md`](skills/sky-hands/SKILL.md) for the full command reference, Aegisub example, and limitations

## OpenSky skill

Covers OpenSky's layout, FreeLLMAPI provider wiring, **live models** (Gemini Live / OpenRouter live / OpenAI Realtime / MiniCPM), start/stop, headless CLI, known limitations (screen-capture block, takeover guard, app allowlist, review modes) and troubleshooting. See [`skills/opensky/SKILL.md`](skills/opensky/SKILL.md).

## Install (Antigravity)

Copy a skill folder into your Antigravity skills directory:

```
<project>/.agents/skills/sky-hands/SKILL.md
<project>/.agents/skills/opensky/SKILL.md
```

or install the whole plugin (contains `plugin.json` + `skills/`) into your plugins folder.

## Notes

- Never commit or paste API keys. The OpenSky skill instructs agents to read FreeLLMAPI's unified key from `freeapi.db` at runtime only.
- Host security blocks (such as blocked screen capture) are documented as limitations, not bypassed.

## License

MIT © hatpeti
