![Groq STT Cover Banner](assets/cover.png)

# Groq Speech-to-Text Bot — Engineering Workflow & Reference

> **New here or want a simple user guide?** Read **[`README.md`](README.md)** first for the plain-English overview and quick start.

A fast, lightweight Windows voice-to-text tool built with **AutoHotkey v2**, the **[Groq Speech-to-Text API](https://console.groq.com/docs/speech-to-text)**, and optional local **[`whisper.cpp`](https://github.com/ggml-org/whisper.cpp)** GPU fallback.

Speak in **any of 99 supported languages** (e.g. **English, Tamil, Telugu**, Hindi, Spanish, and more) — the bot auto-detects your language, translates non-English speech to clear English, and pastes it directly where your cursor is.

---

## Key Features

- **Shareable standalone `.exe`:** Run [`dist/groq_stt.exe`](dist/groq_stt.exe) (~1.15 MB) on any Windows 10/11 PC with no installs required. On first launch in an empty folder, it automatically creates `config.ini`, `.env`, and `tmp\`. Rebuild anytime with `.\build.ps1`.
- **Instant hotkey dictation:** Press your hotkey (default `Alt+Space`, configurable to `F5`, `F9`, etc.) to start and stop recording. Press `Esc` to cancel anytime.
- **Smart 3-tier STT fallback (`Provider=auto`):**
  1. **Groq `whisper-large-v3-turbo`** — fastest cloud transcription (~0.3 s).
  2. **Groq `whisper-large-v3`** — used automatically when any non-English language (e.g. Tamil, Telugu, Hindi, or other non-Latin script) is detected, or if `turbo` hits a limit.
  3. **Local `whisper.cpp` (CUDA GPU)** — unlimited offline fallback (`ggml-large-v3-q5_0.bin`) whenever Groq hits `429` rate limits or when you choose **`local`** mode.
- **Hands-free voice trigger *(opt-in)*:** Say **`"start typing"`** (customizable) using Windows' built-in offline **SAPI** engine — `$0` cost, zero cloud usage while idle, and automatic stop when you finish speaking.
- **Live 5-bar voice visualizer:** Compact equalizer bars appear inside the right edge of the floating pill while recording/listening (dim when quiet, bright red when your voice is heard) and hide automatically when idle.
- **Always-paste-raw-first + Smart Cleanup popup:**
  - Your exact spoken text is **always pasted immediately** while preserving your previous clipboard.
  - For longer, translated, or filler-heavy clips, an optional chat model (`openai/gpt-oss-20b` / `qwen/qwen3.8-27b`) opens a small bottom-right popup (doesn't steal keyboard focus) with **Insert**, **Copy**, and **Dismiss** plus a 12 s countdown.
  - Double-press your main hotkey while idle to open/close the **Last 5 Cleanups**.
- **Full 4-tab Settings GUI (`620 × 640`, Dark/Light + Dynamic Accent):** Configure **every** day-to-day option from **Tray → Settings…** — includes a **9-swatch dynamic accent color picker** (wired live across tabs, buttons, popups, and overlay), **dark-mode `i` info popups** for all wake-word settings, and a **3-level mic sensitivity preset** (`High=145`, `Medium=260`, `Low=500`) with short noise-spike rejection (`~200 ms`).
- **Native Dark/Light tray menu:** Automatically matches Windows theme via `uxtheme.dll` ordinals `#135`/`#136`.
- **Safe WAV gain normalization:** `NormalizeWavInPlace()` boosts quiet 16-bit PCM recordings toward `67%` peak (max `12×`, zero clipping) before sending to Groq or Local Whisper.
- **Live Local Whisper status & VRAM control:** See live **RAM**, **GPU VRAM**, and **GPU load %** directly inside **Settings → Local Whisper**, with a one-click **Start Local Whisper** / **Stop Local Whisper** button.
- **Clear, beginner-friendly Tray hover tooltip:**
  ```text
  Groq STT  ·  F5 (auto)
  Groq: Live
  Voice trigger: "start typing"
  Whisper: 436 MB RAM · GPU 2.8/4.0 GB (9%)
  ```
  Automatically switches to **`Groq: Busy (retry in 0:42)`** for short pauses (`≤ 90 s`) or **`Groq: Limit reached (back 12:08:58 AM)`** for longer pauses.
- **Per-model quota tracking (read-only info):** **Tray → Groq Quota (00:00 UTC)** shows daily usage for `turbo`, `v3`, and `cleanup` separately — auto-resets daily at **`00:00 UTC` (`5:30 AM IST`)**. When an STT model hits **`90 / 100` used**, an amber pill counts down the remaining `10 → 1 left` along with the rolling per-minute (`X/10`) reset timer.
- **100% local persistence:** History, cleanups, quota counts, cooldown timers, and overlay position are saved locally in `tmp\` / `config.ini` and survive reloads and PC restarts.

---

## Quick Start (3 Steps)

### Option A — Use the standalone `.exe` *(easiest)*
1. Run [`dist/groq_stt.exe`](dist/groq_stt.exe). It automatically creates `config.ini`, `.env`, and `tmp\`.
2. Right-click the tray icon → **Settings… → Audio & Wake → Edit .env**.
3. Paste your free Groq API key (from [console.groq.com/keys](https://console.groq.com/keys)), save, and restart/reload:
   ```env
   GROQ_API_KEY=gsk_your_api_key_here
   ```

### Option B — Run from source (`groq_stt.ahk`)
1. Install **[AutoHotkey v2](https://www.autohotkey.com/)**.
2. Put your `GROQ_API_KEY=...` in `.env` beside `groq_stt.ahk`.
3. Double-click [`groq_stt.ahk`](groq_stt.ahk).

> **Auto-start with Windows:** Press `Win+R`, type `shell:startup`, and drop a shortcut to `groq_stt.exe` (or `groq_stt.ahk`) inside.

> **Optional offline GPU fallback:** Follow the 3-step guide in **[`LOCAL_WHISPER_SETUP.md`](LOCAL_WHISPER_SETUP.md)** to add `whisper.cpp` CUDA (`ggml-large-v3-q5_0.bin`).

---

## How It Works (Architecture)

![Groq STT — System Architecture](assets/architecture.jpg)

```text
[Hotkey (e.g. F5)]  OR  [Voice Trigger "start typing" (offline SAPI)]
                                 │
                                 ▼
              [AudioRecorder (Windows MCI, 16 kHz mono WAV)]
              + Core Audio peak meter (5-bar EQ & silence auto-stop)
                                 │
                                 ▼
              [Silent-Mic Guard (RIFF/PCM peak scan)]
                                 │ non-silent
                                 ▼
              [3-Tier STT Engine (Provider=auto)]
                1. Groq whisper-large-v3-turbo (fastest)
                2. Groq whisper-large-v3 (non-English / 99 langs / turbo 429)
                3. Local whisper.cpp CUDA GPU (if both Groq models hit 429)
                                 │
                                 ▼
              [Paste Raw Text Immediately]
              (Save clipboard → Ctrl+V → Restore clipboard)
                                 │
                                 ▼  (optional, separate chat quota)
              [Cleanup LLM → Non-blocking bottom-right popup]
```

---

## Everyday Usage

| Action | How |
| :--- | :--- |
| Start / stop recording | Main hotkey (default `Alt+Space`, configurable in **Settings…**) |
| Cancel recording or upload | `Esc` |
| Hands-free dictation *(if enabled)* | Say **`"start typing"`** → speak → pause to auto-stop |
| Pause / resume voice trigger | Tray → **Pause Wake Word** / **Resume Wake Word** |
| View last 5 cleanup suggestions | Double-press your main hotkey while idle |
| Re-copy last 10 transcripts | Tray → **Recent History** |
| Check daily per-model quota | Tray → **Groq Quota (00:00 UTC)** |
| Start / stop local GPU model | Tray → **Start / Stop Local Whisper** *(or inside **Settings → Local Whisper**)* |
| Change any setting | Tray → **Settings…** |
| Move status pill | Drag the floating pill anywhere *(position saves automatically)* |

---

## Settings Panel Overview (`Tray → Settings…`)

| Tab | What You Can Control |
| :--- | :--- |
| **General** | Hotkey, auto-paste, restore clipboard, overlay on/off, reset pill position, restore delay, min/max record time, **overlay opacity (80–255)**, **9-swatch dynamic accent color** |
| **Models** | Primary/fallback Groq models, always-translate toggle, **Translation Prompt** *(3-line)*, HTTP timeout, auto-cleanup toggle, cleanup model, **Cleanup Prompt** *(4-line)* |
| **Audio & Wake** | Silent-mic guard, Groq API key (`.env`), voice trigger on/off *(default ON)*, trigger phrase, silence auto-stop (ms), max clip (sec), **3-level mic sensitivity + threshold** + dark-mode **`i`** info popups |
| **Local Whisper** | Provider (`auto` / `groq` / `local`), local Tamil translation toggle, port & URL, `whisper-server.exe` path, GGML model path, **live Start/Stop button with RAM/VRAM/GPU load** |

### Tip: Understanding the Two Prompts
- **`Translation Prompt`** *(Whisper)*: A gentle hint for spelling/terminology (e.g. names, tech terms) and natural English phrasing.
- **`Cleanup Prompt`** *(Chat LLM)*: A full instruction — changing it can completely reshape the suggestion (e.g. email tone, bullet points, shorter sentences, or preserving code terms).

---

## Local Persistence (`tmp\`)

All runtime data is saved locally in UTF-8 inside `tmp\` (gitignored — never uploaded):

| File | What It Stores |
| :--- | :--- |
| `tmp\history.txt` | Last **10** transcripts (only cleared if you click **Clear History**) |
| `tmp\cleanup_history.txt` | Last **5** cleanup suggestions |
| `tmp\groq_quota.txt` | Per-model daily counts (`turbo`, `v3`, `cleanup`), auto-resets at `00:00 UTC` |
| `tmp\rate_limit.txt` | Active HTTP `429` pause window (survives reloads until expired) |
| `tmp\wake_debug.log` | Voice-trigger peak levels and stop reasons (auto-capped at 64 KB) |

---

## Groq Free-Tier Limits *(verified from Groq Console)*

Limits apply at the **organization level** and are tracked **independently per model ID**. Daily limits reset at **`00:00 UTC` (`5:30 AM IST`)**; minute limits use a rolling 60-second window.

| Category | Model | RPM | Requests / Day | Extra Cap |
| :--- | :--- | :--- | :--- | :--- |
| **Speech to Text** | `whisper-large-v3-turbo` | 10 | **100** | 1,800 s/hr · 7,200 s/day |
| **Speech to Text** | `whisper-large-v3` | 10 | **100** | 1,800 s/hr · 7,200 s/day |
| **Cleanup (Chat)** | `openai/gpt-oss-20b` | 10 | **100** | 8K TPM · 200K TPD |
| **Cleanup (Chat)** | `qwen/qwen3.8-27b` | 10 | **100** | 8K TPM · 200K TPD |

- **Running cleanup does NOT reduce your Whisper STT quota.**
- **Local `whisper.cpp` GPU notes (measured on GTX 1650 4 GB):**
  - `ggml-large-v3-q5_0.bin` uses **`~436 MB` RAM** and **`~1.25 GB` extra GPU VRAM** — best quality for **all 99 languages** (including English, Tamil, and Telugu → English translation).
  - It is slightly slower than Groq's datacenter LPU chips. For **2–4× faster local English** (no non-English translation), you can switch to `ggml-large-v3-turbo-q5_0.bin` (~574 MB disk).
  - Free VRAM anytime with **Tray → Stop Local Whisper (Free VRAM)**.

---

## Tech Stack & Libraries

| Layer | Technology | Role |
| :--- | :--- | :--- |
| **Language** | AutoHotkey v2 (`AutoHotkey64.exe`) | Single-file Windows app, hotkeys, GUIs, timers, COM |
| **Compiler** | `Ahk2Exe` (`dist/groq_stt.exe`) | Standalone portable `.exe` with embedded icon |
| **Recording** | Windows MCI (`winmm.dll`) | Atomic 16 kHz / 16-bit / mono PCM WAV capture |
| **Voice Trigger** | Windows SAPI (`SpInprocRecognizer` COM) | Isolated offline single-phrase recognition |
| **Voice Meter & VAD** | Core Audio (`IAudioMeterInformation`) | Zero-contention live mic peak for EQ bars & silence stop |
| **Networking** | `WinHttp.WinHttpRequest.5.1` (async COM) | Persistent TLS keep-alive multipart uploads |
| **Local Inference** | `whisper.cpp` (`whisper-server.exe` CUDA) | Optional offline GPU transcription & translation |
| **Memory/GPU Stats** | `psapi\GetProcessMemoryInfo` + `nvidia-smi` | Live RAM, VRAM, and GPU load display in Settings & Tray |
| **JSON & UI** | Custom `JsonDecoder` + Win32 DWM/UxTheme | UTF-8 safe parsing + native Dark/Light theming |

---

## Unconventional Engineering Tricks

To keep the entire app in one fast, dependency-free AutoHotkey v2 script:

1. **Hand-packed `multipart/form-data` via COM `SafeArray`:** Uploads WAV bytes directly through `ComObjArray(0x11, total)` + `RtlMoveMemory` and async `WinHttp` — no `curl.exe` or Python subprocesses.
2. **Reading live mic levels *around* MCI via raw COM vtables:** MCI doesn't flush audio to disk until `stop`, so `MicLevelMeter` calls `IAudioMeterInformation::GetPeakValue()` directly via `ComCall` with zero mic contention.
3. **Runtime PNG-to-ICO wrapping:** `InitAppIcon()` wraps `tmp\wave-sound.png` inside a 22-byte ICO container using `NumPut` so no external icon build step is needed.
4. **Isolated `SAPI.SpInprocRecognizer` wake word:** Avoids the intrusive Windows Speech Recognition UI and uses `ComValue(9, 0)` (`VT_DISPATCH` `NULL`) for `AddWordTransition()` plus a variadic handler for `ComObjConnect`'s trailing `comObj` arg.
5. **Custom UTF-8 JSON parser with surrogate pairs:** Decodes raw `ResponseBody` bytes as UTF-8 so Tamil, Telugu, and other non-ASCII scripts never corrupt.
6. **Non-activating draggable UI (`WS_EX_NOACTIVATE`):** Status pill and cleanup popup never steal typing focus, while `ReleaseCapture` + `WM_NCLBUTTONDOWN` (`HTCAPTION`) lets you drag the borderless pill natively.
7. **In-memory RIFF/PCM silence scanner:** Stride-samples up to ~15,000 16-bit PCM samples before upload to catch dead-mute mics without risking false discards.
8. **Self-bootstrapping `.exe`:** `InitFirstRunFiles()` generates `config.ini`, `.env`, and `tmp\` automatically on first launch in any empty folder.

---

## Project Structure

```text
groq_stt.ahk            # Main single-file AutoHotkey v2 source
build.ps1               # One-command validate + Ahk2Exe compiler script
dist/groq_stt.exe       # Standalone shareable Windows executable (1.15 MB)
README.md               # Simple, beginner-friendly user guide (main landing page)
ENGINEERING_WORKFLOW.md # Full technical architecture, stack, quotas & engineering notes
LOCAL_WHISPER_SETUP.md  # 3-step guide for optional offline whisper.cpp setup
assets/cover.png        # README hero cover banner (rendered from assets/cover.svg)
assets/cover.svg        # Editable vector source for cover banner
assets/flow.jpg         # Simple 3-step visual flow (used in README.md)
assets/architecture.jpg # Technical system architecture diagram (used in ENGINEERING_WORKFLOW.md)
config.ini.example      # Reference configuration template
config.ini              # Local user settings (gitignored)
.env                    # Groq API key (gitignored)
.gitignore              # Ignores .env, config.ini, tmp/, whisper/, *.wav, *.log
whisper/                # Optional local whisper.cpp CUDA binary + model (gitignored)
tmp/                    # Persistent history, quota, logs, and icon assets
```

---

## Troubleshooting

- **`GROQ_API_KEY missing in .env`:** Open **Tray → Settings… → Audio & Wake → Edit .env**, paste your key as `GROQ_API_KEY=gsk_...`, save, and reload.
- **Voice trigger cuts off mid-sentence:** Lower **Speech thresh.** slightly in **Settings → Audio & Wake** (e.g. `130–145`) or increase **Silence stop (ms)**. Check `tmp\wake_debug.log` to see your mic's actual peak levels.
- **Microphone silent / empty recording:** Check default input device and permissions in **Windows Settings → Privacy & security → Microphone**.
- **Local Whisper not starting:** See the checklist in [`LOCAL_WHISPER_SETUP.md`](LOCAL_WHISPER_SETUP.md#troubleshooting).
- **Cleanup popup didn't appear after reload:** Only clips with 12+ words, fillers (`"um"`, `"uh"`, etc.), or non-English translations trigger cleanup. Press your hotkey twice while idle to reopen the last 5.
