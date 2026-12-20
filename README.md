![Groq STT Cover Banner](assets/cover.png)

# Groq STT — Simple User Guide

> **Press a key or say `"start typing"`, talk naturally in any language, and clean English text appears right where your cursor is.**

*(Looking for the full technical architecture, API stack, and engineering notes? See [`ENGINEERING_WORKFLOW.md`](ENGINEERING_WORKFLOW.md).)*

---

## What It Can Do

- **Speak in 99 languages** — including **English, Tamil, Telugu**, and more. It automatically detects your language and writes clean **English** text.
- **Two ways to talk** — press your hotkey (like `F5` or `Alt+Space`), **or** turn on the hands-free voice trigger and just say **`"start typing"`**.
- **See your mic working live** — a small dark floating pill shows a timer and 5 moving voice bars that light up red when it hears you.
- **Safe clipboard paste** — it pastes your text where you are typing and puts back whatever you had copied before.
- **Optional AI polish** — your exact spoken words are **always pasted first**. For longer or messy sentences, a small corner popup offers a cleaner rewrite you can insert with one click.
- **Voice Snippets** — say a short phrase like `"my calendar"` or `"my signature"` to instantly expand links, emails, addresses, or multi-line templates locally (zero extra API calls).
- **Never stops working** — if Groq's free daily limit runs out, it can automatically switch to **Local Whisper** running on your own PC's graphics card (free and unlimited).
- **Remembers everything** — your settings, last 10 transcripts, last 5 cleanups, and daily usage counts stay saved locally on your PC, even after restarts.

---

## How It Works

![Groq STT How It Works](assets/flow.jpg)

1. **Speak** — Press your hotkey or say `"start typing"`. The floating pill lights up with live voice bars.
2. **Transcribe** — Your voice is converted into clear English text (fast cloud Groq first, or Local Whisper on your PC if Groq's limit is reached).
3. **Paste & Clean** — Your text is pasted right away. If it's long or has filler words like `"um"`, a small popup offers a polished version.

---

## Start in 3 Easy Steps

1. **Run `dist\groq_stt.exe`** — no installation needed! On first launch, it automatically creates its own `config.ini`, `.env`, and `tmp\` folder.
2. **Add your free Groq key:**
   - Get a free key from **[console.groq.com/keys](https://console.groq.com/keys)**.
   - Right-click the tray icon (near your Windows clock) → **Settings… → Audio & Wake → Edit .env**.
   - Paste your key after `GROQ_API_KEY=`, save, and reload.
3. **Start talking** — press your hotkey once to start, speak normally, and press it again to stop. Your text appears automatically!

> **Tip:** To launch automatically with Windows, press `Win+R`, type `shell:startup`, and place a shortcut to `groq_stt.exe` inside.

---

## Everyday Controls

| What you want to do | How to do it |
| :--- | :--- |
| **Start / stop talking** | Press your hotkey (default `Alt+Space` — changeable in **Settings…**) |
| **Cancel while recording** | Press `Esc` |
| **Hands-free talk** *(optional)* | Say **`"start typing"`** → speak → pause to auto-stop |
| **Pause mic during calls** | Right-click tray icon → **Pause Wake Word** |
| **See last 5 cleanups** | Double-press your hotkey quickly while idle |
| **Copy an older transcript** | Right-click tray icon → **Recent History** |
| **Manage voice snippets** | Right-click tray icon → **Voice Snippets…** |
| **Move the floating pill** | Click and drag it anywhere *(it remembers the spot)* |

---

## The 5 Settings Tabs (`Tray → Settings…`)

No need to edit any config files — everything lives in one clean window:

- **General** — Change your hotkey, auto-paste, clipboard restore, pill transparency, and **9-swatch accent color**.
- **Models** — Pick the cloud AI models and customize the Translation or Cleanup instructions.
- **Audio & Wake** — Manage your API key, turn `"start typing"` on/off *(ON by default)*, pick **3-level mic sensitivity** (`High` / `Medium` / `Low`), and click **`i`** info buttons for help.
- **Local Whisper** — Switch between `auto`, `groq`, or `local`, and start/stop Local Whisper while seeing live RAM & GPU usage.
- **Snippets** — Create and manage local text replacements (`Anywhere` or `Exact clip only`). Right-click a row to Edit, Enable/Disable, Duplicate, or Delete; double-click to edit in a separate window. Saved atomically in `tmp\snippets.txt` (with automatic `tmp\snippets.txt.bak` backup), and skips AI cleanup whenever a snippet matches so URLs and signatures stay verbatim.

---

## Reading the Tray Icon Hover Status

Hover your mouse over the tray icon near your clock to see a quick summary:

```text
Groq STT  ·  F5 (auto)
Groq: Live
Voice trigger: "start typing"
Whisper: 436 MB RAM · GPU 2.8/4.0 GB (9%)
```

- **`Groq: Live`** — Cloud transcription is ready to use.
- **`Groq: Busy (retry in 0:42)`** — Short per-minute pause; ready again in seconds.
- **`Groq: Limit reached (back 12:08:58 AM)`** — Longer pause; in `auto` mode, Local Whisper takes over automatically.

---

## Free Limits (Plain English)

On Groq's free plan:
- **100 requests per day** for `whisper-large-v3-turbo`
- **100 requests per day** for `whisper-large-v3`
- **100 requests per day** for the **cleanup** AI model *(its own separate limit — it does not reduce your speech limit)*
- Limits reset daily at **`00:00 UTC` (`5:30 AM IST`)**.
- Check your live counts anytime under **Tray → Groq Quota (00:00 UTC)**.
- When a model reaches **90 / 100** used, the floating pill warns you with the remaining count (`10 left` → `1 left`).

Want unlimited offline backup on your own PC? Follow the 3-step guide in **[`LOCAL_WHISPER_SETUP.md`](LOCAL_WHISPER_SETUP.md)**.

---

## Quick Fixes (FAQ)

- **"GROQ_API_KEY missing":** Right-click tray → **Settings… → Audio & Wake → Edit .env**, paste your key, save, and reload.
- **Build it yourself:** Run `.\build.ps1` anytime to validate and rebuild `dist\groq_stt.exe`.
- **Voice trigger stops too early / dogs barking outside:** Open **Settings… → Audio & Wake** and switch **Mic sensitivity** to **`High (quiet)`** (soft voice), **`Medium`** (normal), or **`Low (noisy)`** (dogs/traffic). Short spikes under `~200 ms` are ignored automatically.
- **Cleanup popup didn't appear:** It only pops up for longer sentences (12+ words), fillers like `"um"` / `"uh"`, or translated speech. Double-press your hotkey while idle to reopen the last 5.
- **No sound / empty recording:** Check Windows **Settings → Privacy & security → Microphone** and make sure your correct mic is selected.
- **PC running low on GPU memory:** Click **Tray → Stop Local Whisper (Free VRAM)** anytime you're not using offline mode.
