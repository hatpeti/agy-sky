#!/usr/bin/env node
// sky-hands — control Windows apps with UI Automation + mouse/keyboard.
// No allowlist, no PowerShell screen-capture script, no ffmpeg.
//
// Usage:
//   node sky-hands.js windows
//   node sky-hands.js look [app]
//   node sky-hands.js press <number|name> [app]
//   node sky-hands.js focus <app>
//   node sky-hands.js click <x> <y> [--right] [--double]
//   node sky-hands.js move <x> <y>
//   node sky-hands.js drag <x1> <y1> <x2> <y2>
//   node sky-hands.js type "<text>"
//   node sky-hands.js keys ctrl+s | keys space | keys alt+v
//   node sky-hands.js scroll down|up [notches] [app]
//   node sky-hands.js open "<exe or app>" [args...]
//   node sky-hands.js cursor
"use strict";

const path = require("node:path");
const { spawnSync } = require("node:child_process");

const PS1 = path.join(__dirname, "sky-hands.ps1");

const VK = {
  ctrl: 0x11, control: 0x11, shift: 0x10, alt: 0x12, win: 0x5b, meta: 0x5b,
  enter: 0x0d, return: 0x0d, tab: 0x09, esc: 0x1b, escape: 0x1b, space: 0x20,
  backspace: 0x08, back: 0x08, delete: 0x2e, del: 0x2e, insert: 0x2d,
  home: 0x24, end: 0x23, pageup: 0x21, pagedown: 0x22, up: 0x26, down: 0x28,
  left: 0x25, right: 0x27, capslock: 0x14, printscreen: 0x2c, pause: 0x13,
  "-": 0xbd, "=": 0xbb, "[": 0xdb, "]": 0xdd, "\\": 0xdc, ";": 0xba, "'": 0xde,
  ",": 0xbc, ".": 0xbe, "/": 0xbf, "`": 0xc0,
};
for (let i = 1; i <= 12; i++) VK["f" + i] = 0x6f + i;
for (let i = 0; i <= 9; i++) VK[String(i)] = 0x30 + i;
for (let i = 0; i < 26; i++) VK[String.fromCharCode(97 + i)] = 0x41 + i;

function parseKeyCombo(combo) {
  const parts = combo.split("+").filter(Boolean).map((p) => p.trim().toLowerCase());
  const vks = [];
  for (const p of parts) {
    const name = p === "control" ? "ctrl" : p === "return" ? "enter" : p === "escape" ? "esc" : p;
    if (!(name in VK)) throw Error("Unknown key: " + p);
    vks.push(VK[name]);
  }
  return vks;
}

function run(req) {
  const payload = JSON.stringify({ ...req, args: req.args ? req.args.map(String) : undefined });
  const res = spawnSync(
    "powershell.exe",
    ["-NoProfile", "-NonInteractive", "-STA", "-ExecutionPolicy", "Bypass", "-File", PS1],
    { env: { ...process.env, SKY_HANDS_REQ: payload }, encoding: "utf8", windowsHide: true },
  );
  if (res.stdout) process.stdout.write(res.stdout);
  if (res.stderr) process.stderr.write(res.stderr);
  process.exit(res.status ?? 1);
}

const [, , cmd, ...rest] = process.argv;
const usage = () => {
  process.stderr.write(
    "Usage: sky-hands <windows|look|press|focus|click|move|drag|type|keys|scroll|open|cursor> [args]\n",
  );
  process.exit(2);
};
if (!cmd) usage();

try {
  switch (cmd) {
    case "windows":
      return run({ cmd });
    case "cursor":
      return run({ cmd });
    case "look":
      return run({ cmd, app: rest[0] || "" });
    case "focus":
      if (!rest[0]) usage();
      return run({ cmd, app: rest.join(" ") });
    case "press": {
      if (!rest[0]) usage();
      const isNum = /^\d+$/.test(rest[0]);
      const app = isNum ? rest[1] || "" : rest.slice(1).join(" ");
      return run({ cmd, idx: isNum ? Number(rest[0]) : 0, name: isNum ? "" : rest[0], app });
    }
    case "click": {
      if (rest.length < 2) usage();
      return run({
        cmd,
        x: Number(rest[0]),
        y: Number(rest[1]),
        right: rest.includes("--right"),
        double: rest.includes("--double"),
      });
    }
    case "move":
      if (rest.length < 2) usage();
      return run({ cmd, x: Number(rest[0]), y: Number(rest[1]) });
    case "drag":
      if (rest.length < 4) usage();
      return run({
        cmd,
        x1: Number(rest[0]), y1: Number(rest[1]),
        x2: Number(rest[2]), y2: Number(rest[3]),
      });
    case "type":
      if (!rest.length) usage();
      return run({ cmd, text: rest.join(" ") });
    case "keys":
      if (!rest[0]) usage();
      return run({ cmd, vks: parseKeyCombo(rest[0]), label: rest[0].toLowerCase() });
    case "scroll": {
      if (!rest[0]) usage();
      const dir = rest[0].toLowerCase() === "up" ? "up" : "down";
      const n = rest[1] && /^\d+$/.test(rest[1]) ? Number(rest[1]) : 3;
      const app = rest[1] && /^\d+$/.test(rest[1]) ? rest.slice(2).join(" ") : rest.slice(1).join(" ");
      return run({ cmd, dir, notches: n, app });
    }
    case "open":
      if (!rest[0]) usage();
      return run({ cmd, file: rest[0], args: rest.slice(1) });
    default:
      usage();
  }
} catch (e) {
  process.stderr.write((e && e.message ? e.message : String(e)) + "\n");
  process.exit(1);
}
