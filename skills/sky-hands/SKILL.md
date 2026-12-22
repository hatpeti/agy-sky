---
name: sky-hands
description: Control any Windows app with mouse and keyboard using UI Automation + Win32 input, with a visible click-through cursor overlay (arrow, click ripples, action badges). Use when the user asks to click/type/press/drag/scroll in a desktop app, inspect an app's controls (buttons, fields, panes), drive an app like Aegisub/Notepad/Settings step by step, or wants to watch the agent's actions live on screen. No allowlist, no API key, no model needed.
---

# sky-hands — desktop control with visible hands

`sky-hands` is a small Node + PowerShell toolkit that drives Windows applications the way ITACHI's `Itachi.Hands` / `Sight` do:

- **UI Automation (UIA)** to find controls by name/index and invoke them (`look`, `press`)
- **Win32 input** (`SetCursorPos`, `mouse_event`, `keybd_event`, `SendInput`) for real mouse/keyboard actions (`click`, `move`, `drag`, `type`, `keys`, `scroll`)
- **A WPF click-through overlay** that draws a fake cursor arrow, colored click ripples and a fading action badge on top of every window so the user can watch what the agent is doing

It needs **no API key and no live vision model**. The agent sees the screen by reading the UIA tree (`look`) and, if needed, taking a single screenshot with PowerShell `System.Drawing.CopyFromScreen` (a one-off capture, not a streaming capture script).

## Files

```
skills/sky-hands/
├── SKILL.md
└── scripts/
    ├── sky-hands.js         # CLI entry point (node sky-hands.js <cmd> ...)
    ├── sky-hands.ps1        # UIA + Win32 helper (reads JSON from $env:SKY_HANDS_REQ)
    └── cursor-overlay.ps1   # transparent topmost pointer/ripple/badge overlay
```

Requires Windows PowerShell 5.1 and Node.js (any recent version). No other dependencies.

## Usage

Run from the scripts folder (or use the full path to `sky-hands.js`):

```powershell
node sky-hands.js windows                  # list visible top-level windows
node sky-hands.js focus aegisub            # bring a window to front (by app or title)
node sky-hands.js look aegisub             # list UIA controls with index + center coords
node sky-hands.js press 12 aegisub         # invoke control #12 (or press by name)
node sky-hands.js press "OK" aegisub       # press control whose name matches (must be unique)
node sky-hands.js move 700 400             # move the real cursor
node sky-hands.js click 700 400            # left click
node sky-hands.js click 700 400 --right    # right click
node sky-hands.js click 700 400 --double   # double click
node sky-hands.js drag 500 500 900 500     # press, move in steps, release
node sky-hands.js type "hello world"       # type Unicode text (SendInput)
node sky-hands.js keys ctrl+s              # key combo: ctrl/shift/alt/win + a-z/0-9/f1-f12/symbols
node sky-hands.js keys space
node sky-hands.js scroll down 3 aegisub    # wheel down 3 notches (window center)
node sky-hands.js scroll up 3 aegisub
node sky-hands.js open "notepad.exe"       # launch an exe/app
node sky-hands.js cursor                   # print cursor position
```

### `look` output

```
Window: [25848] aegisub - * raa-sanda-clean.ass - Aegisub 3.5.1  (-8,-8 1936x1176)
  1. Pane "panel"  @ (960,603) 1920x1068  aid=-31982
  9. Pane "GLCanvas"  @ (505,341) 960x540  aid=-31972
 25. Pane "0:00:00.00"  @ (1085,315) 76x23  aid=-31952
 26. Pane "0:00:46.50"  @ (1161,315) 76x23  aid=-31951
...
```

Each line is `#index. Role "Name" @ (centerX,centerY) WxH [value="..."] [state] aid=...`.
`press` accepts either the index (`press 25 app`) or a name (`press "OK" app`). Name matching is exact-first, then substring; if ambiguous it prints the matching indices and exits with code 2.

How `press` works, in order:
1. `InvokePattern` for Button/Hyperlink/SplitButton
2. `SelectionItemPattern` for TabItem/ListItem/RadioButton/DataItem
3. `TogglePattern` for CheckBox
4. fallback: a real mouse click at the control's center

## Visible pointer overlay

Every action calls `Set-Overlay` and writes `%TEMP%\sky-hands-pointer.json`. If the overlay isn't running, `Ensure-Overlay` starts `cursor-overlay.ps1` hidden via WMI (`Win32_Process.Create`) so it outlives the CLI shell, and stores its PID in `%TEMP%\sky-hands-overlay.pid`.

- White arrow cursor at the action point (hotspot = arrow tip), with drop shadow
- Click ripple (expanding, fading ring):
  - left click → red, right click → blue, double click → gold, `press` → green
- Action badge next to the cursor (`click (900,500)`, `press Pane "OK"`, `keys ctrl+p`, `type ...`) that fades after ~1.6 s
- Arrow pulses slightly on each click
- Click-through and never steals focus (`WS_EX_TRANSPARENT | WS_EX_LAYERED | WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE`, `HWND_TOPMOST`)
- Auto-exits after 300 s idle; quit early by writing `{"quit":true}` to `%TEMP%\sky-hands-pointer.json`

Disable the overlay for a run: `$env:SKY_HANDS_SHOW_POINTER = "0"`.

## Notes & quirks

- **Hidden windows:** some wxWidgets apps (Aegisub) set their main window invisible after focus changes while still running. `Find-Window` falls back to hidden windows and calls `Unhide` (`ShowWindow` 4 → 9 → 5) before `Activate` (which also attaches thread input and does `BringWindowToTop` + `SetWindowPos` + `SetForegroundWindow`).
- **Non-English text:** scripts are saved as UTF-8 **with BOM** and ASCII-only (em dashes replaced) because Windows PowerShell 5.1 mis-parses BOM-less UTF-8. `type` uses `SendInput` with `KEYEVENTF_UNICODE`, so Sinhala/Unicode works in any app.
- **`$PID` is reserved** in PowerShell — the script uses `$procId`.
- **Persistent GUI apps:** launch with WMI `Win32_Process.Create` (a plain `Start-Process` child dies when the tool shell exits), e.g.:
  ```powershell
  Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{
    CommandLine = '"E:\mkkk\Aegisub\aegisub.exe" "path\to\sub.ass"'
  }
  ```
- **JSON state files** must be written UTF-8 **without BOM**: `[IO.File]::WriteAllText($p, $json, [Text.UTF8Encoding]::new($false))`.

## Worked example — drive Aegisub

```powershell
# 1. Launch with a subtitle file (video is loaded from the script's [Aegisub Project Garbage] Video File)
# 2. Inspect
node sky-hands.js focus aegisub
node sky-hands.js look aegisub
# 3. Answer dialogs ("(Un)Load files?" -> Yes, "Set script's layout resolution?" -> OK)
node sky-hands.js press Yes aegisub
node sky-hands.js press OK aegisub
# 4. Play the video: click the video canvas to focus it, then Ctrl+P
node sky-hands.js click 985 611
node sky-hands.js keys ctrl+p
# 5. Watch the current time pane (-31977 "0:00:02.333 - 28") advance in `look` output
```

Aegisub's UIA tree is mostly `ControlType.Pane` (wxWidgets), so `sky-hands.ps1` includes `Pane` in its element filter and keeps panes whose `AutomationId` matches `^-319(3[0-9]|4[0-9]|5[0-9])$` (toolbar/time fields/SubsEditBox/grid/GLCanvas).

## Limitations

- **UIA coverage varies by app.** Win32/WPF/WinForms apps expose rich trees; wxWidgets (Aegisub) exposes panes with no names; Electron/Chromium apps need accessibility enabled. `look` may show little for games, custom-drawn canvases, or elevated apps.
- **No OCR fallback** (unlike ITACHI's `Windows.Media.Ocr`). For apps with no UIA tree, use coordinates from a one-off screenshot (`CopyFromScreen`) and `click`.
- **Cannot operate elevated (admin) windows** unless the shell is elevated (UIPI blocks input injection into higher-integrity windows).
- **No password/secure-desktop input.** `Edit` fields marked `IsPassword` are not read by `look`.
- **UAC prompts / lock screen** are outside the user desktop and cannot be automated.
- **Single monitor coordinates** use the virtual screen origin (`VirtualScreen.Left/Top`), so multi-monitor with negative coords works for the overlay, but `scroll` centers on the target window rect.
- **Does not bypass security software.** Unlike OpenSky's headless capture (blocked by AMSI `ScriptContainedMaliciousContent`), sky-hands never runs ffmpeg or a capture script — it uses UIA and Win32 input directly.
