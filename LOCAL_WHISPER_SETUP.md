# Local Whisper (`whisper.cpp`) Setup Guide

Set up offline, unlimited local transcription with **Groq STT Bot** in **3 steps** (~5 minutes, mostly download time).

> **Optional:** You only need this guide if you want **`local`** (100% offline) or **`auto`** (Groq first, automatic Local Whisper fallback on `429` rate limits). For pure Groq cloud dictation, just run `groq_stt.exe` and add your `GROQ_API_KEY`.

---

## Requirements

- Windows 10 / 11 (64-bit)
- **Recommended:** NVIDIA GPU with **4 GB+ VRAM** (e.g. GTX 1650 or newer) and up-to-date drivers for CUDA acceleration
- **Disk space:** ~1.8 GB (`whisper-server.exe` + CUDA DLLs + `ggml-large-v3-q5_0.bin`)
- **CPU-only PCs:** Also supported, just slower (download the CPU build in Step 1 and consider a smaller model like `ggml-small.bin` or `ggml-medium-q5_0.bin`)

---

## Step 1 — Download `whisper.cpp`

1. Open **[github.com/ggml-org/whisper.cpp/releases](https://github.com/ggml-org/whisper.cpp/releases)**.
2. Find the latest build release (tagged `b####`, e.g. `b5907`).
3. Download the zip that matches your PC:
   - **NVIDIA GPU (CUDA 12.x driver):** `whisper-bin-win-cuda-12.4.0-x64.zip` *(recommended)*
   - **Older NVIDIA driver (CUDA 11.x):** `whisper-bin-win-cuda-11.8.0-x64.zip`
   - **No NVIDIA GPU (CPU only):** `whisper-bin-x64.zip`
4. Extract the zip into a folder named **`whisper`** next to `groq_stt.exe` / `groq_stt.ahk`.
   - Confirm that **`whisper\Release\whisper-server.exe`** exists (keep all bundled `.dll` files in the same folder!).

---

## Step 2 — Download a GGML Model

1. Open **[huggingface.co/ggerganov/whisper.cpp/tree/main](https://huggingface.co/ggerganov/whisper.cpp/tree/main)**.
2. Choose **one** model:

| Model File | Disk Size | VRAM Needed | Best For |
| :--- | :--- | :--- | :--- |
| **`ggml-large-v3-q5_0.bin`** | ~1.08 GB | ~1.25–1.8 GB | **Best overall quality** (**99 languages** → English, incl. English, Tamil & Telugu) |
| **`ggml-large-v3-turbo-q5_0.bin`** | ~574 MB | ~0.9–1.3 GB | **2–4× faster local English** *(transcription only; weaker at translation)* |
| `ggml-medium-q5_0.bin` | ~539 MB | ~0.8–1.1 GB | Lighter bilingual fallback |
| `ggml-small.bin` | ~466 MB | CPU / low VRAM | Fastest on CPU-only PCs |

3. Create a **`models`** folder inside **`whisper`**, and move the downloaded `.bin` file there.

### Final Folder Layout

```text
groq_stt.exe   (or groq_stt.ahk)
whisper\
  Release\
    whisper-server.exe
    ... (all bundled .dll files)
  models\
    ggml-large-v3-q5_0.bin
```

---

## Step 3 — Enable in Settings (No `.ini` Editing)

1. Launch `groq_stt.exe` (or `groq_stt.ahk`).
2. Right-click the tray icon → **Settings… → Local Whisper**.
3. Set **STT Provider**:
   - **`auto`** *(recommended)* — uses Groq's ~0.3 s cloud API first; automatically switches to Local Whisper when Groq hits `429`.
   - **`local`** — 100% offline GPU dictation (never calls Groq STT).
4. *(If you picked a different model file than `ggml-large-v3-q5_0.bin`)* update **GGML Model Path** to match.
5. Click **Save & Apply**.

`groq_stt.exe` automatically starts `whisper-server.exe` when needed and cleanly stops it on exit.

---

## Managing VRAM & Checking Usage

- **Start / stop manually:** **Tray → Settings… → Local Whisper → Start / Stop Local Whisper** *(or from the Tray menu)*.
- **Measured on GTX 1650 (4 GB VRAM) + `ggml-large-v3-q5_0.bin`:**
  - **System RAM:** `~436 MB`
  - **GPU VRAM delta:** `~1.25 GB`
- **Quick PowerShell check:**
  ```powershell
  $p = Get-Process -Name "whisper-server" -ErrorAction SilentlyContinue
  if ($p) { Write-Host "Whisper: RUNNING  | RAM: $([math]::Round($p.WorkingSet64/1MB,1)) MB" } else { Write-Host "Whisper: STOPPED  | RAM: 0 MB" }
  $g = (nvidia-smi --query-gpu=memory.used,memory.free,memory.total,utilization.gpu --format=csv,noheader) -split ", "
  Write-Host "GPU VRAM: Used $($g[0]) | Free $($g[1]) | Total $($g[2]) | Load $($g[3])"
  ```

---

## Troubleshooting

- **`whisper-server.exe not found in whisper\`:** Make sure you extracted the zip directly into `whisper\` next to `groq_stt.exe` so `whisper\Release\whisper-server.exe` exists.
- **`whisper-server exited early (check CUDA/model)`:**
  - Confirm all `.dll` files stayed beside `whisper-server.exe`.
  - Update your NVIDIA driver or try the CUDA 11.8 / CPU zip.
  - Verify the `.bin` model file finished downloading completely (~1.08 GB for `large-v3-q5_0`).
- **Slightly slower than Groq:** Expected — Groq runs on datacenter LPU hardware. For faster local English dictation, switch to `ggml-large-v3-turbo-q5_0.bin`.
