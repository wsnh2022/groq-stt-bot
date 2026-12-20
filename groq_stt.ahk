#Requires AutoHotkey v2.0
#SingleInstance Force
Persistent()

; =====================================================================
;  Groq Speech-to-Text Bot (Single File, Fast WinHttp Keep-Alive)
;  - Hotkey: Alt+Space (toggle start/stop), Esc cancels while recording
;  - Main model: whisper-large-v3-turbo (auto-detects language)
;  - Fallback:   whisper-large-v3 (/audio/translations) whenever Tamil
;                or any non-English speech is detected -> always English
;  - Zero external deps: uses built-in Windows MCI + WinHttp COM
; =====================================================================

configPath := A_ScriptDir "\config.ini"
envPath := A_ScriptDir "\.env"
tmpDir := A_ScriptDir "\tmp"
if !DirExist(tmpDir)
    DirCreate(tmpDir)
InitFirstRunFiles(configPath, envPath)

InitFirstRunFiles(cfgPath, envFile) {
    if !FileExist(cfgPath) {
        defaultIni :=
            "; Groq Speech-to-Text Bot Configuration`r`n"
            . "[General]`r`n"
            . "Hotkey=!Space`r`n"
            . "AutoPaste=1`r`n"
            . "RestoreClipboard=1`r`n"
            . "RestoreDelayMs=120`r`n"
            . "MinRecordMs=350`r`n"
            . "MaxRecordSec=600`r`n"
            . "ShowOverlay=1`r`n"
            . "OverlayOpacity=185`r`n"
            . "AccentColor=4DFF7F`r`n`r`n"
            . "[Groq]`r`n"
            . "PrimaryModel=whisper-large-v3-turbo`r`n"
            . "FallbackModel=whisper-large-v3`r`n"
            . "AlwaysTranslate=0`r`n"
            . "TranslatePrompt=Translate carefully into clear, natural, accurate English. Keep any English words intact and translate Tamil speech accurately into idiomatic English.`r`n"
            . "TimeoutSec=20`r`n"
            . "AutoCleanup=1`r`n"
            . "CleanupModel=qwen/qwen3.8-27b`r`n"
            . "CleanupPrompt=Rewrite this voice transcript into clear, natural, concise written English. Remove all filler words (um, uh, like, so yeah, basically, you know), drop redundant wording, apply self-corrections (keep only the corrected version), and fix grammar, tense, and phrasing. Keep the exact meaning, facts, numbers, and names. Output ONLY the rewritten text, with no quotes or preamble.`r`n`r`n"
            . "[Audio]`r`n"
            . "SampleRate=16000`r`n"
            . "BitsPerSample=16`r`n"
            . "Channels=1`r`n"
            . "SilencePeakThreshold=100`r`n`r`n"
            . "[WakeWord]`r`n"
            . "Enabled=1`r`n"
            . "Phrase=start typing`r`n"
            . "SilenceStopMs=1500`r`n"
            . "MaxRecordSec=30`r`n"
            . "SpeechThreshold=260`r`n`r`n"
            . "[STT]`r`n"
            . "Provider=groq`r`n"
            . "LocalPort=8178`r`n"
            . "LocalUrl=http://127.0.0.1:8178/inference`r`n"
            . "LocalServerExe=whisper\whisper-server.exe`r`n"
            . "LocalModelPath=whisper\models\ggml-large-v3-q5_0.bin`r`n"
            . "LocalTranslate=1`r`n`r`n"
            . "[Snippets]`r`n"
            . "Enabled=1`r`n"
        try {
            f := FileOpen(cfgPath, "w", "UTF-8")
            f.Write(defaultIni)
            f.Close()
        }
    }
    if !FileExist(envFile) {
        try {
            f := FileOpen(envFile, "w", "UTF-8")
            f.Write("# Get a free Groq API key at https://console.groq.com/keys`r`nGROQ_API_KEY=`r`n")
            f.Close()
        }
    }
}

SafeInt(raw, fallback := 0) {
    s := Trim(String(raw))
    if (s = "")
        return fallback
    try return Integer(s)
    catch
        return fallback
}

cfg := {
    hotkey: IniRead(configPath, "General", "Hotkey", "!Space"),
    autoPaste: SafeInt(IniRead(configPath, "General", "AutoPaste", "1"), 1),
    restoreClipboard: SafeInt(IniRead(configPath, "General", "RestoreClipboard", "1"), 1),
    restoreDelayMs: Max(0, SafeInt(IniRead(configPath, "General", "RestoreDelayMs", "120"), 120)),
    minRecordMs: Max(0, SafeInt(IniRead(configPath, "General", "MinRecordMs", "350"), 350)),
    maxRecordSec: Max(10, Min(600, SafeInt(IniRead(configPath, "General", "MaxRecordSec", "600"), 600))),
    showOverlay: SafeInt(IniRead(configPath, "General", "ShowOverlay", "1"), 1),
    overlayOpacity: Max(80, Min(255, SafeInt(IniRead(configPath, "General", "OverlayOpacity", "185"), 185))),
    accentColor: NormalizeHexColor(IniRead(configPath, "General", "AccentColor", "4DFF7F")),
    overlayX: IniRead(configPath, "General", "OverlayX", ""),
    overlayY: IniRead(configPath, "General", "OverlayY", ""),
    silencePeakThreshold: Max(0, Min(32767, SafeInt(IniRead(configPath, "Audio", "SilencePeakThreshold", "100"), 100))),
    primaryModel: IniRead(configPath, "Groq", "PrimaryModel", "whisper-large-v3-turbo"),
    fallbackModel: IniRead(configPath, "Groq", "FallbackModel", "whisper-large-v3"),
    alwaysTranslate: SafeInt(IniRead(configPath, "Groq", "AlwaysTranslate", "0"), 0),
    translatePrompt: IniRead(configPath, "Groq", "TranslatePrompt",
        "Translate carefully into clear, natural, accurate English. Keep any English words intact and translate Tamil speech accurately into idiomatic English."
    ),
    timeoutMs: Max(5, SafeInt(IniRead(configPath, "Groq", "TimeoutSec", "20"), 20)) * 1000,
    autoCleanup: SafeInt(IniRead(configPath, "Groq", "AutoCleanup", "1"), 1),
    cleanupModel: IniRead(configPath, "Groq", "CleanupModel", "qwen/qwen3.8-27b"),
    cleanupPrompt: IniRead(configPath, "Groq", "CleanupPrompt",
        "Rewrite this voice transcript into clear, natural, concise written English. Remove all filler words (um, uh, like, so yeah, basically, you know), drop redundant wording, apply self-corrections (keep only the corrected version), and fix grammar, tense, and phrasing. Keep the exact meaning, facts, numbers, and names. Output ONLY the rewritten text, with no quotes or preamble."
    ),
    sampleRate: Max(8000, SafeInt(IniRead(configPath, "Audio", "SampleRate", "16000"), 16000)),
    bitsPerSample: SafeInt(IniRead(configPath, "Audio", "BitsPerSample", "16"), 16),
    channels: Max(1, Min(2, SafeInt(IniRead(configPath, "Audio", "Channels", "1"), 1))),
    wakeWordEnabled: SafeInt(IniRead(configPath, "WakeWord", "Enabled", "1"), 1),
    wakeWordPhrase: Trim(IniRead(configPath, "WakeWord", "Phrase", "start typing")),
    wakeWordSilenceStopMs: Max(500, Min(10000, SafeInt(IniRead(configPath, "WakeWord", "SilenceStopMs", "1500"), 1500))),
    wakeWordMaxRecordSec: Max(5, Min(120, SafeInt(IniRead(configPath, "WakeWord", "MaxRecordSec", "30"), 30))),
    wakeWordSpeechThreshold: Max(50, Min(10000, SafeInt(IniRead(configPath, "WakeWord", "SpeechThreshold", "260"), 260))),
    sttProvider: StrLower(Trim(IniRead(configPath, "STT", "Provider", "groq"))),
    localPort: Max(1024, Min(65535, SafeInt(IniRead(configPath, "STT", "LocalPort", "8178"), 8178))),
    localUrl: Trim(IniRead(configPath, "STT", "LocalUrl", "http://127.0.0.1:8178/inference")),
    localServerExe: Trim(IniRead(configPath, "STT", "LocalServerExe", "whisper\whisper-server.exe")),
    localModelPath: Trim(IniRead(configPath, "STT", "LocalModelPath", "whisper\models\ggml-large-v3-q5_0.bin")),
    localTranslate: SafeInt(IniRead(configPath, "STT", "LocalTranslate", "1"), 1),
    snippetsEnabled: SafeInt(IniRead(configPath, "Snippets", "Enabled", "1"), 1),
    apiKey: LoadGroqApiKey(envPath)
}

recPath := tmpDir "\last_rec.wav"
iconPath := tmpDir "\app_icon.ico"
recorder := AudioRecorder(cfg.sampleRate, cfg.bitsPerSample, cfg.channels)
groq := GroqClient(cfg)
hotkeyLabel := FormatHotkey(cfg.hotkey)
overlay := StatusOverlay(cfg.showOverlay != 0, hotkeyLabel, cfg.overlayX, cfg.overlayY, SaveOverlayPos, cfg.overlayOpacity
)

state := "idle" ; idle | recording | processing
tickTimer := UpdateRecordingOverlay
wakeListener := WakeWordListener(OnWakePhrase)
micMeter := MicLevelMeter()
wakePaused := false
isWakeTriggered := false
wakeSpeechSeen := false
wakeLastSpeechTick := 0
wakeLoudStreak := 0
wakeMaxPeak := 0
wakeSilenceTimer := CheckWakeSilence
rateLimitUntilTick := 0
rateLimitStartTime := ""
rateLimitReadyTime := ""
rateLimitTimer := TickRateLimitOverlay
rateLimitFile := tmpDir "\rate_limit.txt"
quotaFile := tmpDir "\groq_quota.txt"
quotaDate := FormatTime(A_NowUTC, "yyyyMMdd")
quotaTurboUsed := 0
quotaV3Used := 0
quotaCleanupUsed := 0
quotaDailyLimit := 100
quotaWarnAt := 90
quotaRpmLimit := 10
quotaTurboTicks := []
quotaV3Ticks := []
quotaCleanupTicks := []
quotaMenu := Menu()
eqTimer := TickVoiceEq
turbo429UntilTick := 0
v3429UntilTick := 0
localWhisperPid := 0
localStatsText := ""
localStatsTimer := RefreshLocalStats
localUiRefreshCb := 0
localUiTimer := RefreshLocalUiTick
gpuStatFile := tmpDir "\gpu_stat.txt"
tapPending := false
singleTapTimer := StartPendingRecording
lastTapTick := 0
lastDoubleTick := 0
doubleTapMs := 260
lastClipAvailable := false
history := []
maxHistory := 10
historyFile := tmpDir "\history.txt"
historyMenu := Menu()
snippetsPath := tmpDir "\snippets.txt"
snippets := []
cleanupHistory := []
maxCleanupHistory := 5
cleanupHistoryFile := tmpDir "\cleanup_history.txt"
suggestionTimer := 0
suggestionTickTimer := 0
settingsGui := 0
compareGui := 0
compareCleanup := 0
ThemedGuis := Map()
TextColors := Map()
Exempt := Map()
BrushCache := Map()
OnMessage(0x0133, ThemeCtlColor) ; WM_CTLCOLOREDIT
OnMessage(0x0134, ThemeCtlColor) ; WM_CTLCOLORLISTBOX
OnMessage(0x0135, ThemeCtlColor) ; WM_CTLCOLORBTN
OnMessage(0x0138, ThemeCtlColor) ; WM_CTLCOLORSTATIC

; ---------------------------------------------------------------------
; Startup & Hotkeys
; ---------------------------------------------------------------------
SetupTray()
InitAppIcon()

try {
    Hotkey(cfg.hotkey, OnRecordHotkey)
} catch as err {
    MsgBox("Failed to register hotkey '" cfg.hotkey "':`n" err.Message, "Groq STT", "Icon!")
    ExitApp()
}

#HotIf (state = "recording" || state = "processing" || tapPending)
Esc:: CancelActive()
#HotIf

OnExit(CleanupOnExit)

if (cfg.apiKey = "") {
    overlay.ShowError("GROQ_API_KEY missing in .env")
    TrayTip("GROQ_API_KEY was not found in .env or environment variables.", "Groq STT", "Icon!")
} else {
    overlay.ShowSuccess("Groq STT ready (" hotkeyLabel ")")
}

if (cfg.wakeWordEnabled)
    StartWakeWordIfEnabled()

LoadHistory()
LoadCleanupHistory()
LoadSnippets()
LoadQuotaState()
RebuildQuotaMenu()
RestoreRateLimitState()

; ---------------------------------------------------------------------
; Main Workflow
; ---------------------------------------------------------------------
; Hotkey entry point: single press starts/stops recording; quick double-press
; while idle toggles the Last 5 Cleanups popup (0ms delay when stopping).
OnRecordHotkey(*) {
    global state, tapPending, singleTapTimer, lastTapTick, lastDoubleTick, doubleTapMs, overlay
    now := A_TickCount

    ; Ignore auto-repeat / triple-press bounce right after a double-press
    if ((now - lastDoubleTick) < 320)
        return

    if (state = "processing") {
        ClearPendingTap()
        overlay.ShowProcessing("Still finishing previous clip...")
        return
    }

    if (state = "recording") {
        ClearPendingTap()
        ; Ignore key auto-repeat if user is still holding the key that started recording
        if (recorder.ElapsedMs() < 150)
            return
        StopAndProcess()
        return
    }

    ; state = "idle"
    if (tapPending) {
        elapsed := now - lastTapTick
        if (elapsed < 35) ; mechanical/driver bounce — ignore
            return
        if (elapsed <= doubleTapMs) {
            ClearPendingTap()
            lastDoubleTick := now
            ToggleLastCleanupsPopup()
            return
        }
    }

    tapPending := true
    lastTapTick := now
    SetTimer(singleTapTimer, -doubleTapMs)
}

ClearPendingTap() {
    global tapPending, singleTapTimer
    tapPending := false
    SetTimer(singleTapTimer, 0)
}

StartPendingRecording() {
    global tapPending, state
    if (!tapPending)
        return
    tapPending := false
    if (state = "idle")
        ToggleRecording()
}

ToggleLastCleanupsPopup(*) {
    global compareGui
    if IsObject(compareGui)
        CloseSuggestionPopup()
    else
        OpenLastCleanups()
}

; Direct action (0ms delay, used by tray menu click and single-tap timer)
ToggleRecording(*) {
    global state, recorder, overlay, recPath, tickTimer
    ClearPendingTap()

    if (state = "processing") {
        overlay.ShowProcessing("Still finishing previous clip...")
        return
    }

    if (IsRateLimited() && cfg.sttProvider = "groq") {
        TickRateLimitOverlay()
        return
    }

    if (state = "idle") {
        StopWakeSilenceMonitor()
        isWakeTriggered := false
        wakeListener.Pause()
        res := recorder.Start(recPath)
        if !res.ok {
            ResumeWakeIfReady()
            overlay.ShowError(res.error)
            TrayTip(res.error, "Groq STT", "Icon!")
            return
        }
        state := "recording"
        UpdateTrayTip()
        overlay.ShowRecording(0)
        SetTimer(tickTimer, 250)
        StartVoiceEq()
        return
    }

    if (state = "recording")
        StopAndProcess()
}

CancelActive(*) {
    global state, recorder, overlay, tickTimer, groq, tapPending
    if (tapPending) {
        ClearPendingTap()
        return
    }
    if (state = "recording") {
        SetTimer(tickTimer, 0)
        StopVoiceEq()
        StopWakeSilenceMonitor()
        isWakeTriggered := false
        recorder.Cancel()
        state := "idle"
        UpdateTrayTip()
        ResumeWakeIfReady()
        overlay.Show("Recording cancelled", "9CA3AF", 3100)
    } else if (state = "processing") {
        groq.Cancel()
    }
}

UpdateRecordingOverlay() {
    global state, recorder, overlay, cfg, isWakeTriggered, wakeSpeechSeen
    if (state != "recording")
        return
    elapsedSec := recorder.ElapsedMs() // 1000
    if (isWakeTriggered) {
        overlay.ShowListening(elapsedSec, cfg.wakeWordSilenceStopMs, wakeSpeechSeen)
        if (elapsedSec >= cfg.wakeWordMaxRecordSec)
            StopAndProcess()
    } else {
        overlay.ShowRecording(elapsedSec)
        if (elapsedSec >= cfg.maxRecordSec)
            StopAndProcess()
    }
}

StopAndProcess() {
    global state, recorder, overlay, groq, tickTimer, cfg, lastClipAvailable, isWakeTriggered

    SetTimer(tickTimer, 0)
    StopVoiceEq()
    StopWakeSilenceMonitor()
    isWakeTriggered := false
    stopRes := recorder.Stop()
    if !stopRes.ok {
        state := "idle"
        UpdateTrayTip()
        ResumeWakeIfReady()
        overlay.ShowError(stopRes.error)
        return
    }

    if (stopRes.durationMs < cfg.minRecordMs) {
        try FileDelete(stopRes.path)
        lastClipAvailable := false
        state := "idle"
        UpdateTrayTip()
        ResumeWakeIfReady()
        overlay.Show("Too short — discarded", "9CA3AF", 3000)
        return
    }

    if (cfg.silencePeakThreshold > 0 && IsSilentWav(stopRes.path, cfg.silencePeakThreshold)) {
        try FileDelete(stopRes.path)
        lastClipAvailable := false
        state := "idle"
        UpdateTrayTip()
        ResumeWakeIfReady()
        overlay.Show("Mic silent — skipped upload", "9CA3AF", 3600)
        return
    }

    ProcessSavedClip(stopRes.path)
}

ProcessSavedClip(clipPath) {
    global state, overlay, groq, cfg, lastClipAvailable

    if (!FileExist(clipPath)) {
        state := "idle"
        UpdateTrayTip()
        ResumeWakeIfReady()
        overlay.ShowError("Recorded clip not found.")
        return
    }

    if (cfg.silencePeakThreshold > 0 && IsSilentWav(clipPath, cfg.silencePeakThreshold)) {
        try FileDelete(clipPath)
        lastClipAvailable := false
        state := "idle"
        UpdateTrayTip()
        ResumeWakeIfReady()
        overlay.Show("Mic silent — skipped upload", "9CA3AF", 3600)
        return
    }

    lastClipAvailable := true

    ; Safely boost quiet 16-bit PCM recordings (~67% target peak, capped at 12x) for sharper STT
    NormalizeWavInPlace(clipPath)

    state := "processing"
    UpdateTrayTip()

    res := 0
    try {
        useLocal := (cfg.sttProvider = "local") || (cfg.sttProvider = "auto" && IsRateLimited())
        if (useLocal) {
            res := TranscribeViaLocal(clipPath)
        } else {
            res := TranscribeViaGroqWithQuotaFallback(clipPath)
            if (!res.ok && res.HasOwnProp("status") && res.status = 429) {
                retrySec := res.HasOwnProp("retryAfterSec") ? res.retryAfterSec : 60
                StartRateLimitCooldown(retrySec)
                if (cfg.sttProvider = "auto") {
                    overlay.ShowProcessing("Groq 429 → falling back to local GPU...")
                    Sleep(-1)
                    res := TranscribeViaLocal(clipPath)
                } else {
                    return
                }
            }
        }
    } catch as err {
        res := { ok: false, error: "Unexpected error: " err.Message }
    } finally {
        state := "idle"
        UpdateTrayTip()
        ResumeWakeIfReady()
    }

    if (res.HasOwnProp("cancelled") && res.cancelled) {
        overlay.Show("Cancelled", "9CA3AF", 3100)
        return
    }

    if !res.ok {
        if (res.HasOwnProp("status") && res.status = 429) {
            retrySec := res.HasOwnProp("retryAfterSec") ? res.retryAfterSec : 60
            StartRateLimitCooldown(retrySec)
            return
        }
        overlay.ShowError(res.error)
        TrayTip(res.error, "Groq STT", "Icon!")
        return
    }

    HandleResultText(res)
}

GetQuotaUtcDate() => FormatTime(A_NowUTC, "yyyyMMdd")

LoadQuotaState() {
    global quotaFile, quotaDate, quotaTurboUsed, quotaV3Used, quotaCleanupUsed
    today := GetQuotaUtcDate()
    quotaDate := today
    quotaTurboUsed := 0
    quotaV3Used := 0
    quotaCleanupUsed := 0
    if !FileExist(quotaFile)
        return
    try {
        parts := StrSplit(Trim(FileRead(quotaFile, "UTF-8")), "|")
        if (parts.Length >= 4 && parts[1] = today) {
            quotaTurboUsed := Max(0, SafeInt(parts[2], 0))
            quotaV3Used := Max(0, SafeInt(parts[3], 0))
            quotaCleanupUsed := Max(0, SafeInt(parts[4], 0))
        } else if (parts.Length >= 3 && parts[1] = today) {
            quotaTurboUsed := Max(0, SafeInt(parts[2], 0))
            quotaV3Used := Max(0, SafeInt(parts[3], 0))
        }
    }
}

SaveQuotaState() {
    global quotaFile, quotaDate, quotaTurboUsed, quotaV3Used, quotaCleanupUsed
    try {
        f := FileOpen(quotaFile, "w", "UTF-8")
        f.Write(quotaDate "|" quotaTurboUsed "|" quotaV3Used "|" quotaCleanupUsed)
        f.Close()
    }
}

PruneRpmTicks(arr) {
    cutoff := A_TickCount - 60000
    while (arr.Length > 0 && arr[1] < cutoff)
        arr.RemoveAt(1)
}

RecordGroqRequest(kind := "turbo") {
    global quotaDate, quotaTurboUsed, quotaV3Used, quotaCleanupUsed
    global quotaTurboTicks, quotaV3Ticks, quotaCleanupTicks
    today := GetQuotaUtcDate()
    if (today != quotaDate) {
        quotaDate := today
        quotaTurboUsed := 0
        quotaV3Used := 0
        quotaCleanupUsed := 0
    }
    now := A_TickCount
    if (kind = "cleanup") {
        quotaCleanupUsed++
        quotaCleanupTicks.Push(now)
        PruneRpmTicks(quotaCleanupTicks)
    } else if (kind = "v3") {
        quotaV3Used++
        quotaV3Ticks.Push(now)
        PruneRpmTicks(quotaV3Ticks)
    } else {
        quotaTurboUsed++
        quotaTurboTicks.Push(now)
        PruneRpmTicks(quotaTurboTicks)
    }
    SaveQuotaState()
    RebuildQuotaMenu()
}

GetRpmStatus(kind := "turbo") {
    global quotaTurboTicks, quotaV3Ticks, quotaCleanupTicks, quotaRpmLimit
    arr := (kind = "cleanup") ? quotaCleanupTicks : (kind = "v3") ? quotaV3Ticks : quotaTurboTicks
    PruneRpmTicks(arr)
    resetSec := (arr.Length > 0) ? Max(1, Ceil((arr[1] + 60000 - A_TickCount) / 1000)) : 0
    return { count: arr.Length, limit: quotaRpmLimit, resetSec: resetSec }
}

MaybeShowQuotaWarning(res) {
    global overlay, quotaTurboUsed, quotaV3Used, quotaDailyLimit, quotaWarnAt
    if !res.HasOwnProp("model") || res.model = "whisper.cpp"
        return
    kind := (InStr(res.model, "turbo") ? "turbo" : "v3")
    used := (kind = "turbo") ? quotaTurboUsed : quotaV3Used
    left := Max(0, quotaDailyLimit - used)
    rpm := GetRpmStatus(kind)
    if (used >= quotaWarnAt) {
        sub := "Min: " rpm.count "/" rpm.limit (rpm.resetSec > 0 ? " · resets " FormatCountdown(rpm.resetSec) : "")
        overlay.Show("Groq " kind " · " left " left today", "F59E0B", 5500, sub)
    }
}

RebuildQuotaMenu() {
    global quotaMenu, quotaDate, quotaTurboUsed, quotaV3Used, quotaCleanupUsed, quotaDailyLimit, cfg
    today := GetQuotaUtcDate()
    if (today != quotaDate) {
        quotaDate := today
        quotaTurboUsed := 0
        quotaV3Used := 0
        quotaCleanupUsed := 0
        SaveQuotaState()
    }
    quotaMenu.Delete()
    tLeft := Max(0, quotaDailyLimit - quotaTurboUsed)
    vLeft := Max(0, quotaDailyLimit - quotaV3Used)
    cLeft := Max(0, quotaDailyLimit - quotaCleanupUsed)
    cleanName := StrReplace(cfg.cleanupModel, "openai/", "")
    cleanName := StrReplace(cleanName, "qwen/", "")
    for line in [
        "turbo:    " quotaTurboUsed "/" quotaDailyLimit "  (" tLeft " left)",
        "v3:       " quotaV3Used "/" quotaDailyLimit "  (" vLeft " left)",
        "cleanup (" cleanName "):  " quotaCleanupUsed "/" quotaDailyLimit "  (" cLeft " left)"
    ] {
        quotaMenu.Add(line, (*) => 0)
        quotaMenu.Disable(line)
    }
    quotaMenu.Add()
    note := "Resets daily at 00:00 UTC (5:30 AM IST)"
    quotaMenu.Add(note, (*) => 0)
    quotaMenu.Disable(note)
}

; Tracks Groq's separate per-model quotas (turbo: 100 RPD, v3: 100 RPD = 200/day combined)
TranscribeViaGroqWithQuotaFallback(clipPath) {
    global cfg, groq, overlay, turbo429UntilTick, v3429UntilTick
    now := A_TickCount

    ; 1. Primary path: turbo (auto-detect) if not explicitly AlwaysTranslate and not on cooldown
    if (!cfg.alwaysTranslate && now >= turbo429UntilTick) {
        overlay.ShowProcessing("Transcribing (turbo)...")
        Sleep(-1)
        res := groq.TranscribeAuto(clipPath, false, OnStageChange)
        RecordGroqRequest(res.HasOwnProp("model") && !InStr(res.model, "turbo") ? "v3" : "turbo")
        if (res.ok || !res.HasOwnProp("status") || res.status != 429)
            return res

        turboWait := res.HasOwnProp("retryAfterSec") ? Max(1, Ceil(res.retryAfterSec)) : 60
        turbo429UntilTick := A_TickCount + (turboWait * 1000)

        ; Fall through to whisper-large-v3's separate quota if available
        if (cfg.fallbackModel != cfg.primaryModel && A_TickCount >= v3429UntilTick) {
            overlay.ShowProcessing("Turbo 429 → trying v3 quota...")
            Sleep(-1)
            resV3 := groq.ForceTranslate(clipPath, OnStageChange)
            RecordGroqRequest("v3")
            if (resV3.ok || !resV3.HasOwnProp("status") || resV3.status != 429)
                return resV3
            v3Wait := resV3.HasOwnProp("retryAfterSec") ? Max(1, Ceil(resV3.retryAfterSec)) : 60
            v3429UntilTick := A_TickCount + (v3Wait * 1000)
            return { ok: false, status: 429, retryAfterSec: Min(turboWait, v3Wait), error: resV3.error }
        }
        return res
    }

    ; 2. Secondary path: whisper-large-v3 (separate 100 RPD quota)
    if (now >= v3429UntilTick) {
        label := cfg.alwaysTranslate ? "Translating to English (v3)..." : "Turbo quota hit → using v3..."
        overlay.ShowProcessing(label)
        Sleep(-1)
        resV3 := groq.ForceTranslate(clipPath, OnStageChange)
        RecordGroqRequest("v3")
        if (!resV3.ok && resV3.HasOwnProp("status") && resV3.status = 429) {
            v3Wait := resV3.HasOwnProp("retryAfterSec") ? Max(1, Ceil(resV3.retryAfterSec)) : 60
            v3429UntilTick := A_TickCount + (v3Wait * 1000)
        }
        return resV3
    }

    ; Both Groq models are currently on cooldown
    remMs := Min(turbo429UntilTick - now, v3429UntilTick - now)
    return { ok: false, status: 429, retryAfterSec: Max(1, Ceil(remMs / 1000)), error: "Both Groq STT models reached rate limit (429)." }
}

ResolveProjectPath(p) {
    if (p = "")
        return ""
    if RegExMatch(p, "^[A-Za-z]:\\") || SubStr(p, 1, 2) = "\\"
        return p
    return A_ScriptDir "\" p
}

IsLocalServerReady() {
    global cfg
    try {
        h := ComObject("WinHttp.WinHttpRequest.5.1")
        h.SetTimeouts(250, 250, 250, 400)
        h.Open("GET", "http://127.0.0.1:" cfg.localPort "/", false)
        h.Send()
        return (h.Status >= 200 && h.Status < 500)
    } catch {
        return false
    }
}

EnsureLocalWhisperServer() {
    global cfg, localWhisperPid, overlay
    if IsLocalServerReady()
        return { ok: true }

    exe := ResolveProjectPath(cfg.localServerExe)
    if !FileExist(exe) {
        alt := A_ScriptDir "\whisper\Release\whisper-server.exe"
        if FileExist(alt)
            exe := alt
        else
            return { ok: false, error: "whisper-server.exe not found in whisper\." }
    }
    model := ResolveProjectPath(cfg.localModelPath)
    if !FileExist(model)
        return { ok: false, error: "Local model not found: " cfg.localModelPath }

    overlay.ShowProcessing("Loading local Whisper (GPU)...")
    Sleep(-1)
    cmd := '"' exe '" -m "' model '" --host 127.0.0.1 --port ' cfg.localPort
    try {
        SplitPath(exe, , &exeDir)
        Run(cmd, exeDir, "Hide", &pid)
        localWhisperPid := pid
    } catch as err {
        return { ok: false, error: "Failed to start whisper-server: " err.Message }
    }

    tStart := A_TickCount
    loop {
        if IsLocalServerReady() {
            RefreshLocalStats()
            SetTimer(localStatsTimer, 15000)
            SetupTray()
            return { ok: true }
        }
        if (!ProcessExist(localWhisperPid))
            return { ok: false, error: "whisper-server exited early (check CUDA/model)." }
        if (A_TickCount - tStart >= 25000)
            return { ok: false, error: "Timed out waiting for local Whisper server." }
        Sleep(250)
    }
}

GetProcessRamMB(pid) {
    if (pid <= 0)
        return 0
    hProc := DllCall("OpenProcess", "UInt", 0x0410, "Int", 0, "UInt", pid, "Ptr")
    if !hProc
        return 0
    try {
        pmc := Buffer(72, 0) ; PROCESS_MEMORY_COUNTERS (64-bit)
        NumPut("UInt", 72, pmc, 0)
        if DllCall("psapi\GetProcessMemoryInfo", "Ptr", hProc, "Ptr", pmc.Ptr, "UInt", 72, "Int")
            return Round(NumGet(pmc, 16, "UPtr") / 1048576)
        return 0
    } finally {
        DllCall("CloseHandle", "Ptr", hProc)
    }
}

GetGpuStatsSummary() {
    global gpuStatFile
    try {
        if FileExist(gpuStatFile)
            FileDelete(gpuStatFile)
        RunWait('cmd.exe /c nvidia-smi --query-gpu=memory.used,memory.total,utilization.gpu --format=csv,noheader,nounits > "' gpuStatFile '" 2>nul', , "Hide")
        if !FileExist(gpuStatFile)
            return ""
        raw := Trim(FileRead(gpuStatFile, "UTF-8"), " `t`r`n")
        parts := StrSplit(raw, ",")
        if (parts.Length < 3)
            return ""
        usedGB := Format("{:.1f}", Float(Trim(parts[1])) / 1024.0)
        totalGB := Format("{:.1f}", Float(Trim(parts[2])) / 1024.0)
        loadPct := Trim(parts[3])
        return usedGB "/" totalGB " GB (" loadPct "%)"
    } catch {
        return ""
    }
}

RefreshLocalStats() {
    global localWhisperPid, localStatsText, localStatsTimer
    running := (localWhisperPid > 0 && ProcessExist(localWhisperPid)) || ProcessExist("whisper-server.exe")
    if (!running) {
        localStatsText := ""
        SetTimer(localStatsTimer, 0)
        UpdateTrayTip()
        return
    }
    ramMB := (localWhisperPid > 0) ? GetProcessRamMB(localWhisperPid) : 0
    if (ramMB = 0) {
        extPid := ProcessExist("whisper-server.exe")
        if (extPid > 0)
            ramMB := GetProcessRamMB(extPid)
    }
    gpuStr := GetGpuStatsSummary()
    parts := []
    if (ramMB > 0)
        parts.Push(ramMB " MB RAM")
    if (gpuStr != "")
        parts.Push("GPU " gpuStr)
    localStatsText := ""
    for i, p in parts
        localStatsText .= (i > 1 ? " · " : "") p
    UpdateTrayTip()
}

RefreshLocalUiTick() {
    global localUiRefreshCb
    if HasMethod(localUiRefreshCb, "Call") {
        RefreshLocalStats()
        localUiRefreshCb.Call()
    }
}

StopLocalWhisperServer(*) {
    global localWhisperPid, overlay, localStatsText, localStatsTimer
    SetTimer(localStatsTimer, 0)
    localStatsText := ""
    if (localWhisperPid > 0 && ProcessExist(localWhisperPid)) {
        try ProcessClose(localWhisperPid)
        localWhisperPid := 0
        SetupTray()
        overlay.Show("Local Whisper stopped (VRAM freed)", "9CA3AF", 2600)
    }
}

ToggleLocalWhisperServer(*) {
    global localWhisperPid, overlay
    if (localWhisperPid > 0 && ProcessExist(localWhisperPid)) || IsLocalServerReady() {
        StopLocalWhisperServer()
    } else {
        res := EnsureLocalWhisperServer()
        if !res.ok
            overlay.ShowError(res.error)
        else
            overlay.ShowSuccess("Local Whisper ready (GPU)")
    }
}

TranscribeViaLocal(clipPath) {
    global groq, cfg, overlay
    srv := EnsureLocalWhisperServer()
    if !srv.ok
        return srv
    overlay.ShowProcessing("Transcribing locally (GPU)...")
    Sleep(-1)
    return groq.TranscribeLocal(clipPath, cfg.localTranslate != 0, OnStageChange)
}

FormatCountdown(totalSec) {
    s := Max(0, Round(totalSec))
    if (s >= 3600)
        return Format("{:d}:{:02d}:{:02d}", s // 3600, Mod(s // 60, 60), Mod(s, 60))
    return Format("{:d}:{:02d}", s // 60, Mod(s, 60))
}

IsRateLimited() {
    global rateLimitUntilTick
    return (rateLimitUntilTick > A_TickCount)
}

StartRateLimitCooldown(retryAfterSec := 60) {
    global rateLimitUntilTick, rateLimitStartTime, rateLimitReadyTime, rateLimitTimer, rateLimitFile
    waitSec := Max(1, Ceil(retryAfterSec))
    rateLimitStartTime := FormatTime(, "h:mm:ss tt")
    readyStamp := DateAdd(A_Now, waitSec, "Seconds")
    rateLimitReadyTime := FormatTime(readyStamp, "h:mm:ss tt")
    rateLimitUntilTick := A_TickCount + (waitSec * 1000)
    try {
        f := FileOpen(rateLimitFile, "w", "UTF-8")
        f.Write(readyStamp "|" rateLimitStartTime)
        f.Close()
    }
    TickRateLimitOverlay()
    SetTimer(rateLimitTimer, 1000)
    TrayTip("Paused " rateLimitStartTime " · Ready " rateLimitReadyTime " (" FormatCountdown(waitSec) " left)", "Groq STT — Rate Limit", "Icon!")
}

RestoreRateLimitState() {
    global rateLimitUntilTick, rateLimitStartTime, rateLimitReadyTime, rateLimitTimer, rateLimitFile
    if !FileExist(rateLimitFile)
        return
    try {
        parts := StrSplit(Trim(FileRead(rateLimitFile, "UTF-8")), "|")
        if (parts.Length < 1 || !RegExMatch(parts[1], "^\d{14}$")) {
            FileDelete(rateLimitFile)
            return
        }
        readyStamp := parts[1]
        remainSec := DateDiff(readyStamp, A_Now, "Seconds")
        if (remainSec <= 0) {
            FileDelete(rateLimitFile)
            return
        }
        rateLimitStartTime := (parts.Length >= 2 && parts[2] != "") ? parts[2] : FormatTime(, "h:mm:ss tt")
        rateLimitReadyTime := FormatTime(readyStamp, "h:mm:ss tt")
        rateLimitUntilTick := A_TickCount + (remainSec * 1000)
        TickRateLimitOverlay()
        SetTimer(rateLimitTimer, 1000)
    } catch {
        try FileDelete(rateLimitFile)
    }
}

TickRateLimitOverlay() {
    global rateLimitUntilTick, rateLimitStartTime, rateLimitReadyTime, rateLimitTimer, overlay, rateLimitFile, state, cfg
    global quotaDailyLimit, quotaTurboUsed, quotaV3Used
    remainMs := rateLimitUntilTick - A_TickCount
    if (remainMs <= 0) {
        SetTimer(rateLimitTimer, 0)
        rateLimitUntilTick := 0
        rateLimitStartTime := ""
        rateLimitReadyTime := ""
        try FileDelete(rateLimitFile)
        UpdateTrayTip()
        overlay.ShowSuccess("Groq STT ready")
        TrayTip("Cooldown over — ready to dictate.", "Groq STT", "Iconi")
        return
    }
    UpdateTrayTip()
    ; Never overwrite the pill while actively recording/processing or in pure local mode
    if (state != "idle" || cfg.sttProvider = "local")
        return
    remainSec := Ceil(remainMs / 1000)
        if (cfg.sttProvider = "auto") {
            overlay.Show(
                "Local Whisper · Groq back " rateLimitReadyTime,
                "22C55E",
                0,
                "turbo " Max(0, quotaDailyLimit - quotaTurboUsed) " left · v3 " Max(0, quotaDailyLimit - quotaV3Used) " left"
            )
        } else {
        overlay.Show(
            "Rate limit · " FormatCountdown(remainSec) " left",
            "F59E0B",
            0,
            rateLimitStartTime " → Ready " rateLimitReadyTime
        )
    }
}

OnStageChange(msg) {
    global overlay
    overlay.ShowProcessing(msg)
    Sleep(-1)
}

; ---------------------------------------------------------------------
; Wake-Word Workflow (Opt-In Phase 1 Prototype)
; ---------------------------------------------------------------------
StartWakeWordIfEnabled() {
    global cfg, wakeListener, wakePaused, overlay
    if (!cfg.wakeWordEnabled) {
        wakeListener.Stop()
        return { ok: true }
    }
    phrase := Trim(cfg.wakeWordPhrase)
    if (phrase = "")
        phrase := "start typing"
    res := wakeListener.Start(phrase)
    if !res.ok {
        overlay.ShowError("Wake word unavailable: " res.error)
        TrayTip(res.error, "Groq STT — Wake Word", "Icon!")
        return res
    }
    if (wakePaused)
        wakeListener.Pause()
    UpdateTrayTip()
    return res
}

ResumeWakeIfReady() {
    global cfg, state, wakePaused, wakeListener
    if (cfg.wakeWordEnabled && !wakePaused && state = "idle")
        wakeListener.Resume()
}

ToggleWakePause(*) {
    global cfg, wakePaused, wakeListener, overlay, state
    if (!cfg.wakeWordEnabled)
        return
    wakePaused := !wakePaused
    if (wakePaused) {
        wakeListener.Pause()
        overlay.Show("Wake word paused", "9CA3AF", 2400)
    } else if (state = "idle") {
        wakeListener.Resume()
        overlay.ShowSuccess('Listening for "' cfg.wakeWordPhrase '"')
    }
    SetupTray()
}

OnWakePhrase(heardText := "") {
    global cfg, state, wakePaused, wakeListener, recorder, recPath, overlay, tickTimer
    global isWakeTriggered, wakeSpeechSeen, wakeLastSpeechTick, wakeSilenceTimer, micMeter

    if (!cfg.wakeWordEnabled || wakePaused || state != "idle")
        return

    if (IsRateLimited() && cfg.sttProvider = "groq") {
        TickRateLimitOverlay()
        return
    }

    ClearPendingTap()
    wakeListener.Pause()
    micMeter.Init()

    res := recorder.Start(recPath)
    if !res.ok {
        ResumeWakeIfReady()
        overlay.ShowError(res.error)
        return
    }

    state := "recording"
    isWakeTriggered := true
    wakeSpeechSeen := false
    wakeLastSpeechTick := A_TickCount
    wakeLoudStreak := 0
    wakeMaxPeak := 0
    UpdateTrayTip()
    WakeLog("trigger phrase='" heardText "' threshold=" cfg.wakeWordSpeechThreshold)
    overlay.ShowListening(0, cfg.wakeWordSilenceStopMs, false)
    SetTimer(tickTimer, 250)
    SetTimer(wakeSilenceTimer, 100)
    StartVoiceEq()
}

StartVoiceEq() {
    global eqTimer, micMeter, overlay
    micMeter.Init()
    overlay.SetEqVisible(true)
    SetTimer(eqTimer, 80)
}

StopVoiceEq() {
    global eqTimer, overlay
    SetTimer(eqTimer, 0)
    overlay.SetEqVisible(false)
}

TickVoiceEq() {
    global state, micMeter, overlay, cfg
    if (state != "recording") {
        StopVoiceEq()
        return
    }
    peak := micMeter.GetPeak()
    peak16 := peak * 32768.0
    ; Scale cleanly for both quiet laptop array mics (~90 floor, ~366 peak) and louder mics
    active := (peak16 >= cfg.wakeWordSpeechThreshold)
    norm := Max(0.0, Min(1.0, (peak16 - 70.0) / 420.0))
    overlay.UpdateEq(norm, active)
}

WakeLog(msg) {
    global tmpDir
    try {
        logPath := tmpDir "\wake_debug.log"
        if FileExist(logPath) && FileGetSize(logPath) > 65536
            FileDelete(logPath)
        FileAppend(FormatTime(, "HH:mm:ss") "." Format("{:03d}", A_MSec) "  " msg "`n", logPath)
    }
}

StopWakeSilenceMonitor() {
    global wakeSilenceTimer
    SetTimer(wakeSilenceTimer, 0)
}

CheckWakeSilence() {
    global state, isWakeTriggered, recorder, micMeter, cfg
    global wakeSpeechSeen, wakeLastSpeechTick, wakeLoudStreak, wakeMaxPeak, overlay, tickTimer

    if (state != "recording" || !isWakeTriggered) {
        StopWakeSilenceMonitor()
        return
    }

    elapsedMs := recorder.ElapsedMs()
    if (elapsedMs >= cfg.wakeWordMaxRecordSec * 1000) {
        WakeLog("stop reason=max_cap elapsedMs=" elapsedMs " maxPeak=" wakeMaxPeak)
        StopAndProcess()
        return
    }

    peak := micMeter.GetPeak()
    peak16 := Round(peak * 32768)
    if (peak16 > wakeMaxPeak)
        wakeMaxPeak := peak16
    threshold := cfg.wakeWordSpeechThreshold / 32768.0
    if (peak >= threshold) {
        wakeLoudStreak++
        if (!wakeSpeechSeen) {
            WakeLog("speech_detected elapsedMs=" elapsedMs " peak=" peak16 " threshold=" cfg.wakeWordSpeechThreshold)
            wakeSpeechSeen := true
            wakeLastSpeechTick := A_TickCount
        } else if (wakeLoudStreak >= 2) {
            ; Require 2 consecutive frames (~200 ms) so short barks/clicks don't extend silence timer
            wakeLastSpeechTick := A_TickCount
        }
    } else {
        wakeLoudStreak := 0
    }

    ; Auto-stop after silence once speech has actually started
    if (wakeSpeechSeen && (A_TickCount - wakeLastSpeechTick >= cfg.wakeWordSilenceStopMs)) {
        WakeLog("stop reason=silence elapsedMs=" elapsedMs " quietMs=" (A_TickCount - wakeLastSpeechTick) " lastPeak=" peak16 " maxPeak=" wakeMaxPeak)
        StopAndProcess()
        return
    }

    ; Abort silently if no speech arrived within 10 seconds of wake trigger
    if (!wakeSpeechSeen && elapsedMs >= 10000) {
        WakeLog("abort reason=no_speech elapsedMs=" elapsedMs " maxPeak=" wakeMaxPeak " threshold=" cfg.wakeWordSpeechThreshold)
        SetTimer(tickTimer, 0)
        StopWakeSilenceMonitor()
        isWakeTriggered := false
        recorder.Cancel()
        state := "idle"
        UpdateTrayTip()
        ResumeWakeIfReady()
        overlay.Show("No speech — returned to standby", "9CA3AF", 2400)
    }
}

TranslateLastClip(*) {
    global state, recPath, lastClipAvailable, groq, overlay
    if (state != "idle")
        return
    if (!lastClipAvailable || !FileExist(recPath)) {
        overlay.ShowError("No recent clip available.")
        return
    }

    state := "processing"
    UpdateTrayTip()
    overlay.ShowProcessing("Translating last clip (v3)...")
    Sleep(-1)

    res := 0
    try {
        res := groq.ForceTranslate(recPath, OnStageChange)
    } catch as err {
        res := { ok: false, error: "Unexpected error: " err.Message }
    } finally {
        state := "idle"
        UpdateTrayTip()
    }

    if (res.HasOwnProp("cancelled") && res.cancelled) {
        overlay.Show("Cancelled", "9CA3AF", 3100)
        return
    }

    if !res.ok {
        if (res.HasOwnProp("status") && res.status = 429) {
            retrySec := res.HasOwnProp("retryAfterSec") ? res.retryAfterSec : 60
            StartRateLimitCooldown(retrySec)
            return
        }
        overlay.ShowError(res.error)
        TrayTip(res.error, "Groq STT", "Icon!")
        return
    }

    HandleResultText(res)
}

HandleResultText(res) {
    global overlay, cfg, groq, state
    text := Trim(res.text, " `t`r`n")
    if (text = "") {
        overlay.Show("No speech detected", "9CA3AF", 3500)
        return
    }

    baseBadge := res.translated
        ? (res.language != "" && res.language != "auto" ? StrUpper(res.language) " → EN (v3)" : "Translated → EN (v3)")
            : "EN (turbo)"

    snipRes := ApplySnippets(text)
    if (snipRes.count > 0) {
        text := snipRes.text
        baseBadge .= " · " snipRes.count (snipRes.count = 1 ? " snippet" : " snippets")
    }

    targetHwnd := WinExist("A")

    ; 1. Always insert/copy text immediately first
    CommitText(text, baseBadge)
    MaybeShowQuotaWarning(res)

    ; 2. Optionally run light cleanup right after and offer it as a non-intrusive popup
    ; (Skip cleanup when snippets expanded so URLs, emails, signatures stay verbatim)
    if (snipRes.count = 0 && cfg.autoCleanup && NeedsCleanup(text, res.translated)) {
        state := "processing"
        UpdateTrayTip()
        cl := { ok: false }
        try {
            cl := groq.LightCleanup(text)
            RecordGroqRequest("cleanup")
        } finally {
            state := "idle"
            UpdateTrayTip()
        }
        if (cl.ok && cl.text != "" && cl.text != text) {
            AddCleanupHistory(cl.text, baseBadge, targetHwnd)
            ShowSuggestionPopup(1)
        }
    }
}

CommitText(text, badge, targetHwnd := 0) {
    global overlay, cfg
    if (targetHwnd && targetHwnd != A_ScriptHwnd) {
        if !WinExist("ahk_id " targetHwnd) {
            A_Clipboard := text
            AddToHistory(text, badge)
            overlay.ShowSuccess("Copied (target window closed)")
            return
        }
        try {
            WinActivate("ahk_id " targetHwnd)
            WinWaitActive("ahk_id " targetHwnd, , 0.5)
        }
    }
    if (cfg.autoPaste)
        PasteText(text)
    else
        A_Clipboard := text

    AddToHistory(text, badge)
    overlay.ShowSuccess((cfg.autoPaste ? "Pasted" : "Copied") " · " badge)
}

AddCleanupHistory(cleanText, baseBadge, targetHwnd := 0) {
    global cleanupHistory, maxCleanupHistory
    cleanupHistory.InsertAt(1, { text: cleanText, badge: baseBadge, time: FormatTime(, "h:mm tt"), targetHwnd: targetHwnd })
    while (cleanupHistory.Length > maxCleanupHistory)
        cleanupHistory.Pop()
    SaveCleanupHistory()
}

EncodeHistField(s) {
    out := StrReplace(String(s), "\", "\\")
    out := StrReplace(out, "|", "\p")
    out := StrReplace(out, "`r", "\r")
    out := StrReplace(out, "`n", "\n")
    return out
}

DecodeHistField(s) {
    out := ""
    len := StrLen(s)
    i := 1
    while (i <= len) {
        ch := SubStr(s, i, 1)
        if (ch = "\" && i < len) {
            nx := SubStr(s, i + 1, 1)
            if (nx = "n")
                out .= "`n"
            else if (nx = "r")
                out .= "`r"
            else if (nx = "p")
                out .= "|"
            else if (nx = "\")
                out .= "\"
            else
                out .= nx
            i += 2
        } else {
            out .= ch
            i++
        }
    }
    return out
}

SaveHistoryList(path, arr) {
    try {
        buf := ""
        for item in arr {
            buf .= EncodeHistField(item.time) "|" EncodeHistField(item.badge) "|" EncodeHistField(item.text) "`n"
        }
        f := FileOpen(path, "w", "UTF-8")
        f.Write(buf)
        f.Close()
    }
}

LoadHistoryList(path, maxItems) {
    arr := []
    if !FileExist(path)
        return arr
    try {
        raw := FileRead(path, "UTF-8")
        for line in StrSplit(raw, "`n", "`r") {
            if (line = "")
                continue
            parts := StrSplit(line, "|", , 3)
            if (parts.Length < 3)
                continue
            arr.Push({
                time: DecodeHistField(parts[1]),
                badge: DecodeHistField(parts[2]),
                text: DecodeHistField(parts[3]),
                targetHwnd: 0
            })
            if (arr.Length >= maxItems)
                break
        }
    }
    return arr
}

SaveHistory() {
    global historyFile, history
    SaveHistoryList(historyFile, history)
}

LoadHistory() {
    global historyFile, history, maxHistory
    history := LoadHistoryList(historyFile, maxHistory)
    RebuildHistoryMenu()
}

SaveCleanupHistory() {
    global cleanupHistoryFile, cleanupHistory
    SaveHistoryList(cleanupHistoryFile, cleanupHistory)
}

LoadCleanupHistory() {
    global cleanupHistoryFile, cleanupHistory, maxCleanupHistory
    cleanupHistory := LoadHistoryList(cleanupHistoryFile, maxCleanupHistory)
}

CloseSuggestionPopup(*) {
    global compareGui, compareCleanup, suggestionTimer, suggestionTickTimer
    if IsObject(compareCleanup) {
        cb := compareCleanup
        compareCleanup := 0
        cb.Call()
        return
    }
    if IsObject(suggestionTimer) {
        SetTimer(suggestionTimer, 0)
        suggestionTimer := 0
    }
    if IsObject(suggestionTickTimer) {
        SetTimer(suggestionTickTimer, 0)
        suggestionTickTimer := 0
    }
    if IsObject(compareGui) {
        try compareGui.Destroy()
        compareGui := 0
    }
}

OpenLastCleanups(*) {
    global cleanupHistory, overlay
    if (cleanupHistory.Length = 0) {
        overlay.Show("No recent cleanup suggestions", "9CA3AF", 3000)
        return
    }
    ShowSuggestionPopup(1)
}

ShowSuggestionPopup(startIdx := 1) {
    global compareGui, cleanupHistory, ThemedGuis, TextColors, Exempt, cfg, suggestionTimer, suggestionTickTimer

    if (cleanupHistory.Length = 0)
        return

    curIdx := Max(1, Min(cleanupHistory.Length, startIdx))
    staySec := 12 ; >= 9s readable hold time before auto-closing
    remainSec := staySec

    ; Cleanly close any previous popup + cancel its timers
    CloseSuggestionPopup()

    th := GetThemeColors()
    localText := []
    localExempt := []
    TrackColor(ctrl, colorB) {
        TextColors[ctrl.Hwnd] := colorB
        localText.Push(ctrl.Hwnd)
    }
    TrackExempt(ctrl) {
        Exempt[ctrl.Hwnd] := true
        localExempt.Push(ctrl.Hwnd)
    }

    ; WS_EX_NOACTIVATE keeps focus in your app so you can keep typing undisturbed
    g := Gui("+AlwaysOnTop -Caption +ToolWindow +Border +E0x08000000", "Groq STT — Suggested Cleanup")
    g.SetFont("s9", "Segoe UI")

    g.SetFont("s9 bold")
    lblTitle := g.Add("Text", "x14 y10 w240", "Suggested cleanup  (editable)")
    TrackColor(lblTitle, th.dark ? th.accentB : ToBGR("166534"))
    g.SetFont("s8 norm")
    lblHint := g.Add("Text", "x256 y11 w134 Right", "closes in " remainSec "s")
    TrackColor(lblHint, th.dimB)

    g.SetFont("s10 norm")
    edClean := g.Add("Edit", "x14 y32 w376 r3 WantReturn", cleanupHistory[curIdx].text)

    btnDismiss := g.Add("Text", "x14 y108 w64 h28 Center +0x200 +0x100 Background" th.tabBg, "Dismiss")
    btnDismiss.SetFont("s9 c" th.tabFg)
    TrackExempt(btnDismiss)

    btnPrev := g.Add("Text", "x86 y108 w26 h28 Center +0x200 +0x100 Background" th.tabBg, "<")
    btnPrev.SetFont("s9 c" th.tabFg " bold")
    TrackExempt(btnPrev)

    lblPage := g.Add("Text", "x114 y108 w48 h28 Center +0x200", curIdx " / " cleanupHistory.Length)
    lblPage.SetFont("s9")
    TrackColor(lblPage, th.dimB)

    btnNext := g.Add("Text", "x164 y108 w26 h28 Center +0x200 +0x100 Background" th.tabBg, ">")
    btnNext.SetFont("s9 c" th.tabFg " bold")
    TrackExempt(btnNext)

    btnCopy := g.Add("Text", "x218 y108 w76 h28 Center +0x200 +0x100 Background" th.tabBg, "Copy")
    btnCopy.SetFont("s9 c" th.tabFg " bold")
    TrackExempt(btnCopy)

    btnInsert := g.Add("Text", "x302 y108 w88 h28 Center +0x200 +0x100 Background" th.accent, "Insert")
    btnInsert.SetFont("s9 c" th.accentText " bold")
    TrackExempt(btnInsert)

    CleanupAndClose(*) {
        global compareGui, compareCleanup, ThemedGuis, TextColors, Exempt, suggestionTimer, suggestionTickTimer
        compareCleanup := 0
        if IsObject(suggestionTimer) {
            SetTimer(suggestionTimer, 0)
            suggestionTimer := 0
        }
        if IsObject(suggestionTickTimer) {
            SetTimer(suggestionTickTimer, 0)
            suggestionTickTimer := 0
        }
        if IsObject(compareGui) {
            hwnd := compareGui.Hwnd
            if ThemedGuis.Has(hwnd)
                ThemedGuis.Delete(hwnd)
            for h in localText {
                if TextColors.Has(h)
                    TextColors.Delete(h)
            }
            for h in localExempt {
                if Exempt.Has(h)
                    Exempt.Delete(h)
            }
            compareGui.Destroy()
            compareGui := 0
        }
    }

    ResetCountdown() {
        remainSec := staySec
        try lblHint.Value := "closes in " remainSec "s"
        if IsObject(suggestionTimer)
            SetTimer(suggestionTimer, -staySec * 1000)
    }

    TickCountdown() {
        remainSec := Max(0, remainSec - 1)
        try lblHint.Value := "closes in " remainSec "s"
    }

    RefreshView() {
        item := cleanupHistory[curIdx]
        edClean.Value := item.text
        lblPage.Value := curIdx " / " cleanupHistory.Length
        lblTitle.Value := "Suggested cleanup  (" item.time ")"
        ResetCountdown()
    }

    PrevItem(*) {
        if (cleanupHistory.Length <= 1)
            return
        curIdx := (curIdx > 1) ? (curIdx - 1) : cleanupHistory.Length
        RefreshView()
    }

    NextItem(*) {
        if (cleanupHistory.Length <= 1)
            return
        curIdx := (curIdx < cleanupHistory.Length) ? (curIdx + 1) : 1
        RefreshView()
    }

    CopyClean(*) {
        global overlay
        item := cleanupHistory[curIdx]
        chosen := Trim(edClean.Value, " `t`r`n")
        CleanupAndClose()
        if (chosen != "") {
            A_Clipboard := chosen
            AddToHistory(chosen, item.badge " · cleaned")
            overlay.ShowSuccess("Copied · cleaned")
        }
    }

    InsertClean(*) {
        item := cleanupHistory[curIdx]
        chosen := Trim(edClean.Value, " `t`r`n")
        CleanupAndClose()
        if (chosen != "")
            CommitText(chosen, item.badge " · cleaned", item.targetHwnd)
    }

    btnDismiss.OnEvent("Click", CleanupAndClose)
    btnPrev.OnEvent("Click", PrevItem)
    btnNext.OnEvent("Click", NextItem)
    btnCopy.OnEvent("Click", CopyClean)
    btnInsert.OnEvent("Click", InsertClean)
    edClean.OnEvent("Change", (*) => ResetCountdown())
    g.OnEvent("Close", CleanupAndClose)
    g.OnEvent("Escape", CleanupAndClose)

    compareGui := g
    compareCleanup := CleanupAndClose
    suggestionTimer := CleanupAndClose
    suggestionTickTimer := TickCountdown
    ApplyGuiTheme(g, th)
    lblTitle.Value := "Suggested cleanup  (" cleanupHistory[curIdx].time ")"

    ; Position cleanly near bottom-right corner without stealing focus
    g.Show("NoActivate w404 h148 x0 y0 Hide")
    WinGetPos(, , &pw, &ph, g.Hwnd)
    sx := A_ScreenWidth - pw - 22
    sy := A_ScreenHeight - ph - 64
    g.Show("NoActivate x" sx " y" sy)
    SetTimer(suggestionTimer, -staySec * 1000)
    SetTimer(suggestionTickTimer, 1000)
}

NeedsCleanup(text, translated) {
    ; Self-corrections or hesitation fillers
    if RegExMatch(text, "i)\b(um+|uh+|er+|ah+|hmm+|so yeah|you know|basically|wait no|no wait|actually no|i mean|sorry,|scratch that|never mind|let me rephrase|correction)\b")
        return true
    words := StrSplit(Trim(RegExReplace(text, "\s+", " ")), " ").Length
    ; Rough Whisper translations (Tamil -> EN) benefit when >= 4 words
    if (translated && words >= 4)
        return true
    ; Longer English dictations (>= 12 words)
    if (words >= 12)
        return true
    return false
}

PasteText(text) {
    global cfg
    KeyWait("Ctrl", "T0.3")
    KeyWait("Shift", "T0.3")
    KeyWait("Alt", "T0.4")
    KeyWait("Space", "T0.25")

    saved := cfg.restoreClipboard ? ClipboardAll() : ""
    A_Clipboard := text
    if !ClipWait(0.8, 0) {
        if (cfg.restoreClipboard)
            A_Clipboard := saved
        return
    }
    Send("^v")
    if (cfg.restoreClipboard) {
        Sleep(cfg.restoreDelayMs)
        A_Clipboard := saved
    }
}

; ---------------------------------------------------------------------
; Tray Menu
; ---------------------------------------------------------------------
SetupTray() {
    global historyMenu, hotkeyLabel, cfg, wakePaused, localWhisperPid, quotaMenu
    ApplyMenuTheme()
    A_TrayMenu.Delete()
    startLabel := "Start / Stop Recording (" hotkeyLabel ")"
    A_TrayMenu.Add(startLabel, ToggleRecording)
    if (cfg.wakeWordEnabled) {
        wakeLabel := wakePaused ? "Resume Wake Word" : "Pause Wake Word"
        A_TrayMenu.Add(wakeLabel, ToggleWakePause)
        if (wakePaused)
            A_TrayMenu.Check(wakeLabel)
    }
    if (cfg.sttProvider != "groq") {
        localRunning := (localWhisperPid > 0 && ProcessExist(localWhisperPid))
        A_TrayMenu.Add(localRunning ? "Stop Local Whisper (Free VRAM)" : "Start Local Whisper (GPU)", ToggleLocalWhisperServer)
    }
    A_TrayMenu.Add()
    RebuildQuotaMenu()
    A_TrayMenu.Add("Groq Quota (00:00 UTC)", quotaMenu)
    RebuildHistoryMenu()
    A_TrayMenu.Add("Recent History", historyMenu)
    A_TrayMenu.Add("Voice Snippets...", (*) => OpenSettingsGui(5))
    A_TrayMenu.Add()
    A_TrayMenu.Add("Settings...", OpenSettingsGui)
    A_TrayMenu.Add("Reload", (*) => Reload())
    A_TrayMenu.Add("Exit", (*) => ExitApp())
    A_TrayMenu.Default := startLabel
    UpdateTrayTip()
}

AddToHistory(text, badge) {
    global history, maxHistory
    history.InsertAt(1, { text: text, badge: badge, time: FormatTime(, "h:mm tt") })
    while (history.Length > maxHistory)
        history.Pop()
    SaveHistory()
    RebuildHistoryMenu()
}

RebuildHistoryMenu() {
    global history, historyMenu
    historyMenu.Delete()
    if (history.Length = 0) {
        historyMenu.Add("(Empty)", (*) => 0)
        historyMenu.Disable("(Empty)")
        return
    }
    for i, item in history {
        preview := RegExReplace(item.text, "[\r\n\t]+", " ")
        preview := Trim(RegExReplace(preview, " {2,}", " "))
        if (StrLen(preview) > 52)
            preview := SubStr(preview, 1, 51) "…"
        label := i ". [" item.time "] " StrReplace(preview, "&", "&&")
        historyMenu.Add(label, CopyHistoryItem.Bind(i))
    }
    historyMenu.Add()
    historyMenu.Add("Clear History", ClearHistory)
}

CopyHistoryItem(index, *) {
    global history, overlay
    if (index < 1 || index > history.Length)
        return
    A_Clipboard := history[index].text
    overlay.ShowSuccess("Copied #" index " to clipboard")
}

ClearHistory(*) {
    global history
    history := []
    SaveHistory()
    RebuildHistoryMenu()
}

SaveSetting(section, key, val) {
    global configPath
    try {
        if !FileExist(configPath) && FileExist(A_ScriptDir "\config.ini.example")
            FileCopy(A_ScriptDir "\config.ini.example", configPath, 0)
        IniWrite(val, configPath, section, key)
    }
}

SaveOverlayPos(x, y) {
    global cfg
    cfg.overlayX := String(x)
    cfg.overlayY := String(y)
    SaveSetting("General", "OverlayX", cfg.overlayX)
    SaveSetting("General", "OverlayY", cfg.overlayY)
}

UpdateTrayTip() {
    global cfg, hotkeyLabel, wakePaused, rateLimitUntilTick, rateLimitReadyTime, localStatsText
    lines := ["Groq STT  ·  " hotkeyLabel " (" cfg.sttProvider ")"]
    if (cfg.sttProvider != "local") {
        if (rateLimitUntilTick > A_TickCount) {
            remainSec := Ceil((rateLimitUntilTick - A_TickCount) / 1000)
            if (remainSec <= 90)
                lines.Push("Groq: Busy (retry in " FormatCountdown(remainSec) ")")
            else
                lines.Push("Groq: Limit reached (back " rateLimitReadyTime ")")
        } else {
            lines.Push("Groq: Live")
        }
    }
    if (cfg.wakeWordEnabled)
        lines.Push("Voice trigger: " (wakePaused ? "paused" : '"' cfg.wakeWordPhrase '"'))
    if (localStatsText != "")
        lines.Push("Whisper: " localStatsText)
    tip := ""
    for i, ln in lines
        tip .= (i > 1 ? "`n" : "") ln
    A_IconTip := SubStr(tip, 1, 127)
}

FormatHotkey(hk) {
    mods := ""
    k := hk
    while (StrLen(k) > 1 && InStr("^+!#$~*<>", SubStr(k, 1, 1))) {
        ch := SubStr(k, 1, 1)
        if (ch = "^")
            mods .= "Ctrl+"
        else if (ch = "+")
            mods .= "Shift+"
        else if (ch = "!")
            mods .= "Alt+"
        else if (ch = "#")
            mods .= "Win+"
        k := SubStr(k, 2)
    }
    if (RegExMatch(k, "i)^f\d{1,2}$"))
        k := StrUpper(k)
    else if (StrLen(k) = 1)
        k := StrUpper(k)
    else
        k := StrTitle(k)
    return mods k
}

ShowInfoPopup(title, body) {
    static infoGui := 0
    global ThemedGuis, TextColors, Exempt, settingsGui
    if (IsObject(infoGui) && DllCall("IsWindow", "ptr", infoGui.Hwnd)) {
        try infoGui.Destroy()
        infoGui := 0
    }
    th := GetThemeColors()
    localText := []
    localExempt := []
    ownerOpt := (IsObject(settingsGui) && DllCall("IsWindow", "ptr", settingsGui.Hwnd)) ? ("+Owner" settingsGui.Hwnd) : ""
    g := Gui("+AlwaysOnTop -MaximizeBox -MinimizeBox +ToolWindow " ownerOpt, title)
    g.SetFont("s10 bold", "Segoe UI")
    lblT := g.Add("Text", "x20 y16 w360", title)
    TextColors[lblT.Hwnd] := th.dark ? th.accentB : ToBGR("166534")
    localText.Push(lblT.Hwnd)

    g.SetFont("s9 norm", "Segoe UI")
    lblB := g.Add("Text", "x20 y46 w360", body)
    TextColors[lblB.Hwnd] := th.fgB
    localText.Push(lblB.Hwnd)

    btnOk := g.Add("Text", "x290 y+18 w90 h30 Center +0x200 +0x100 Background" th.accent, "Got it")
    btnOk.SetFont("s9 c" th.accentText " bold")
    Exempt[btnOk.Hwnd] := true
    localExempt.Push(btnOk.Hwnd)

    CloseInfo(*) {
        if IsObject(infoGui) {
            hw := infoGui.Hwnd
            if ThemedGuis.Has(hw)
                ThemedGuis.Delete(hw)
            for h in localText
                if TextColors.Has(h)
                    TextColors.Delete(h)
            for h in localExempt
                if Exempt.Has(h)
                    Exempt.Delete(h)
            try infoGui.Destroy()
            infoGui := 0
        }
    }

    btnOk.OnEvent("Click", CloseInfo)
    g.OnEvent("Close", CloseInfo)
    g.OnEvent("Escape", CloseInfo)
    infoGui := g
    ApplyGuiTheme(g, th)
    g.Show("w400 AutoSize Center")
}

OpenConfig(*) {
    global configPath
    if !FileExist(configPath) && FileExist(A_ScriptDir "\config.ini.example")
        FileCopy(A_ScriptDir "\config.ini.example", configPath, 0)
    Run('notepad.exe "' configPath '"')
}

OpenSnippetsFile(*) {
    global snippetsPath
    if !FileExist(snippetsPath) {
        try {
            f := FileOpen(snippetsPath, "w", "UTF-8")
            f.Write("")
            f.Close()
        }
    }
    Run('notepad.exe "' snippetsPath '"')
}

LoadSnippets() {
    global snippetsPath, snippets
    arr := []
    if !FileExist(snippetsPath) {
        snippets := arr
        return
    }
    try {
        raw := FileRead(snippetsPath, "UTF-8")
        for line in StrSplit(raw, "`n", "`r") {
            if (Trim(line) = "")
                continue
            parts := StrSplit(line, "|", , 4)
            if (parts.Length < 4)
                continue
            en := (Trim(parts[1]) = "0") ? 0 : 1
            mode := (StrLower(Trim(parts[2])) = "exact") ? "exact" : "inline"
            trig := Trim(DecodeHistField(parts[3]))
            repl := DecodeHistField(parts[4])
            if (trig = "")
                continue
            arr.Push({ enabled: en, mode: mode, trigger: trig, replacement: repl })
        }
    }
    snippets := arr
}

SaveSnippets(arr) {
    global snippetsPath
    tmpPath := snippetsPath ".tmp"
    bakPath := snippetsPath ".bak"
    try {
        buf := ""
        for item in arr {
            trig := Trim(item.trigger)
            if (trig = "")
                continue
            en := item.enabled ? "1" : "0"
            mode := (item.mode = "exact") ? "exact" : "inline"
            buf .= en "|" mode "|" EncodeHistField(trig) "|" EncodeHistField(item.replacement) "`n"
        }
        f := FileOpen(tmpPath, "w", "UTF-8")
        if !IsObject(f)
            return false
        f.Write(buf)
        f.Close()
        ; Keep backup of last non-empty snippets file before replacing
        if FileExist(snippetsPath) && FileGetSize(snippetsPath) > 0
            try FileCopy(snippetsPath, bakPath, 1)
        FileMove(tmpPath, snippetsPath, 1)
        return true
    } catch {
        try FileDelete(tmpPath)
        return false
    }
}

CloneSnippets(arr) {
    out := []
    for item in arr
        out.Push({ enabled: item.enabled ? 1 : 0, mode: (item.mode = "exact" ? "exact" : "inline"), trigger: item.trigger, replacement: item.replacement })
    return out
}

EscapeRegexLiteral(s) {
    return "\Q" StrReplace(s, "\E", "\E\\E\Q") "\E"
}

ApplySnippets(text, list := 0) {
    global cfg, snippets
    if (!IsObject(list)) {
        if (!cfg.snippetsEnabled)
            return { text: text, count: 0, exactHit: false }
        list := snippets
    }
    trimmed := Trim(text, " `t`r`n")
    if (trimmed = "" || list.Length = 0)
        return { text: text, count: 0, exactHit: false }

    ; Pass 1: exact full-clip match (ignores case and trailing punctuation Whisper adds)
    normFull := StrLower(Trim(RegExReplace(trimmed, "[.!?,;:]+$", "")))
    inlineRules := []
    for item in list {
        if (!item.enabled)
            continue
        trig := Trim(item.trigger)
        if (trig = "")
            continue
        if (StrLower(trig) = normFull)
            return { text: item.replacement, count: 1, exactHit: true }
        if (item.mode != "exact")
            inlineRules.Push({ trig: trig, repl: item.replacement, len: StrLen(trig) })
    }

    if (inlineRules.Length = 0)
        return { text: text, count: 0, exactHit: false }

    ; Sort inline rules longest-trigger-first so "my work email" wins over "my email"
    loop inlineRules.Length {
        i := A_Index
        if (i = 1)
            continue
        cur := inlineRules[i]
        j := i - 1
        while (j >= 1 && inlineRules[j].len < cur.len) {
            inlineRules[j + 1] := inlineRules[j]
            j--
        }
        inlineRules[j + 1] := cur
    }

    ; Pass 2: single-pass placeholder replacement (no recursive expansion or $1 backrefs)
    out := text
    holders := []
    hitCount := 0
    for rule in inlineRules {
        pat := "i)(?<!\w)" EscapeRegexLiteral(rule.trig) "(?!\w)"
        pos := 1
        while RegExMatch(out, pat, &m, pos) {
            holders.Push(rule.repl)
            token := Chr(1) "SNIP_" holders.Length Chr(1)
            out := SubStr(out, 1, m.Pos - 1) token SubStr(out, m.Pos + m.Len)
            pos := m.Pos + StrLen(token)
            hitCount++
        }
    }

    if (hitCount > 0) {
        for idx, val in holders
            out := StrReplace(out, Chr(1) "SNIP_" idx Chr(1), val)
    }

    return { text: out, count: hitCount, exactHit: false }
}

OpenSnippetEditorGui(ownerGui, draftList, editIdx, onDone) {
    global ThemedGuis, TextColors, Exempt
    th := GetThemeColors()
    localText := []
    localExempt := []
    TrackC(ctrl, colB) {
        TextColors[ctrl.Hwnd] := colB
        localText.Push(ctrl.Hwnd)
    }
    TrackE(ctrl) {
        Exempt[ctrl.Hwnd] := true
        localExempt.Push(ctrl.Hwnd)
    }

    isNew := (editIdx < 1 || editIdx > draftList.Length)
    initTrig := isNew ? "" : draftList[editIdx].trigger
    initRepl := isNew ? "" : draftList[editIdx].replacement
    initMode := isNew ? "inline" : draftList[editIdx].mode
    initEn := isNew ? 1 : (draftList[editIdx].enabled ? 1 : 0)

    dlg := Gui("-MaximizeBox -MinimizeBox +Owner" ownerGui.Hwnd, isNew ? "New Voice Snippet" : "Edit Voice Snippet")
    dlg.SetFont("s9 bold", "Segoe UI")
    dlg.Add("Text", "x20 y16 w420", "Trigger phrase (spoken)")
    dlg.SetFont("s10 norm", "Segoe UI")
    edTrig := dlg.Add("Edit", "x20 y38 w420 h26", initTrig)
    try DllCall("user32\SendMessageW", "ptr", edTrig.Hwnd, "uint", 0x1501, "ptr", 1, "str", "e.g. my calendar")

    dlg.SetFont("s8 norm", "Segoe UI")
    lblErr := dlg.Add("Text", "x20 y66 w420 h16", "")
    TrackC(lblErr, th.errB)

    dlg.SetFont("s9 bold", "Segoe UI")
    dlg.Add("Text", "x20 y86 w420", "Replacement text")
    dlg.SetFont("s9 norm", "Segoe UI")
    edRepl := dlg.Add("Edit", "x20 y108 w420 h108 Multi WantReturn VScroll", initRepl)

    lblMode := dlg.Add("Text", "x20 y228 w48 h22 +0x200", "Match:")
    TrackC(lblMode, th.dimB)
    rAny := dlg.Add("Radio", "x72 y228 w92 h22 Checked" (initMode != "exact" ? "1" : "0"), "Anywhere")
    rExact := dlg.Add("Radio", "x168 y228 w124 h22 Checked" (initMode = "exact" ? "1" : "0"), "Exact clip only")
    cbEn := dlg.Add("CheckBox", "x356 y228 w84 h22 Checked" (initEn ? "1" : "0"), "Enabled")

    prevLine := dlg.Add("Text", "x20 y260 w420 h1 Background" th.line)
    TrackE(prevLine)
    dlg.SetFont("s8 norm", "Segoe UI")
    lblPrevHdr := dlg.Add("Text", "x20 y268 w420", "Preview")
    TrackC(lblPrevHdr, th.dimB)
    dlg.SetFont("s9 norm", "Segoe UI")
    lblPrev := dlg.Add("Text", "x20 y286 w420 h36", "")
    TrackC(lblPrev, th.fgB)

    fLine := dlg.Add("Text", "x20 y332 w420 h1 Background" th.line)
    TrackE(fLine)

    btnDel := dlg.Add("Text", "x20 y346 w86 h32 Center +0x200 +0x100 +Border Background" th.tabBg, "Delete")
    btnDel.SetFont("s9 c" th.err)
    TrackE(btnDel)
    btnDel.Visible := !isNew

    btnCancel := dlg.Add("Text", "x238 y346 w90 h32 Center +0x200 +0x100 +Border Background" th.tabBg, "Cancel")
    btnCancel.SetFont("s9 c" th.tabFg)
    TrackE(btnCancel)

    btnSave := dlg.Add("Text", "x336 y346 w104 h32 Center +0x200 +0x100 Background" th.accent, "Save Snippet")
    btnSave.SetFont("s9 c" th.accentText " bold")
    TrackE(btnSave)

    UpdatePrev(*) {
        t := Trim(edTrig.Value)
        if (t = "")
            t := "my phrase"
        r := StrReplace(StrReplace(edRepl.Value, "`r`n", " ↵ "), "`n", " ↵ ")
        if (r = "")
            r := "(replacement)"
        if (StrLen(r) > 78)
            r := SubStr(r, 1, 77) "…"
        lblPrev.Value := rExact.Value
            ? '"' t '"  ->  ' r
            : '"...said ' t ' here..."  ->  "...said ' r ' here..."'
        lblErr.Value := ""
    }

    closed := false
    CloseDlg(result := 0, *) {
        if (closed)
            return
        closed := true
        hw := dlg.Hwnd
        if ThemedGuis.Has(hw)
            ThemedGuis.Delete(hw)
        for h in localText
            if TextColors.Has(h)
                TextColors.Delete(h)
        for h in localExempt
            if Exempt.Has(h)
                Exempt.Delete(h)
        try ownerGui.Opt("-Disabled")
        try dlg.Destroy()
        try WinActivate("ahk_id " ownerGui.Hwnd)
        if (result && HasMethod(onDone, "Call"))
            onDone.Call(result)
    }

    SaveClick(*) {
        trig := Trim(edTrig.Value)
        repl := edRepl.Value
        if (trig = "") {
            lblErr.Value := "Trigger phrase cannot be empty."
            edTrig.Focus()
            return
        }
        if (Trim(repl) = "") {
            lblErr.Value := "Replacement text cannot be empty."
            edRepl.Focus()
            return
        }
        lowTrig := StrLower(trig)
        for i, item in draftList {
            if (i != editIdx && StrLower(Trim(item.trigger)) = lowTrig) {
                lblErr.Value := 'Trigger "' trig '" already exists.'
                edTrig.Focus()
                return
            }
        }
        mode := rExact.Value ? "exact" : "inline"
        item := { enabled: cbEn.Value ? 1 : 0, mode: mode, trigger: trig, replacement: repl }
        if (isNew) {
            draftList.Push(item)
            CloseDlg({ action: "save", idx: draftList.Length })
        } else {
            draftList[editIdx] := item
            CloseDlg({ action: "save", idx: editIdx })
        }
    }

    DelClick(*) {
        if (isNew)
            return
        draftList.RemoveAt(editIdx)
        CloseDlg({ action: "delete", idx: editIdx })
    }

    edTrig.OnEvent("Change", UpdatePrev)
    edRepl.OnEvent("Change", UpdatePrev)
    rAny.OnEvent("Click", UpdatePrev)
    rExact.OnEvent("Click", UpdatePrev)
    btnSave.OnEvent("Click", SaveClick)
    btnDel.OnEvent("Click", DelClick)
    btnCancel.OnEvent("Click", (*) => CloseDlg(0))
    dlg.OnEvent("Close", (*) => CloseDlg(0))
    dlg.OnEvent("Escape", (*) => CloseDlg(0))

    UpdatePrev()
    SetWinIcon(dlg)
    ApplyGuiTheme(dlg, th)
    try ownerGui.Opt("+Disabled")
    ownerGui.GetPos(&ox, &oy, &ow, &oh)
    dx := ox + Round((ow - 460) / 2)
    dy := oy + Round((oh - 392) / 2)
    dlg.Show("x" dx " y" dy " w460 h392")
    edTrig.Focus()
}

IsDarkTheme() {
    try return RegRead("HKCU\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme") = 0
    return true
}

ToBGR(hex) => ((Integer("0x" SubStr(hex, 1, 2))) | (Integer("0x" SubStr(hex, 3, 2)) << 8) | (Integer("0x" SubStr(hex, 5,
    2)) << 16))

NormalizeHexColor(raw, fallback := "4DFF7F") {
    s := StrUpper(Trim(String(raw)))
    if (SubStr(s, 1, 1) = "#")
        s := SubStr(s, 2)
    return RegExMatch(s, "^[0-9A-F]{6}$") ? s : fallback
}

GetAccentTextColor(hex) {
    hex := NormalizeHexColor(hex)
    r := Integer("0x" SubStr(hex, 1, 2))
    g := Integer("0x" SubStr(hex, 3, 2))
    b := Integer("0x" SubStr(hex, 5, 2))
    lum := (0.299 * r + 0.587 * g + 0.114 * b)
    return (lum >= 140) ? "0F0F0F" : "FFFFFF"
}

GetThemeColors() {
    global BrushCache, cfg
    dark := IsDarkTheme()
    acc := NormalizeHexColor(cfg.accentColor)
    accTxt := GetAccentTextColor(acc)
    t := dark
        ? { bg: "161616", fg: "F2F2F2", ctl: "222226", dim: "A0A0AA", line: "3C3C44", tabBg: "32323A", tabFg: "ECECEC",
            accent: acc, accentText: accTxt, err: "F87171" }
            : { bg: "FFFFFF", fg: "1A1A1A", ctl: "FFFFFF", dim: "6B6B6B", line: "E2E2E2", tabBg: "EFEFEF", tabFg: "333333",
                accent: acc, accentText: accTxt, err: "B91C1C" }
    t.dark := dark
    t.bgB := ToBGR(t.bg)
    t.fgB := ToBGR(t.fg)
    t.ctlB := ToBGR(t.ctl)
    t.dimB := ToBGR(t.dim)
    t.accentB := ToBGR(t.accent)
    t.errB := ToBGR(t.err)
    key := dark ? "d" : "l"
    if !BrushCache.Has(key)
        BrushCache[key] := { bg: DllCall("CreateSolidBrush", "uint", t.bgB, "ptr"), ctl: DllCall("CreateSolidBrush",
            "uint", t.ctlB, "ptr") }
    t.brBg := BrushCache[key].bg
    t.brCtl := BrushCache[key].ctl
    return t
}

ThemeCtlColor(wParam, lParam, msg, hwnd) {
    global ThemedGuis, Exempt, TextColors
    if (!ThemedGuis.Has(hwnd) || Exempt.Has(lParam))
        return
    th := ThemedGuis[hwnd]
    special := TextColors.Has(lParam)
    if (!th.dark && !special)
        return
    isEdit := (msg = 0x133 || msg = 0x134)
    DllCall("SetTextColor", "ptr", wParam, "uint", special ? TextColors[lParam] : th.fgB)
    DllCall("SetBkColor", "ptr", wParam, "uint", isEdit ? th.ctlB : th.bgB)
    return isEdit ? th.brCtl : th.brBg
}

ApplyMenuTheme() {
    try {
        hUx := DllCall("GetModuleHandleW", "str", "uxtheme.dll", "ptr")
        if !hUx
            hUx := DllCall("LoadLibraryW", "str", "uxtheme.dll", "ptr")
        if !hUx
            return
        ; Undocumented Win10 1903+/Win11 uxtheme ordinals:
        ; #135 SetPreferredAppMode (1=AllowDark, 2=ForceDark, 3=ForceLight), #136 FlushMenuThemes
        mode := IsDarkTheme() ? 2 : 3
        pSetMode := DllCall("GetProcAddress", "ptr", hUx, "ptr", 135, "ptr")
        pFlush := DllCall("GetProcAddress", "ptr", hUx, "ptr", 136, "ptr")
        if pSetMode
            DllCall(pSetMode, "int", mode, "int")
        if pFlush
            DllCall(pFlush)
    }
}

ApplyGuiTheme(g, th) {
    global ThemedGuis
    ThemedGuis[g.Hwnd] := th
    g.BackColor := th.bg
    v := th.dark ? 1 : 0
    try DllCall("dwmapi\DwmSetWindowAttribute", "ptr", g.Hwnd, "int", 20, "int*", v, "int", 4)
    if (!th.dark)
        return
    for hwnd, c in g {
        switch c.Type {
            case "Edit", "DDL", "DropDownList", "ComboBox", "Hotkey", "ListBox":
                try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "str", "DarkMode_CFD", "ptr", 0)
            case "Button":
                try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "str", "DarkMode_Explorer", "ptr", 0)
            case "ListView":
                try c.Opt("+Background" th.ctl " c" th.fg)
                try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "str", "DarkMode_Explorer", "ptr", 0)
            case "CheckBox", "Radio":
                try DllCall("uxtheme\SetWindowTheme", "ptr", hwnd, "str", "", "str", "")
        }
    }
}

GetModelCostHint(model) {
    switch StrLower(Trim(model)) {
        case "whisper-large-v3-turbo":
            return "$0.04/hr audio  (free tier: $0)"
        case "whisper-large-v3":
            return "$0.111/hr audio  (free tier: $0)"
        case "qwen/qwen3.8-27b":
            return "$0.80 in / $4.00 out per 1M tok  (free tier: $0 · preview)"
        case "openai/gpt-oss-20b":
            return "$0.075 in / $0.30 out per 1M tok  (free tier: $0 · 100 req/day)"
        case "openai/gpt-oss-120b":
            return "$0.15 in / $0.60 out per 1M tok  (free tier: $0)"
        default:
            return Trim(model) != "" ? "Custom model — check groq.com/pricing" : ""
    }
}

FormatMsLive(raw) {
    s := Trim(String(raw))
    if (s = "")
        return "= 0 min"
    ms := 0
    try ms := Integer(s)
    catch
        return ""
    if (ms < 0)
        return ""
    if (ms = 0)
        return "= 0 s (0 min)"
    if (ms < 1000)
        return Format("= {:.2f} s ({:.3f} min)", ms / 1000, ms / 60000)
    if (ms < 60000)
        return Format("= {:.2f} s ({:.2f} min)", ms / 1000, ms / 60000)
    return Format("= {:.2f} min", ms / 60000)
}

FormatSecLive(raw) {
    s := Trim(String(raw))
    if (s = "")
        return "= 0 min"
    sec := 0
    try sec := Integer(s)
    catch
        return ""
    if (sec < 0)
        return ""
    if (sec = 0)
        return "= 0 min"
    if (sec < 60)
        return Format("= {:.2f} min ({} s)", sec / 60, sec)
    m := sec // 60
    r := Mod(sec, 60)
    return Format("= {}m {:02d}s ({:.1f} min)", m, r, sec / 60)
}

GrabNewControls(g, seen) {
    list := []
    for hwnd, c in g {
        if !seen.Has(hwnd) {
            seen[hwnd] := true
            list.Push(c)
        }
    }
    return list
}

InitAppIcon() {
    global iconPath, tmpDir
    if (A_IsCompiled)
        return
    srcPng := tmpDir "\wave-sound.png"
    if FileExist(srcPng) {
        try {
            f := FileOpen(srcPng, "r")
            pngLen := f.Length
            pngBuf := Buffer(pngLen)
            f.RawRead(pngBuf, pngLen)
            f.Close()

            ; Read real PNG width/height from IHDR chunk (big-endian uint32 at offsets 16 and 20)
            w := 32, h := 32
            if (pngLen >= 24 && StrGet(pngBuf.Ptr + 12, 4, "CP0") = "IHDR") {
                w := (NumGet(pngBuf, 16, "uchar") << 24) | (NumGet(pngBuf, 17, "uchar") << 16) | (NumGet(pngBuf, 18, "uchar") << 8) | NumGet(pngBuf, 19, "uchar")
                h := (NumGet(pngBuf, 20, "uchar") << 24) | (NumGet(pngBuf, 21, "uchar") << 16) | (NumGet(pngBuf, 22, "uchar") << 8) | NumGet(pngBuf, 23, "uchar")
            }

            ; Wrap PNG in a standard 22-byte Windows ICO container (0 = 256px)
            ico := Buffer(22 + pngLen, 0)
            NumPut("ushort", 0, ico, 0)
            NumPut("ushort", 1, ico, 2)
            NumPut("ushort", 1, ico, 4)
            NumPut("uchar", w >= 256 ? 0 : w, ico, 6)
            NumPut("uchar", h >= 256 ? 0 : h, ico, 7)
            NumPut("ushort", 1, ico, 10)
            NumPut("ushort", 32, ico, 12)
            NumPut("uint", pngLen, ico, 14)
            NumPut("uint", 22, ico, 18)
            DllCall("kernel32\RtlMoveMemory", "ptr", ico.Ptr + 22, "ptr", pngBuf.Ptr, "uptr", pngLen)

            out := FileOpen(iconPath, "w")
            out.RawWrite(ico, ico.Size)
            out.Close()
        }
    }
    if FileExist(iconPath)
        try TraySetIcon(iconPath)
}

SetWinIcon(g) {
    global iconPath
    if !FileExist(iconPath)
        return
    for pair in [[0, 16], [1, 32]] {
        px := Round(pair[2] * A_ScreenDPI / 96)
        h := DllCall("LoadImage", "ptr", 0, "str", iconPath, "uint", 1, "int", px, "int", px, "uint", 0x10, "ptr")
        if h
            DllCall("SendMessage", "ptr", g.Hwnd, "uint", 0x80, "ptr", pair[1], "ptr", h)
    }
}

OpenSettingsGui(initialTab := 1, *) {
    static opening := false
    global settingsGui, cfg, envPath, hotkeyLabel, TextColors, Exempt, ThemedGuis, snippets
    if (opening)
        return
    if (IsObject(settingsGui) && DllCall("IsWindow", "ptr", settingsGui.Hwnd)) {
        try {
            settingsGui.Show()
            WinActivate("ahk_id " settingsGui.Hwnd)
        }
        return
    }
    if (existing := WinExist("Groq STT — Settings")) {
        try {
            WinRestore("ahk_id " existing)
            WinActivate("ahk_id " existing)
        }
        return
    }
    opening := true
    try {

    th := GetThemeColors()
    localText := []
    localExempt := []
    TrackColor(ctrl, colorB) {
        TextColors[ctrl.Hwnd] := colorB
        localText.Push(ctrl.Hwnd)
    }
    TrackExempt(ctrl) {
        Exempt[ctrl.Hwnd] := true
        localExempt.Push(ctrl.Hwnd)
    }

    g := Gui("-MaximizeBox", "Groq STT — Settings")
    settingsGui := g
    g.SetFont("s10", "Segoe UI")

    ; ---- Header ----
    if (A_IsCompiled) {
        try g.Add("Picture", "x20 y14 w38 h38 Icon1", A_ScriptFullPath)
    } else if FileExist(iconPath) {
        try g.Add("Picture", "x20 y14 w38 h38", iconPath)
    }
    g.SetFont("s15 bold", "Segoe UI")
    g.Add("Text", "x66 y12 w380", "Groq STT")
    g.SetFont("s9 norm", "Segoe UI")
    sub := g.Add("Text", "x67 y40 w430", "Speech-to-text for Windows  ·  English + Tamil auto-translate")
    TrackColor(sub, th.dimB)
    g.SetFont("s10", "Segoe UI")

    ; ---- Block Tab Strip (Contextool style) ----
    tabNames := ["General", "Models", "Audio && Wake", "Local Whisper", "Snippets"]
    tabW := 112
    gap := 4
    labels := []
    tx := 20
    for i, nm in tabNames {
        w := (i = tabNames.Length) ? (600 - tx) : tabW
        t := g.Add("Text", "x" tx " y68 w" w " h34 Center +0x200 +0x100 Background" th.tabBg, nm)
        t.SetFont("c" th.tabFg " norm")
        TrackExempt(t)
        labels.Push(t)
        tx += w + gap
    }
    topLine := g.Add("Text", "x20 y112 w580 h1 Background" th.line)
    TrackExempt(topLine)

    seen := Map()
    for hwnd, c in g
        seen[hwnd] := true
    groups := []
    infoBtns := []
    infoAccentFg := th.dark ? th.accent : "166534"
    TrackInfoBtn(btn) {
        btn.SetFont("s8 bold c" infoAccentFg)
        TrackExempt(btn)
        infoBtns.Push(btn)
    }

    ; ---- Tab 1: General ----
    g.SetFont("s10 bold")
    g.Add("Text", "x22 y132 w200", "Toggle Hotkey")
    g.SetFont("s10 norm")
    edHotkey := g.Add("Edit", "x22 y158 w170", cfg.hotkey)
    g.SetFont("s9 norm")
    hkHint := g.Add("Text", "x204 y162 w310", "! Alt   ^ Ctrl   + Shift   # Win   (e.g. f9, !Space)")
    TrackColor(hkHint, th.dimB)
    g.SetFont("s10 norm")

    cbAutoPaste := g.Add("Checkbox", "x22 y204 w420 Checked" (cfg.autoPaste ? 1 : 0),
    "Auto-paste transcribed text at cursor")
    cbRestore := g.Add("Checkbox", "x22 y234 w420 Checked" (cfg.restoreClipboard ? 1 : 0),
    "Restore previous clipboard after pasting")
    cbOverlay := g.Add("Checkbox", "x22 y264 w330 Checked" (cfg.showOverlay ? 1 : 0),
    "Show floating status overlay (drag to move)")
    btnResetPos := g.Add("Text", "x468 y259 w130 h30 Center +0x200 +0x100 +Border Background" th.tabBg, "Reset Position")
    btnResetPos.SetFont("s9 c" th.tabFg)
    TrackExempt(btnResetPos)
    btnResetPos.OnEvent("Click", (*) => (overlay.ResetPosition(), overlay.ShowSuccess("Overlay position reset")))

    sep1 := g.Add("Text", "x22 y302 w576 h1 Background" th.line)
    TrackExempt(sep1)

    g.SetFont("s9 norm")
    lblRD := g.Add("Text", "x22 y318 w108", "Restore delay (ms)")
    TrackColor(lblRD, th.dimB)
    btnRDInfo := g.Add("Text", "x132 y318 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnRDInfo)
    btnRDInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Restore delay (ms)",
        "How long to wait after sending Ctrl+V before restoring your previous clipboard contents (when 'Restore previous clipboard' is enabled).`n`n"
        . "• Default: 120 ms (0.12 s).`n"
        . "• Tip: Increase to 200–300 ms if slow apps occasionally paste your old clipboard text instead of the transcription."
    ))

    lblMin := g.Add("Text", "x220 y318 w92", "Min record (ms)")
    TrackColor(lblMin, th.dimB)
    btnMinRecInfo := g.Add("Text", "x314 y318 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnMinRecInfo)
    btnMinRecInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Min record (ms)",
        "Minimum recording length required before audio is sent for transcription.`n`n"
        . "• Recordings shorter than this are discarded ('Too short — discarded') to prevent accidental hotkey taps from using quota.`n"
        . "• Default: 350 ms (0.35 s)."
    ))

    lblMax := g.Add("Text", "x418 y318 w98", "Max record (sec)")
    TrackColor(lblMax, th.dimB)
    btnMaxRecInfo := g.Add("Text", "x518 y318 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnMaxRecInfo)
    btnMaxRecInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Max record (sec)",
        "Maximum length for a manual hotkey recording (10–600 seconds) before it automatically stops and processes.`n`n"
        . "• Default: 600 s (10 minutes).`n"
        . "• Hands-free wake-word recordings use their own 'Max (sec)' limit in the Audio & Wake tab."
    ))
    g.SetFont("s10 norm")
    edRestoreMs := g.Add("Edit", "x22 y338 w178 Number", cfg.restoreDelayMs)
    edMinMs := g.Add("Edit", "x220 y338 w178 Number", cfg.minRecordMs)
    edMaxSec := g.Add("Edit", "x418 y338 w180 Number", cfg.maxRecordSec)

    g.SetFont("s8 norm")
    hintRD := g.Add("Text", "x22 y366 w178", FormatMsLive(cfg.restoreDelayMs))
    TrackColor(hintRD, th.dimB)
    hintMin := g.Add("Text", "x220 y366 w178", FormatMsLive(cfg.minRecordMs))
    TrackColor(hintMin, th.dimB)
    hintMax := g.Add("Text", "x418 y366 w180", FormatSecLive(cfg.maxRecordSec))
    TrackColor(hintMax, th.dimB)
    g.SetFont("s10 norm")

    edRestoreMs.OnEvent("Change", (*) => (hintRD.Value := FormatMsLive(edRestoreMs.Value)))
    edMinMs.OnEvent("Change", (*) => (hintMin.Value := FormatMsLive(edMinMs.Value)))
    edMaxSec.OnEvent("Change", (*) => (hintMax.Value := FormatSecLive(edMaxSec.Value)))

    sepOp := g.Add("Text", "x22 y398 w576 h1 Background" th.line)
    TrackExempt(sepOp)
    g.SetFont("s9 norm")
    lblOp := g.Add("Text", "x22 y414 w150", "Overlay Opacity (80–255)")
    TrackColor(lblOp, th.dimB)
    btnOpInfo := g.Add("Text", "x174 y414 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnOpInfo)
    btnOpInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Overlay Opacity (80–255)",
        "Controls how solid or see-through the floating status overlay is (Windows alpha value).`n`n"
        . "• 80 = very translucent (~31% solid).`n"
        . "• 185 = default (~73% solid).`n"
        . "• 255 = completely solid (100%)."
    ))
    g.SetFont("s10 norm")
    edOpacity := g.Add("Edit", "x22 y434 w110 Number", cfg.overlayOpacity)
    g.SetFont("s8 norm")
    opHint := g.Add("Text", "x144 y440 w360", Format("= {}% solid  (80 = translucent, 255 = solid)", Round(cfg.overlayOpacity * 100 / 255)))
    TrackColor(opHint, th.dimB)
    edOpacity.OnEvent("Change", (*) => (opHint.Value := (SafeInt(edOpacity.Value, 185) >= 80 && SafeInt(edOpacity.Value, 185) <= 255) ? Format("= {}% solid  (80 = translucent, 255 = solid)", Round(SafeInt(edOpacity.Value, 185) * 100 / 255)) : "Range: 80–255"))
    g.SetFont("s10 norm")

    sepAcc := g.Add("Text", "x22 y476 w576 h1 Background" th.line)
    TrackExempt(sepAcc)
    g.SetFont("s9 norm")
    lblAcc := g.Add("Text", "x22 y490 w240", "Accent Color")
    TrackColor(lblAcc, th.dimB)
    accentHexLabel := g.Add("Text", "x450 y490 w148 Right", "#" NormalizeHexColor(cfg.accentColor))
    TrackColor(accentHexLabel, th.dimB)
    g.SetFont("s10 norm")

    accentChoices := ["FFC857", "FF6B4A", "FF5EA8", "D95DF7", "9A6BFA", "5B8FF9", "56CCF2", "4DE0B2", "4DFF7F"]
    chosenAccent := NormalizeHexColor(cfg.accentColor)
    swatchRings := []
    swatchDots := []
    activeTabIdx := 1

    SelectAccent(hex, *) {
        chosenAccent := NormalizeHexColor(hex)
        accentHexLabel.Value := "#" chosenAccent
        th.accent := chosenAccent
        th.accentText := GetAccentTextColor(chosenAccent)
        th.accentB := ToBGR(chosenAccent)
        for j, rng in swatchRings {
            isSel := (accentChoices[j] = chosenAccent)
            rng.Opt("+Background" (isSel ? "FFFFFF" : th.line))
            rng.Redraw()
            swatchDots[j].Redraw()
        }
        for j, lb in labels {
            if (j = activeTabIdx) {
                lb.Opt("+Background" th.accent)
                lb.SetFont("c" th.accentText " bold")
            } else {
                lb.Opt("+Background" th.tabBg)
                lb.SetFont("c" th.tabFg " norm")
            }
            lb.Redraw()
        }
        btnSave.Opt("+Background" th.accent)
        btnSave.SetFont("c" th.accentText " bold")
        btnSave.Redraw()
        if (IsSet(btnNewSnip)) {
            btnNewSnip.Opt("+Background" th.accent)
            btnNewSnip.SetFont("s9 c" th.accentText " bold")
            btnNewSnip.Redraw()
        }
        infoAccentFg := th.dark ? th.accent : "166534"
        for ib in infoBtns {
            ib.SetFont("s8 bold c" infoAccentFg)
            ib.Redraw()
        }
        if (keyOk) {
            TextColors[lblKey.Hwnd] := th.dark ? th.accentB : ToBGR("166534")
            lblKey.Redraw()
        }
    }

    sx := 22
    sy := 516
    for i, hex in accentChoices {
        dot := g.Add("Text", "x" (sx + 4) " y" (sy + 4) " w28 h28 +0x100 +0x04000000 Background" hex, "")
        TrackExempt(dot)

        ring := g.Add("Text", "x" sx " y" sy " w36 h36 +0x100 +0x04000000 Background" (hex = chosenAccent ? "FFFFFF" : th.line), "")
        TrackExempt(ring)

        dot.OnEvent("Click", SelectAccent.Bind(hex))
        ring.OnEvent("Click", SelectAccent.Bind(hex))
        swatchDots.Push(dot)
        swatchRings.Push(ring)
        sx += 46
    }
    groups.Push(GrabNewControls(g, seen))

    ; ---- Tab 2: Models & Translation ----
    g.SetFont("s10 bold")
    g.Add("Text", "x22 y132 w278", "Primary Model (auto-detect)")
    g.SetFont("s10 norm")
    cbPrimary := g.Add("ComboBox", "x22 y158 w278", ["whisper-large-v3-turbo", "whisper-large-v3"])
    cbPrimary.Text := cfg.primaryModel
    g.SetFont("s8 norm")
    costPrimary := g.Add("Text", "x22 y186 w278", GetModelCostHint(cfg.primaryModel))
    TrackColor(costPrimary, th.dimB)

    g.SetFont("s10 bold")
    g.Add("Text", "x320 y132 w278", "Fallback Model (translation)")
    g.SetFont("s10 norm")
    cbFallback := g.Add("ComboBox", "x320 y158 w278", ["whisper-large-v3", "whisper-large-v3-turbo"])
    cbFallback.Text := cfg.fallbackModel
    g.SetFont("s8 norm")
    costFallback := g.Add("Text", "x320 y186 w278", GetModelCostHint(cfg.fallbackModel))
    TrackColor(costFallback, th.dimB)

    cbPrimary.OnEvent("Change", (*) => (costPrimary.Value := GetModelCostHint(cbPrimary.Text)))
    cbFallback.OnEvent("Change", (*) => (costFallback.Value := GetModelCostHint(cbFallback.Text)))

    g.SetFont("s10 norm")
    cbAlwaysTr := g.Add("Checkbox", "x22 y214 w576 Checked" (cfg.alwaysTranslate ? 1 : 0),
    "Always translate via fallback model (skip auto-detect)")

    g.SetFont("s10 bold")
    g.Add("Text", "x22 y244 w260", "Translation Prompt")
    g.SetFont("s9 norm")
    edPrompt := g.Add("Edit", "x22 y268 w576 r3 WantReturn", cfg.translatePrompt)

    g.SetFont("s9 norm")
    lblTo := g.Add("Text", "x22 y334 w140", "HTTP Timeout (sec)")
    TrackColor(lblTo, th.dimB)
    g.SetFont("s10 norm")
    edTimeout := g.Add("Edit", "x22 y352 w90 Number", cfg.timeoutMs // 1000)
    g.SetFont("s8 norm")
    hintTo := g.Add("Text", "x120 y358 w180", FormatSecLive(cfg.timeoutMs // 1000))
    TrackColor(hintTo, th.dimB)
    g.SetFont("s10 norm")
    edTimeout.OnEvent("Change", (*) => (hintTo.Value := FormatSecLive(edTimeout.Value)))

    sepCl := g.Add("Text", "x22 y388 w576 h1 Background" th.line)
    TrackExempt(sepCl)
    cbAutoCleanup := g.Add("Checkbox", "x22 y398 w576 Checked" (cfg.autoCleanup ? 1 : 0),
    "Show cleanup suggestion popup (always pastes raw text first)")
    g.SetFont("s9 norm")
    lblClMod := g.Add("Text", "x22 y424 w220", "Cleanup Model")
    TrackColor(lblClMod, th.dimB)
    g.SetFont("s10 norm")
    cbCleanupModel := g.Add("ComboBox", "x22 y442 w278", ["qwen/qwen3.8-27b", "openai/gpt-oss-20b", "openai/gpt-oss-120b"])
    cbCleanupModel.Text := cfg.cleanupModel
    g.SetFont("s8 norm")
    costCleanup := g.Add("Text", "x312 y447 w286", GetModelCostHint(cfg.cleanupModel))
    TrackColor(costCleanup, th.dimB)
    g.SetFont("s9 norm")
    lblClPr := g.Add("Text", "x22 y474 w260", "Cleanup Prompt")
    TrackColor(lblClPr, th.dimB)
    g.SetFont("s9 norm")
    edCleanupPrompt := g.Add("Edit", "x22 y492 w576 r4 WantReturn", cfg.cleanupPrompt)
    g.SetFont("s10 norm")
    cbCleanupModel.OnEvent("Change", (*) => (costCleanup.Value := GetModelCostHint(cbCleanupModel.Text)))
    groups.Push(GrabNewControls(g, seen))

    ; ---- Tab 3: Audio & API Key ----
    g.SetFont("s10 bold")
    g.Add("Text", "x22 y132 w300", "Silent-Mic Guard")
    g.SetFont("s10 norm")
    g.Add("Text", "x22 y162 w220", "Silence peak threshold (0 = off):")
    edSilence := g.Add("Edit", "x248 y158 w90 Number", cfg.silencePeakThreshold)
    g.SetFont("s9 norm")
    silHint := g.Add("Text", "x22 y194 w576",
        "Skips pure digital silence / muted mics on 16-bit PCM WAV (range 0–32767).")
    TrackColor(silHint, th.dimB)

    sep2 := g.Add("Text", "x22 y228 w576 h1 Background" th.line)
    TrackExempt(sep2)

    g.SetFont("s10 bold")
    g.Add("Text", "x22 y246 w300", "Groq API Key (.env)")
    g.SetFont("s9 norm")
    keyHelp := g.Add("Text", "x22 y274 w420", "Stored locally in .env — never committed or logged.")
    TrackColor(keyHelp, th.dimB)
    btnGetKey := g.Add("Text", "x468 y266 w130 h30 Center +0x200 +0x100 +Border Background" th.tabBg, "Get a free key")
    btnGetKey.SetFont("s9 c" th.tabFg)
    TrackExempt(btnGetKey)
    btnGetKey.OnEvent("Click", (*) => Run("https://console.groq.com/keys"))

    keyOk := (cfg.apiKey != "")
    keyStatus := keyOk
        ? ("Loaded  (" SubStr(cfg.apiKey, 1, 4) "…" SubStr(cfg.apiKey, -4) ")")
            : "Missing — add GROQ_API_KEY in .env"
    g.SetFont("s10 bold")
    lblKey := g.Add("Text", "x22 y314 w420", keyStatus)
    TrackColor(lblKey, keyOk ? (th.dark ? th.accentB : ToBGR("166534")) : th.errB)
    g.SetFont("s10 norm")
    btnEnv := g.Add("Text", "x468 y308 w130 h30 Center +0x200 +0x100 +Border Background" th.tabBg, "Edit .env")
    btnEnv.SetFont("s9 c" th.tabFg)
    TrackExempt(btnEnv)
    btnEnv.OnEvent("Click", (*) => Run('notepad.exe "' envPath '"'))

    sepWake := g.Add("Text", "x22 y352 w576 h1 Background" th.line)
    TrackExempt(sepWake)

    g.SetFont("s10 bold")
    g.Add("Text", "x22 y364 w300", "Hands-Free Wake Word (Beta)")
    g.SetFont("s10 norm")
    cbWakeEn := g.Add("Checkbox", "x22 y388 w576 Checked" (cfg.wakeWordEnabled ? 1 : 0),
        "Enable wake word via Windows SAPI (opt-in; F9 / hotkey unchanged)")
    g.SetFont("s9 norm")
    lblWkP := g.Add("Text", "x22 y414 w78", "Wake phrase")
    TrackColor(lblWkP, th.dimB)
    btnWkPInfo := g.Add("Text", "x102 y414 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnWkPInfo)
    btnWkPInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Wake Phrase",
        "The spoken phrase that starts hands-free recording via Windows SAPI (100% offline, zero Groq quota used while idle).`n`n"
        . "• Default: start typing`n"
        . "• Tip: Pick a 2-word phrase you don't say often in normal conversation."
    ))

    lblWkSil := g.Add("Text", "x190 y414 w74", "Silence (ms)")
    TrackColor(lblWkSil, th.dimB)
    btnSilInfo := g.Add("Text", "x266 y414 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnSilInfo)
    btnSilInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Silence (ms) — Auto-Stop Delay",
        "How long to wait after you stop speaking before automatically ending the clip and transcribing (500–10000 ms).`n`n"
        . "• 1500 ms (1.5 s): Fast stop for short replies.`n"
        . "• 2000–2500 ms: Safer if you pause briefly to think."
    ))

    lblWkMax := g.Add("Text", "x298 y414 w64", "Max (sec)")
    TrackColor(lblWkMax, th.dimB)
    btnMaxInfo := g.Add("Text", "x364 y414 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnMaxInfo)
    btnMaxInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Max (sec) — Safety Limit",
        "Maximum length of a single voice-triggered recording (5–120 seconds).`n`n"
        . "If background noise (TV, traffic, barking dogs) prevents silence auto-stop from triggering, recording stops here so your Groq quota isn't wasted.`n`n"
        . "• Manual hotkey recordings use 'Max record (sec)' in the General tab."
    ))

    lblWkSens := g.Add("Text", "x396 y414 w88", "Mic sensitivity")
    TrackColor(lblWkSens, th.dimB)
    btnSensInfo := g.Add("Text", "x486 y414 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnSensInfo)
    btnSensInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Mic Sensitivity Presets",
        "Quick presets that automatically set the Threshold box:`n`n"
        . "• High (quiet) = 145 — soft voice, silent room.`n"
        . "• Medium = 260 — normal desk environment.`n"
        . "• Low (noisy) = 500 — dogs barking, traffic, TV, loud keyboard.`n`n"
        . "Short spikes under ~200 ms are automatically ignored."
    ))

    lblWkTh := g.Add("Text", "x518 y414 w58", "Threshold")
    TrackColor(lblWkTh, th.dimB)
    btnThInfo := g.Add("Text", "x578 y414 w18 h16 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(btnThInfo)
    btnThInfo.OnEvent("Click", (*) => ShowInfoPopup(
        "Speech Threshold (Advanced)",
        "Minimum mic volume peak (16-bit scale: 50–10000) required to count as real speech.`n`n"
        . "• Lower if soft words get cut off.`n"
        . "• Raise if background noise keeps the mic open.`n"
        . "• Check tmp\wake_debug.log to see your mic's exact peak levels."
    ))
    g.SetFont("s10 norm")
    edWakePhrase := g.Add("Edit", "x22 y434 w156", cfg.wakeWordPhrase)
    edWakeSilMs := g.Add("Edit", "x190 y434 w98 Number", cfg.wakeWordSilenceStopMs)
    edWakeMaxSec := g.Add("Edit", "x298 y434 w88 Number", cfg.wakeWordMaxRecordSec)
    sensIdx := (cfg.wakeWordSpeechThreshold <= 190) ? 1 : (cfg.wakeWordSpeechThreshold >= 400) ? 3 : 2
    ddlMicSens := g.Add("DropDownList", "x396 y434 w112 Choose" sensIdx, ["High (quiet)", "Medium", "Low (noisy)"])
    edWakeSpeech := g.Add("Edit", "x518 y434 w80 Number", cfg.wakeWordSpeechThreshold)
    ddlMicSens.OnEvent("Change", (*) => (edWakeSpeech.Value := (ddlMicSens.Value = 1) ? 145 : (ddlMicSens.Value = 3) ? 500 : 260))
    g.SetFont("s8 norm")
    wkHint := g.Add("Text", "x22 y468 w576",
        "High=145 (quiet room) · Medium=260 (normal) · Low=500 (dogs/traffic). Short spikes (<200 ms) are ignored.")
    TrackColor(wkHint, th.dimB)
    g.SetFont("s10 norm")
    groups.Push(GrabNewControls(g, seen))

    ; ---- Tab 4: Local Whisper ----
    g.SetFont("s10 bold")
    g.Add("Text", "x22 y132 w300", "STT Provider")
    g.SetFont("s10 norm")
    providerChoices := ["auto", "groq", "local"]
    providerIdx := (cfg.sttProvider = "groq") ? 2 : (cfg.sttProvider = "local") ? 3 : 1
    ddlProvider := g.Add("DropDownList", "x22 y158 w170 Choose" providerIdx, providerChoices)
    g.SetFont("s8 norm")
    provHint := g.Add("Text", "x204 y164 w394",
        "auto = Groq first, Local Whisper on 429  ·  local = 100% offline GPU")
    TrackColor(provHint, th.dimB)
    g.SetFont("s10 norm")

    cbLocalTr := g.Add("Checkbox", "x22 y198 w576 Checked" (cfg.localTranslate ? 1 : 0),
        "Translate non-English (e.g. Tamil) to English locally")

    sepLoc := g.Add("Text", "x22 y234 w576 h1 Background" th.line)
    TrackExempt(sepLoc)

    g.SetFont("s10 bold")
    g.Add("Text", "x22 y248 w300", "Local whisper.cpp Server (CUDA)")
    g.SetFont("s9 norm")
    lblLP := g.Add("Text", "x22 y278 w120", "Port")
    TrackColor(lblLP, th.dimB)
    lblLU := g.Add("Text", "x154 y278 w444", "Server URL (auto-updated from port)")
    TrackColor(lblLU, th.dimB)
    g.SetFont("s10 norm")
    edLocalPort := g.Add("Edit", "x22 y298 w120 Number", cfg.localPort)
    edLocalUrl := g.Add("Edit", "x154 y298 w444", cfg.localUrl)
    edLocalPort.OnEvent("Change", (*) => (SafeInt(edLocalPort.Value, 0) >= 1024 ? (edLocalUrl.Value := "http://127.0.0.1:" SafeInt(edLocalPort.Value, 8178) "/inference") : 0))

    g.SetFont("s9 norm")
    lblLE := g.Add("Text", "x22 y338 w576", "whisper-server.exe Path")
    TrackColor(lblLE, th.dimB)
    g.SetFont("s10 norm")
    edLocalExe := g.Add("Edit", "x22 y358 w576", cfg.localServerExe)

    g.SetFont("s9 norm")
    lblLM := g.Add("Text", "x22 y398 w576", "GGML Model Path  (e.g. ggml-large-v3-q5_0.bin or ggml-large-v3-turbo-q5_0.bin)")
    TrackColor(lblLM, th.dimB)
    g.SetFont("s10 norm")
    edLocalModel := g.Add("Edit", "x22 y418 w576", cfg.localModelPath)

    btnLocToggle := g.Add("Text", "x22 y456 w180 h30 Center +0x200 +0x100 +Border Background" th.tabBg, "Start Local Whisper")
    btnLocToggle.SetFont("s9 c" th.tabFg " bold")
    TrackExempt(btnLocToggle)
    g.SetFont("s9 bold")
    locStatus := g.Add("Text", "x214 y462 w384", "● Stopped  ·  VRAM free")
    TrackColor(locStatus, th.dimB)
    g.SetFont("s10 norm")

    RefreshLocalUi() {
        global localStatsText
        running := (localWhisperPid > 0 && ProcessExist(localWhisperPid)) || ProcessExist("whisper-server.exe")
        if (running) {
            btnLocToggle.Value := "Stop Local Whisper"
            btnLocToggle.Opt("+Background4A1E24")
            btnLocToggle.SetFont("cF87171 bold")
            locStatus.Value := "● Running" (localStatsText != "" ? " · " localStatsText : " (GPU)")
            TextColors[locStatus.Hwnd] := th.dark ? th.accentB : ToBGR("166534")
        } else {
            btnLocToggle.Value := "Start Local Whisper"
            btnLocToggle.Opt("+Background" th.tabBg)
            btnLocToggle.SetFont("c" th.tabFg " bold")
            locStatus.Value := "● Stopped  ·  VRAM free"
            TextColors[locStatus.Hwnd] := th.dimB
        }
        btnLocToggle.Redraw()
        locStatus.Redraw()
    }

    OnToggleLocalClick(*) {
        btnLocToggle.Value := "Working..."
        btnLocToggle.Opt("+Background" th.tabBg)
        btnLocToggle.SetFont("cF59E0B bold")
        btnLocToggle.Redraw()
        ToggleLocalWhisperServer()
        RefreshLocalStats()
        RefreshLocalUi()
    }
    btnLocToggle.OnEvent("Click", OnToggleLocalClick)
    localUiRefreshCb := RefreshLocalUi
    groups.Push(GrabNewControls(g, seen))

    ; ==================== TAB 5: SNIPPETS ====================
    draftSnippets := CloneSnippets(snippets)
    lvRowToDraft := []
    rebuildingLv := false

    cbSnipEn := g.Add("CheckBox", "x20 y128 w196 h24 Checked" (cfg.snippetsEnabled ? "1" : "0"), "Enable Voice Snippets")
    cbSnipEn.SetFont("s10 bold")
    infoSnip := g.Add("Text", "x220 y130 w18 h18 Center +0x200 +0x100 +Border Background" th.tabBg, "i")
    TrackInfoBtn(infoSnip)
    infoSnip.OnEvent("Click", (*) => ShowInfoPopup("Voice Snippets", "Say a trigger phrase to auto-expand it locally right after transcription (no extra API calls).`n`nMatch modes:`n• Anywhere — replaces trigger inside any sentence.`n• Exact clip only — replaces only when the entire clip matches the trigger.`n`nWhen any snippet matches, AI cleanup is skipped so URLs, emails, and signatures stay verbatim."))

    lblSnipCount := g.Add("Text", "x470 y131 w130 h20 Right", "")
    TrackColor(lblSnipCount, th.dimB)

    edSnipFilter := g.Add("Edit", "x20 y162 w444 h26", "")
    try DllCall("user32\SendMessageW", "ptr", edSnipFilter.Hwnd, "uint", 0x1501, "ptr", 1, "str", "Filter snippets...")

    btnNewSnip := g.Add("Text", "x474 y161 w126 h28 Center +0x200 +0x100 Background" th.accent, "+ New Snippet")
    btnNewSnip.SetFont("s9 c" th.accentText " bold")
    TrackExempt(btnNewSnip)

    ; Custom themed header bar (avoids Windows SysHeader32 black-text bug in dark mode)
    g.SetFont("s9 bold", "Segoe UI")
    for col in [
        { x: 20,  w: 44,  opts: "Center", txt: "On" },
        { x: 64,  w: 166, opts: "",       txt: "  Trigger" },
        { x: 230, w: 312, opts: "",       txt: "  Replacement" },
        { x: 542, w: 58,  opts: "Center", txt: "Mode" }
    ] {
        ht := g.Add("Text", "x" col.x " y198 w" col.w " h26 +0x200 Background" th.tabBg " " col.opts, col.txt)
        ht.SetFont("s9 bold c" th.tabFg)
        TrackExempt(ht)
    }
    hdrLine := g.Add("Text", "x20 y224 w580 h1 Background" th.line)
    TrackExempt(hdrLine)

    lvSnip := g.Add("ListView", "x20 y225 w580 h305 +Checked -Hdr -Multi -LV0x10", ["On", "Trigger", "Replacement", "Mode"])
    lvSnip.ModifyCol(1, 40)
    lvSnip.ModifyCol(2, 166)
    lvSnip.ModifyCol(3, 312)
    lvSnip.ModifyCol(4, 58)
    lvSnip.SetFont("s9 norm", "Segoe UI")

    g.SetFont("s8 norm", "Segoe UI")
    lblSnipHintL := g.Add("Text", "x20 y540 w360", "Right-click row: Edit / Duplicate / Toggle / Delete")
    TrackColor(lblSnipHintL, th.dimB)
    lblSnipHintR := g.Add("Text", "x390 y540 w210 Right", "Double-click: Edit  ·  Del: Delete")
    TrackColor(lblSnipHintR, th.dimB)
    g.SetFont("s10 norm", "Segoe UI")

    UpdateSnipCount() {
        act := 0
        for item in draftSnippets
            if (item.enabled)
                act++
        lblSnipCount.Value := act "/" draftSnippets.Length " active"
    }

    RebuildSnipList(selectDraftIdx := 0) {
        rebuildingLv := true
        lvSnip.Opt("-Redraw")
        lvSnip.Delete()
        lvRowToDraft := []
        q := StrLower(Trim(edSnipFilter.Value))
        selRow := 0
        for realIdx, item in draftSnippets {
            if (q != "" && !InStr(StrLower(item.trigger), q) && !InStr(StrLower(item.replacement), q))
                continue
            prev := StrReplace(StrReplace(item.replacement, "`r`n", " ↵ "), "`n", " ↵ ")
            if (StrLen(prev) > 64)
                prev := SubStr(prev, 1, 63) "…"
            modeTxt := (item.mode = "exact") ? "Exact" : "Any"
            opts := item.enabled ? "Check" : ""
            rowNum := lvSnip.Add(opts, "", item.trigger, prev, modeTxt)
            lvRowToDraft.Push(realIdx)
            if (realIdx = selectDraftIdx)
                selRow := rowNum
        }
        if (selRow > 0)
            lvSnip.Modify(selRow, "Select Focus Vis")
        lvSnip.Opt("+Redraw")
        rebuildingLv := false
        UpdateSnipCount()
    }

    OpenSnipEditor(realIdx) {
        OnEditorDone(res) {
            if (!res)
                return
            if (res.action = "save")
                RebuildSnipList(res.idx)
            else if (res.action = "delete")
                RebuildSnipList(Min(res.idx, draftSnippets.Length))
        }
        OpenSnippetEditorGui(g, draftSnippets, realIdx, OnEditorDone)
    }

    DeleteSnipRow(realIdx) {
        if (realIdx < 1 || realIdx > draftSnippets.Length)
            return
        draftSnippets.RemoveAt(realIdx)
        RebuildSnipList(Min(realIdx, draftSnippets.Length))
    }

    ToggleSnipRow(realIdx) {
        if (realIdx < 1 || realIdx > draftSnippets.Length)
            return
        draftSnippets[realIdx].enabled := draftSnippets[realIdx].enabled ? 0 : 1
        RebuildSnipList(realIdx)
    }

    DuplicateSnipRow(realIdx) {
        if (realIdx < 1 || realIdx > draftSnippets.Length)
            return
        src := draftSnippets[realIdx]
        baseTrig := Trim(src.trigger) " copy"
        newTrig := baseTrig
        n := 2
        loop {
            exists := false
            for it in draftSnippets {
                if (StrLower(Trim(it.trigger)) = StrLower(newTrig)) {
                    exists := true
                    break
                }
            }
            if (!exists)
                break
            newTrig := baseTrig " " n
            n++
        }
        draftSnippets.InsertAt(realIdx + 1, { enabled: src.enabled, mode: src.mode, trigger: newTrig, replacement: src.replacement })
        RebuildSnipList(realIdx + 1)
        OpenSnipEditor(realIdx + 1)
    }

    OnSnipItemCheck(lv, row, checked) {
        if (rebuildingLv || row < 1 || row > lvRowToDraft.Length)
            return
        realIdx := lvRowToDraft[row]
        draftSnippets[realIdx].enabled := checked ? 1 : 0
        UpdateSnipCount()
    }

    OnSnipDoubleClick(lv, row) {
        if (row < 1 || row > lvRowToDraft.Length)
            return
        OpenSnipEditor(lvRowToDraft[row])
    }

    OnSnipContextMenu(lv, row, isRightClick, x, y) {
        m := Menu()
        if (row >= 1 && row <= lvRowToDraft.Length) {
            realIdx := lvRowToDraft[row]
            isEn := draftSnippets[realIdx].enabled
            m.Add("Edit Snippet", (*) => OpenSnipEditor(realIdx))
            m.Add(isEn ? "Disable" : "Enable", (*) => ToggleSnipRow(realIdx))
            m.Add("Duplicate", (*) => DuplicateSnipRow(realIdx))
            m.Add()
            m.Add("+ New Snippet", (*) => OpenSnipEditor(0))
            m.Add()
            m.Add("Delete", (*) => DeleteSnipRow(realIdx))
        } else {
            m.Add("+ New Snippet", (*) => OpenSnipEditor(0))
        }
        m.Show()
    }

    OnSnipKeyDown(wParam, lParam, msg, hwnd) {
        if (activeTabIdx != 5 || hwnd != lvSnip.Hwnd)
            return
        if (wParam = 0x2E) { ; Delete
            row := lvSnip.GetNext(0, "Focused")
            if (row >= 1 && row <= lvRowToDraft.Length) {
                DeleteSnipRow(lvRowToDraft[row])
                return 0
            }
        }
    }

    edSnipFilter.OnEvent("Change", (*) => RebuildSnipList())
    btnNewSnip.OnEvent("Click", (*) => OpenSnipEditor(0))
    lvSnip.OnEvent("ItemCheck", OnSnipItemCheck)
    lvSnip.OnEvent("DoubleClick", OnSnipDoubleClick)
    lvSnip.OnEvent("ContextMenu", OnSnipContextMenu)
    OnMessage(0x0100, OnSnipKeyDown)
    RebuildSnipList()
    groups.Push(GrabNewControls(g, seen))

    DeferredLocalStatsRefresh() {
        global localUiRefreshCb
        if (activeTabIdx != 4 || !HasMethod(localUiRefreshCb, "Call"))
            return
        RefreshLocalStats()
        if (activeTabIdx = 4 && HasMethod(localUiRefreshCb, "Call"))
            localUiRefreshCb.Call()
    }

    ; ---- Tab switching ----
    SelectTab(idx, *) {
        global localUiTimer
        activeTabIdx := idx
        for j, grp in groups {
            for c in grp
                c.Visible := (j = idx)
        }
        for j, lb in labels {
            if (j = idx) {
                lb.Opt("+Background" th.accent)
                lb.SetFont("c" th.accentText " bold")
            } else {
                lb.Opt("+Background" th.tabBg)
                lb.SetFont("c" th.tabFg " norm")
            }
            lb.Redraw()
        }
        if (idx = 4) {
            RefreshLocalUi()
            SetTimer(DeferredLocalStatsRefresh, -50)
            SetTimer(localUiTimer, 5000)
        } else {
            SetTimer(DeferredLocalStatsRefresh, 0)
            SetTimer(localUiTimer, 0)
        }
        if (IsSet(btnIni))
            btnIni.Value := (idx = 5) ? "Open snippets.txt" : "Open config.ini"
        if (DllCall("IsWindow", "ptr", g.Hwnd))
            DllCall("RedrawWindow", "ptr", g.Hwnd, "ptr", 0, "ptr", 0, "uint", 0x0185)
    }
    for i, lb in labels
        lb.OnEvent("Click", SelectTab.Bind(i))

    ; ---- Footer ----
    fline := g.Add("Text", "x20 y576 w580 h1 Background" th.line)
    TrackExempt(fline)

    btnIni := g.Add("Text", "x20 y590 w124 h34 Center +0x200 +0x100 +Border Background" th.tabBg, "Open config.ini")
    btnIni.SetFont("s9 c" th.tabFg)
    TrackExempt(btnIni)
    btnIni.OnEvent("Click", (*) => (activeTabIdx = 5 ? OpenSnippetsFile() : OpenConfig()))

    btnCancel := g.Add("Text", "x382 y590 w96 h34 Center +0x200 +0x100 +Border Background" th.tabBg, "Cancel")
    btnCancel.SetFont("s10 c" th.tabFg)
    TrackExempt(btnCancel)

    btnSave := g.Add("Text", "x486 y590 w114 h34 Center +0x200 +0x100 Background" th.accent, "Save && Apply")
    btnSave.SetFont("s10 c" th.accentText " bold")
    TrackExempt(btnSave)

    CloseGui(*) {
        global settingsGui, ThemedGuis, TextColors, Exempt, localUiTimer, localUiRefreshCb
        SetTimer(DeferredLocalStatsRefresh, 0)
        SetTimer(localUiTimer, 0)
        OnMessage(0x0100, OnSnipKeyDown, 0)
        localUiRefreshCb := 0
        if IsObject(settingsGui) {
            hwnd := settingsGui.Hwnd
            if ThemedGuis.Has(hwnd)
                ThemedGuis.Delete(hwnd)
            for h in localText {
                if TextColors.Has(h)
                    TextColors.Delete(h)
            }
            for h in localExempt {
                if Exempt.Has(h)
                    Exempt.Delete(h)
            }
            settingsGui.Destroy()
            settingsGui := 0
        }
    }

    ApplyGui(*) {
        global cfg, hotkeyLabel, overlay, groq, snippetsPath
        ClearPendingTap()
        newHk := Trim(edHotkey.Value)
        if (newHk = "") {
            MsgBox("Toggle Hotkey cannot be empty.", "Groq STT", "Icon!")
            return
        }
        newPrimary := Trim(cbPrimary.Text)
        newFallback := Trim(cbFallback.Text)
        newCleanupModel := Trim(cbCleanupModel.Text)
        if (newPrimary = "" || newFallback = "") {
            MsgBox("Primary and Fallback models cannot be empty.", "Groq STT", "Icon!")
            return
        }

        ; Validate & swap hotkey live before persisting (rollback on failure)
        oldHk := cfg.hotkey
        if (newHk != oldHk) {
            try Hotkey(oldHk, "Off")
            try {
                Hotkey(newHk, OnRecordHotkey, "On")
            } catch as err {
                try Hotkey(oldHk, OnRecordHotkey, "On")
                MsgBox("Invalid or unavailable hotkey '" newHk "':`n" err.Message, "Groq STT", "Icon!")
                return
            }
        }

        newRestoreMs := Max(0, SafeInt(edRestoreMs.Value, 120))
        newMinMs := Max(0, SafeInt(edMinMs.Value, 350))
        newMaxSec := Max(10, Min(600, SafeInt(edMaxSec.Value, 600)))
        newOpacity := Max(80, Min(255, SafeInt(edOpacity.Value, 185)))
        newTimeoutSec := Max(5, SafeInt(edTimeout.Value, 20))
        newSilence := Max(0, Min(32767, SafeInt(edSilence.Value, 100)))
        newWakeEn := cbWakeEn.Value
        newWakePhrase := Trim(edWakePhrase.Value)
        if (newWakePhrase = "")
            newWakePhrase := "start typing"
        newWakeSilMs := Max(500, Min(10000, SafeInt(edWakeSilMs.Value, 1500)))
        newWakeMaxSec := Max(5, Min(120, SafeInt(edWakeMaxSec.Value, 30)))
        newWakeSpeech := Max(50, Min(10000, SafeInt(edWakeSpeech.Value, 150)))
        newPrompt := Trim(RegExReplace(edPrompt.Value, "[\r\n]+", " "))
        newCleanupPrompt := Trim(RegExReplace(edCleanupPrompt.Value, "[\r\n]+", " "))
        newProvider := StrLower(Trim(ddlProvider.Text))
        if !(newProvider = "auto" || newProvider = "groq" || newProvider = "local")
            newProvider := "auto"
        newLocalPort := Max(1024, Min(65535, SafeInt(edLocalPort.Value, 8178)))
        newLocalUrl := Trim(edLocalUrl.Value)
        if (newLocalUrl = "")
            newLocalUrl := "http://127.0.0.1:" newLocalPort "/inference"
        newLocalExe := Trim(edLocalExe.Value)
        newLocalModel := Trim(edLocalModel.Value)
        newLocalTr := cbLocalTr.Value
        freshKey := LoadGroqApiKey(envPath)
        if (freshKey != "")
            cfg.apiKey := freshKey

        cfg.hotkey := newHk
        cfg.autoPaste := cbAutoPaste.Value
        cfg.restoreClipboard := cbRestore.Value
        cfg.showOverlay := cbOverlay.Value
        cfg.overlayOpacity := newOpacity
        cfg.accentColor := chosenAccent
        cfg.restoreDelayMs := newRestoreMs
        cfg.minRecordMs := newMinMs
        cfg.maxRecordSec := newMaxSec
        cfg.primaryModel := newPrimary
        cfg.fallbackModel := newFallback
        cfg.alwaysTranslate := cbAlwaysTr.Value
        cfg.translatePrompt := newPrompt
        cfg.timeoutMs := newTimeoutSec * 1000
        cfg.autoCleanup := cbAutoCleanup.Value
        cfg.cleanupModel := (newCleanupModel != "" ? newCleanupModel : "qwen/qwen3.8-27b")
        if (newCleanupPrompt != "")
            cfg.cleanupPrompt := newCleanupPrompt
        cfg.silencePeakThreshold := newSilence
        oldWakeEn := cfg.wakeWordEnabled
        oldWakePhrase := cfg.wakeWordPhrase
        cfg.wakeWordEnabled := newWakeEn
        cfg.wakeWordPhrase := newWakePhrase
        cfg.wakeWordSilenceStopMs := newWakeSilMs
        cfg.wakeWordMaxRecordSec := newWakeMaxSec
        cfg.wakeWordSpeechThreshold := newWakeSpeech
        cfg.sttProvider := newProvider
        cfg.localPort := newLocalPort
        cfg.localUrl := newLocalUrl
        cfg.localServerExe := (newLocalExe != "" ? newLocalExe : "whisper\whisper-server.exe")
        cfg.localModelPath := (newLocalModel != "" ? newLocalModel : "whisper\models\ggml-large-v3-q5_0.bin")
        cfg.localTranslate := newLocalTr
        cfg.snippetsEnabled := cbSnipEn.Value ? 1 : 0
        snippets := CloneSnippets(draftSnippets)

        SaveSetting("General", "Hotkey", cfg.hotkey)
        SaveSetting("General", "AutoPaste", cfg.autoPaste ? "1" : "0")
        SaveSetting("General", "RestoreClipboard", cfg.restoreClipboard ? "1" : "0")
        SaveSetting("General", "RestoreDelayMs", String(cfg.restoreDelayMs))
        SaveSetting("General", "MinRecordMs", String(cfg.minRecordMs))
        SaveSetting("General", "MaxRecordSec", String(cfg.maxRecordSec))
        SaveSetting("General", "ShowOverlay", cfg.showOverlay ? "1" : "0")
        SaveSetting("General", "OverlayOpacity", String(cfg.overlayOpacity))
        SaveSetting("General", "AccentColor", cfg.accentColor)
        SaveSetting("Groq", "PrimaryModel", cfg.primaryModel)
        SaveSetting("Groq", "FallbackModel", cfg.fallbackModel)
        SaveSetting("Groq", "AlwaysTranslate", cfg.alwaysTranslate ? "1" : "0")
        SaveSetting("Groq", "TranslatePrompt", cfg.translatePrompt)
        SaveSetting("Groq", "TimeoutSec", String(newTimeoutSec))
        SaveSetting("Groq", "AutoCleanup", cfg.autoCleanup ? "1" : "0")
        SaveSetting("Groq", "CleanupModel", cfg.cleanupModel)
        SaveSetting("Groq", "CleanupPrompt", cfg.cleanupPrompt)
        SaveSetting("Audio", "SilencePeakThreshold", String(cfg.silencePeakThreshold))
        SaveSetting("WakeWord", "Enabled", cfg.wakeWordEnabled ? "1" : "0")
        SaveSetting("WakeWord", "Phrase", cfg.wakeWordPhrase)
        SaveSetting("WakeWord", "SilenceStopMs", String(cfg.wakeWordSilenceStopMs))
        SaveSetting("WakeWord", "MaxRecordSec", String(cfg.wakeWordMaxRecordSec))
        SaveSetting("WakeWord", "SpeechThreshold", String(cfg.wakeWordSpeechThreshold))
        SaveSetting("STT", "Provider", cfg.sttProvider)
        SaveSetting("STT", "LocalPort", String(cfg.localPort))
        SaveSetting("STT", "LocalUrl", cfg.localUrl)
        SaveSetting("STT", "LocalServerExe", cfg.localServerExe)
        SaveSetting("STT", "LocalModelPath", cfg.localModelPath)
        SaveSetting("STT", "LocalTranslate", cfg.localTranslate ? "1" : "0")
        SaveSetting("Snippets", "Enabled", cfg.snippetsEnabled ? "1" : "0")
        snipSaved := SaveSnippets(snippets)
        if (!snipSaved)
            MsgBox("Warning: Could not save snippets to:`n" snippetsPath "`n`nCheck file permissions or if another app locked it.", "Groq STT", "Icon!")

        hotkeyLabel := FormatHotkey(cfg.hotkey)
        overlay.hotkeyLabel := hotkeyLabel
        overlay.opacity := cfg.overlayOpacity
        if (overlay.regionApplied && overlay.gui)
            try WinSetTransparent(cfg.overlayOpacity, overlay.gui.Hwnd)
        overlay.enabled := (cfg.showOverlay != 0)
        if !cfg.showOverlay
            overlay.Hide()
        groq.apiKey := cfg.apiKey
        groq.primaryModel := cfg.primaryModel
        groq.fallbackModel := cfg.fallbackModel
        groq.translatePrompt := cfg.translatePrompt
        groq.cleanupModel := cfg.cleanupModel
        groq.cleanupPrompt := cfg.cleanupPrompt
        groq.localUrl := cfg.localUrl
        groq.timeoutMs := cfg.timeoutMs
        groq._NewHttp()

        if (cfg.sttProvider = "groq")
            StopLocalWhisperServer()

        if (cfg.wakeWordEnabled != oldWakeEn || (cfg.wakeWordEnabled && cfg.wakeWordPhrase != oldWakePhrase))
            StartWakeWordIfEnabled()

        RebuildQuotaMenu()
        SetupTray()
        CloseGui()
        overlay.ShowSuccess("Settings saved (" cfg.sttProvider " · " hotkeyLabel ")")
    }

    btnSave.OnEvent("Click", ApplyGui)
    btnCancel.OnEvent("Click", CloseGui)
    g.OnEvent("Close", CloseGui)
    g.OnEvent("Escape", CloseGui)

    settingsGui := g
    SetWinIcon(g)
    ApplyGuiTheme(g, th)
    startTab := (IsNumber(initialTab) && initialTab >= 1 && initialTab <= tabNames.Length) ? initialTab : 1
    SelectTab(startTab)
    g.Show("w620 h640 Center")
    } finally {
        opening := false
    }
}

CleanupOnExit(*) {
    global recorder, recPath, overlay, wakeListener, rateLimitTimer, localStatsTimer, localUiTimer
    ClearPendingTap()
    StopVoiceEq()
    StopWakeSilenceMonitor()
    SetTimer(rateLimitTimer, 0)
    SetTimer(localStatsTimer, 0)
    SetTimer(localUiTimer, 0)
    if IsObject(wakeListener)
        wakeListener.Stop()
    StopLocalWhisperServer()
    CloseSuggestionPopup()
    if IsObject(overlay)
        overlay.SaveCurrentPos()
    if recorder.isRecording
        recorder.Cancel()
    if FileExist(recPath) {
        try FileDelete(recPath)
    }
}

; ---------------------------------------------------------------------
; Wake-Word Listener (Windows SAPI In-Proc Recognizer, Zero External Deps)
; ---------------------------------------------------------------------
class SapiRecoEvents {
    phrase := ""
    onMatch := 0

    __New(phrase, onMatch) {
        this.phrase := StrLower(Trim(phrase))
        this.onMatch := onMatch
    }

    Recognition(streamNumber, streamPosition, recognitionType, result, *) {
        if !HasMethod(this.onMatch, "Call")
            return
        try {
            txt := StrLower(Trim(String(result.PhraseInfo.GetText())))
            if (txt = this.phrase)
                SetTimer(() => this.onMatch.Call(txt), -10)
        }
    }
}

class WakeWordListener {
    onMatch := 0
    recognizer := 0
    recoCtx := 0
    grammar := 0
    events := 0
    phrase := "start typing"
    isActive := false
    isPaused := false

    __New(onMatch) {
        this.onMatch := onMatch
    }

    Start(phrase := "start typing") {
        this.Stop()
        this.phrase := Trim(phrase) != "" ? Trim(phrase) : "start typing"
        try {
            rec := ComObject("SAPI.SpInprocRecognizer")
            inputs := rec.GetAudioInputs()
            if (inputs.Count = 0)
                return { ok: false, error: "No microphone input found for SAPI." }
            rec.AudioInput := inputs.Item(0)

            ctx := rec.CreateRecoContext()
            ev := SapiRecoEvents(this.phrase, this.onMatch)
            ComObjConnect(ctx, ev)

            gram := ctx.CreateGrammar(1)
            gram.DictationSetState(0) ; SGDSInactive
            rule := gram.Rules.Add("wake", 1, 0) ; SRATopLevel
            rule.InitialState.AddWordTransition(ComValue(9, 0), this.phrase) ; VT_DISPATCH NULL = end state
            gram.Rules.Commit()
            gram.CmdSetRuleState("wake", 1) ; SGDSActive

            rec.State := 1 ; SRSActive

            this.recognizer := rec
            this.recoCtx := ctx
            this.grammar := gram
            this.events := ev
            this.isActive := true
            this.isPaused := false
            return { ok: true }
        } catch as err {
            this.Stop()
            return { ok: false, error: err.Message }
        }
    }

    Pause() {
        if (!this.isActive || this.isPaused)
            return
        try {
            this.grammar.CmdSetRuleState("wake", 0)
            this.recognizer.State := 0 ; SRSInactive
        }
        this.isPaused := true
    }

    Resume() {
        if (!this.isActive || !this.isPaused)
            return
        try {
            this.recognizer.State := 1 ; SRSActive
            this.grammar.CmdSetRuleState("wake", 1)
            this.isPaused := false
        }
    }

    Stop() {
        try {
            if IsObject(this.grammar)
                this.grammar.CmdSetRuleState("wake", 0)
        }
        try {
            if IsObject(this.recoCtx)
                ComObjConnect(this.recoCtx)
        }
        try {
            if IsObject(this.recognizer)
                this.recognizer.State := 0
        }
        this.recognizer := 0
        this.recoCtx := 0
        this.grammar := 0
        this.events := 0
        this.isActive := false
        this.isPaused := false
    }
}

; ---------------------------------------------------------------------
; Core Audio Mic Peak Meter (IAudioMeterInformation::GetPeakValue)
; Zero mic contention; returns normalized peak amplitude 0.0 .. 1.0
; ---------------------------------------------------------------------
class MicLevelMeter {
    meterPtr := 0

    Init() {
        if (this.meterPtr)
            return true
        pEnum := 0
        pDev := 0
        pMeter := 0
        try {
            clsidEnum := Buffer(16, 0)
            iidEnum := Buffer(16, 0)
            iidMeter := Buffer(16, 0)
            DllCall("ole32\CLSIDFromString", "WStr", "{BCDE0395-E52F-467C-8E3D-C4579291692E}", "Ptr", clsidEnum.Ptr)
            DllCall("ole32\CLSIDFromString", "WStr", "{A95664D2-9614-4F35-A746-DE8DB63617E6}", "Ptr", iidEnum.Ptr)
            DllCall("ole32\CLSIDFromString", "WStr", "{C02216F6-8C67-4B5B-9D00-D008E73E0064}", "Ptr", iidMeter.Ptr)

            hr := DllCall("ole32\CoCreateInstance", "Ptr", clsidEnum.Ptr, "Ptr", 0, "UInt", 23, "Ptr", iidEnum.Ptr, "Ptr*", &pEnum, "Int")
            if (hr != 0 || !pEnum)
                return false

            ; IMMDeviceEnumerator::GetDefaultAudioEndpoint (vtable #4), eCapture=1, eConsole=0
            hr := ComCall(4, pEnum, "Int", 1, "Int", 0, "Ptr*", &pDev, "Int")
            if (hr != 0 || !pDev)
                return false

            ; IMMDevice::Activate (vtable #3), CLSCTX_ALL=23
            hr := ComCall(3, pDev, "Ptr", iidMeter.Ptr, "UInt", 23, "Ptr", 0, "Ptr*", &pMeter, "Int")
            if (hr != 0 || !pMeter)
                return false

            this.meterPtr := pMeter
            pMeter := 0
            return true
        } catch {
            return false
        } finally {
            if (pMeter)
                ObjRelease(pMeter)
            if (pDev)
                ObjRelease(pDev)
            if (pEnum)
                ObjRelease(pEnum)
        }
    }

    GetPeak() {
        if (!this.meterPtr && !this.Init())
            return 0.0
        peak := 0.0
        hr := ComCall(3, this.meterPtr, "Float*", &peak, "Int")
        if (hr != 0)
            return 0.0
        return peak
    }

    __Delete() {
        if (this.meterPtr) {
            ObjRelease(this.meterPtr)
            this.meterPtr := 0
        }
    }
}

; ---------------------------------------------------------------------
; Safe 16-bit PCM WAV Peak Normalizer (quiet laptop mics -> crisp STT)
; Target peak ~22000 (67% full scale), max gain 12x (+21 dB), zero clipping.
; Strictly skips non-16-bit formats, pure silence (<120), or already-loud clips.
; ---------------------------------------------------------------------
NormalizeWavInPlace(path, targetPeak := 22000, maxGain := 12.0) {
    if !FileExist(path)
        return false
    try {
        f := FileOpen(path, "r")
        fileLen := f.Length
        if (fileLen < 44) {
            f.Close()
            return false
        }
        buf := Buffer(fileLen)
        f.RawRead(buf, fileLen)
        f.Close()
    } catch {
        return false
    }

    if (StrGet(buf.Ptr, 4, "CP0") != "RIFF" || StrGet(buf.Ptr + 8, 4, "CP0") != "WAVE")
        return false

    audioFormat := 0
    bitsPerSample := 0
    dataOffset := 0
    dataSize := 0
    pos := 12

    while (pos + 8 <= fileLen) {
        chunkId := StrGet(buf.Ptr + pos, 4, "CP0")
        chunkSize := NumGet(buf, pos + 4, "UInt")
        chunkData := pos + 8
        if (chunkId = "fmt " && chunkSize >= 16 && chunkData + 16 <= fileLen) {
            audioFormat := NumGet(buf, chunkData, "UShort")
            bitsPerSample := NumGet(buf, chunkData + 14, "UShort")
        } else if (chunkId = "data") {
            dataOffset := chunkData
            dataSize := Min(chunkSize, fileLen - chunkData)
            break
        }
        pos := chunkData + chunkSize + (chunkSize & 1)
    }

    if (audioFormat != 1 || bitsPerSample != 16 || dataSize < 2)
        return false

    sampleCount := dataSize // 2
    maxAbs := 0
    idx := 0
    while (idx < sampleCount) {
        v := Abs(NumGet(buf, dataOffset + idx * 2, "Short"))
        if (v > maxAbs)
            maxAbs := v
        idx++
    }

    ; Skip dead silence / room hiss (<120) or clips that are already loud enough
    if (maxAbs < 120 || maxAbs >= targetPeak)
        return false

    gain := Min(maxGain, targetPeak / maxAbs)
    if (gain <= 1.05)
        return false

    idx := 0
    while (idx < sampleCount) {
        off := dataOffset + idx * 2
        scaled := Round(NumGet(buf, off, "Short") * gain)
        if (scaled > 32767)
            scaled := 32767
        else if (scaled < -32768)
            scaled := -32768
        NumPut("Short", scaled, buf, off)
        idx++
    }

    try {
        out := FileOpen(path, "w")
        out.RawWrite(buf, fileLen)
        out.Close()
        return true
    } catch {
        return false
    }
}

; ---------------------------------------------------------------------
; Dead-Mute / Digital Silence Guard (16-bit PCM WAV only)
; Parses RIFF chunks safely and stride-samples up to ~15,000 samples.
; Returns false for any non-16-bit or unexpected WAV format so real speech
; is never falsely discarded.
; ---------------------------------------------------------------------
IsSilentWav(path, maxPeak := 100) {
    if !FileExist(path)
        return false
    try {
        f := FileOpen(path, "r")
        fileLen := f.Length
        if (fileLen < 44) {
            f.Close()
            return false
        }
        buf := Buffer(fileLen)
        f.RawRead(buf, fileLen)
        f.Close()
    } catch {
        return false
    }

    if (StrGet(buf.Ptr, 4, "CP0") != "RIFF" || StrGet(buf.Ptr + 8, 4, "CP0") != "WAVE")
        return false

    audioFormat := 0
    bitsPerSample := 0
    dataOffset := 0
    dataSize := 0
    pos := 12

    while (pos + 8 <= fileLen) {
        chunkId := StrGet(buf.Ptr + pos, 4, "CP0")
        chunkSize := NumGet(buf, pos + 4, "UInt")
        chunkData := pos + 8
        if (chunkId = "fmt " && chunkSize >= 16 && chunkData + 16 <= fileLen) {
            audioFormat := NumGet(buf, chunkData, "UShort")
            bitsPerSample := NumGet(buf, chunkData + 14, "UShort")
        } else if (chunkId = "data") {
            dataOffset := chunkData
            dataSize := Min(chunkSize, fileLen - chunkData)
            break
        }
        ; Chunks are word-aligned (padded to even byte boundary)
        pos := chunkData + chunkSize + (chunkSize & 1)
    }

    ; Strictly only inspect standard 16-bit signed PCM
    if (audioFormat != 1 || bitsPerSample != 16 || dataSize < 2)
        return false

    sampleCount := dataSize // 2
    step := Max(1, sampleCount // 15000)
    idx := 0
    while (idx < sampleCount) {
        sample := NumGet(buf, dataOffset + idx * 2, "Short")
        if (Abs(sample) >= maxPeak)
            return false
        idx += step
    }
    return true
}

; ---------------------------------------------------------------------
; API Key Loader (.env first, then GROQ_API_KEY environment variable)
; ---------------------------------------------------------------------
LoadGroqApiKey(path) {
    if FileExist(path) {
        content := FileRead(path, "UTF-8")
        if (SubStr(content, 1, 1) = Chr(0xFEFF))
            content := SubStr(content, 2)
        for rawLine in StrSplit(content, "`n", "`r") {
            line := Trim(rawLine)
            if (line = "" || SubStr(line, 1, 1) = "#")
                continue
            if RegExMatch(line, "^(?:export\s+)?GROQ_API_KEY\s*=\s*(.*)$", &m) {
                val := Trim(m[1])
                if (StrLen(val) >= 2) {
                    first := SubStr(val, 1, 1)
                    last := SubStr(val, -1)
                    if ((first = '"' && last = '"') || (first = "'" && last = "'"))
                        val := SubStr(val, 2, StrLen(val) - 2)
                }
                if (val != "")
                    return val
            }
        }
    }
    return Trim(EnvGet("GROQ_API_KEY"))
}

; ---------------------------------------------------------------------
; Audio Recorder (Windows MCI, atomic 16 kHz / 16-bit / mono PCM)
; ---------------------------------------------------------------------
class AudioRecorder {
    alias := "groq_stt_rec"
    isRecording := false
    currentPath := ""
    startTick := 0
    sampleRate := 16000
    bitsPerSample := 16
    channels := 1
    usedCustomFormat := false

    __New(sampleRate := 16000, bitsPerSample := 16, channels := 1) {
        this.sampleRate := sampleRate
        this.bitsPerSample := bitsPerSample
        this.channels := channels
    }

    Start(outputPath) {
        if this.isRecording
            return { ok: false, error: "Already recording." }

        if FileExist(outputPath) {
            try FileDelete(outputPath)
        }

        this._Send("close " this.alias)
        err := this._Send("open new type waveaudio alias " this.alias)
        if (err != 0)
            return { ok: false, error: "Failed to open microphone: " this._GetError(err) }

        bytesPerSec := this.sampleRate * this.channels * (this.bitsPerSample // 8)
        align := this.channels * (this.bitsPerSample // 8)
        setCmd := "set " this.alias
            . " time format ms format tag pcm"
            . " bitspersample " this.bitsPerSample
            . " channels " this.channels
            . " samplespersec " this.sampleRate
            . " bytespersec " bytesPerSec
            . " alignment " align

        if (this._Send(setCmd) = 0) {
            this.usedCustomFormat := true
        } else {
            this.usedCustomFormat := false
            this._Send("close " this.alias)
            err := this._Send("open new type waveaudio alias " this.alias)
            if (err != 0)
                return { ok: false, error: "Failed to re-open microphone: " this._GetError(err) }
            this._Send("set " this.alias " time format ms")
        }

        err := this._Send("record " this.alias)
        if (err != 0) {
            msg := this._GetError(err)
            this._Send("close " this.alias)
            return { ok: false, error: "Failed to start recording: " msg }
        }

        this.isRecording := true
        this.currentPath := outputPath
        this.startTick := A_TickCount
        return { ok: true }
    }

    Stop() {
        if !this.isRecording
            return { ok: false, error: "Not recording." }

        durationMs := A_TickCount - this.startTick
        targetPath := this.currentPath

        stopErr := this._Send("stop " this.alias)
        if (stopErr != 0) {
            msg := this._GetError(stopErr)
            this._Reset()
            return { ok: false, error: "Failed to stop recording: " msg }
        }

        if FileExist(targetPath) {
            try FileDelete(targetPath)
        }

        saveErr := this._Send('save ' this.alias ' "' targetPath '"')
        this._Reset()

        if (saveErr != 0)
            return { ok: false, error: "Failed to save recording: " this._GetError(saveErr) }
        if !FileExist(targetPath)
            return { ok: false, error: "Recording file was not created." }

        sizeBytes := FileGetSize(targetPath)
        if (sizeBytes <= 44)
            return { ok: false, error: "Recording appears empty (check default mic in Windows Sound settings)." }

        return { ok: true, path: targetPath, durationMs: durationMs, sizeBytes: sizeBytes }
    }

    Cancel() {
        if !this.isRecording
            return
        this._Send("stop " this.alias)
        path := this.currentPath
        this._Reset()
        if (path != "" && FileExist(path)) {
            try FileDelete(path)
        }
    }

    ElapsedMs() => this.isRecording ? (A_TickCount - this.startTick) : 0

    _Reset() {
        this._Send("close " this.alias)
        this.isRecording := false
        this.currentPath := ""
        this.startTick := 0
    }

    _Send(cmd) => DllCall("winmm\mciSendStringW", "Str", cmd, "Ptr", 0, "UInt", 0, "Ptr", 0, "Int")

    _GetError(code) {
        buf := Buffer(512, 0)
        if DllCall("winmm\mciGetErrorStringW", "UInt", code, "Ptr", buf.Ptr, "UInt", 256, "Int")
            return StrGet(buf.Ptr, "UTF-16")
        return "MCI error " code
    }
}

; ---------------------------------------------------------------------
; Groq API Client (WinHttp COM keep-alive, zero subprocess spawns)
; ---------------------------------------------------------------------
class GroqClient {
    apiKey := ""
    primaryModel := "whisper-large-v3-turbo"
    fallbackModel := "whisper-large-v3"
    cleanupModel := "qwen/qwen3.8-27b"
    cleanupPrompt := ""
    translatePrompt := ""
    localUrl := "http://127.0.0.1:8178/inference"
    timeoutMs := 20000
    cleanupTimeoutMs := 6000
    http := 0
    cancelRequested := false
    transcribeUrl := "https://api.groq.com/openai/v1/audio/transcriptions"
    translateUrl := "https://api.groq.com/openai/v1/audio/translations"
    chatUrl := "https://api.groq.com/openai/v1/chat/completions"

    __New(cfg) {
        this.apiKey := cfg.apiKey
        this.primaryModel := cfg.primaryModel
        this.fallbackModel := cfg.fallbackModel
        this.cleanupModel := cfg.cleanupModel
        this.cleanupPrompt := cfg.cleanupPrompt
        this.translatePrompt := cfg.translatePrompt
        this.localUrl := cfg.localUrl
        this.timeoutMs := cfg.timeoutMs
        this._NewHttp()
    }

    Cancel() {
        this.cancelRequested := true
        try {
            if IsObject(this.http)
                this.http.Abort()
        }
    }

    _NewHttp() {
        h := ComObject("WinHttp.WinHttpRequest.5.1")
        h.SetTimeouts(5000, 8000, 12000, this.timeoutMs)
        this.http := h
    }

    TranscribeAuto(wavPath, alwaysTranslate := false, onStage := 0) {
        this.cancelRequested := false
        wavBuf := this._ReadFileBuffer(wavPath)
        if !IsObject(wavBuf)
            return { ok: false, error: "Could not read recorded audio file." }

        if (wavBuf.Size > 25690112)
            return { ok: false, error: "Recording exceeds Groq's 25 MB free-tier file limit." }

        if (alwaysTranslate)
            return this._TranslateBuf(wavBuf, "auto", 0, onStage, "Translating to English (v3)...")

        fields := Map(
            "model", this.primaryModel,
            "response_format", "verbose_json",
            "temperature", "0"
        )
        res := this._PostMultipart(this.transcribeUrl, wavBuf, fields, onStage, "Transcribing (turbo)...")
        if !res.ok
            return res

        lang := ""
        text := ""
        duration := 0
        try {
            parsed := JsonDecoder.Parse(res.body)
            if (parsed is Map) {
                if parsed.Has("language")
                    lang := StrLower(Trim(String(parsed["language"])))
                if parsed.Has("text")
                    text := Trim(String(parsed["text"]))
                if parsed.Has("duration")
                    duration := parsed["duration"]
            }
        } catch as err {
            return { ok: false, error: "Could not parse Groq response: " err.Message }
        }

        if this._NeedsTranslation(lang, text) {
            label := (lang != "" && lang != "english" && lang != "en")
                ? "Detected " StrTitle(lang) " → translating (v3)..."
                : "Translating Tamil → English (v3)..."
            return this._TranslateBuf(wavBuf, lang != "" ? lang : "tamil", duration, onStage, label)
        }

        return {
            ok: true,
            text: text,
            model: this.primaryModel,
            language: (lang != "" ? lang : "english"),
            translated: false,
            duration: duration
        }
    }

    ForceTranslate(wavPath, onStage := 0) {
        this.cancelRequested := false
        wavBuf := this._ReadFileBuffer(wavPath)
        if !IsObject(wavBuf)
            return { ok: false, error: "Could not read recorded audio file." }
        return this._TranslateBuf(wavBuf, "auto", 0, onStage, "Translating last clip (v3)...")
    }

    ; Local whisper.cpp server transcription (no auth header, reuses _BuildMultipart + WinHttp)
    TranscribeLocal(wavPath, translate := true, onStage := 0) {
        this.cancelRequested := false
        wavBuf := this._ReadFileBuffer(wavPath)
        if !IsObject(wavBuf)
            return { ok: false, error: "Could not read recorded audio file." }

        fields := Map(
            "response_format", "json",
            "temperature", "0.0",
            "translate", translate ? "true" : "false"
        )
        mp := this._BuildMultipart(wavBuf, "audio.wav", fields)
        localUrl := this.localUrl
        tStart := A_TickCount
        try {
            h := ComObject("WinHttp.WinHttpRequest.5.1")
            h.SetTimeouts(2000, 3000, 5000, 60000)
            h.Open("POST", localUrl, true)
            h.SetRequestHeader("Content-Type", mp.contentType)
            h.Send(mp.body)
            loop {
                if (this.cancelRequested) {
                    try h.Abort()
                    return { ok: false, cancelled: true, error: "Cancelled" }
                }
                if h.WaitForResponse(0.05)
                    break
                if (A_TickCount - tStart >= 60000) {
                    try h.Abort()
                    return { ok: false, error: "Local Whisper timed out after 60s." }
                }
                Sleep(10)
            }
            if (h.Status < 200 || h.Status >= 300)
                return { ok: false, error: "Local Whisper HTTP " h.Status }
            body := ""
            try {
                raw := h.ResponseBody
                len := raw.MaxIndex() - raw.MinIndex() + 1
                pData := 0
                DllCall("oleaut32\SafeArrayAccessData", "ptr", ComObjValue(raw), "ptr*", &pData)
                try body := StrGet(pData, len, "UTF-8")
                finally DllCall("oleaut32\SafeArrayUnaccessData", "ptr", ComObjValue(raw))
            } catch {
                body := h.ResponseText
            }
            parsed := JsonDecoder.Parse(body)
            txt := (parsed is Map && parsed.Has("text")) ? Trim(String(parsed["text"]), " `t`r`n") : ""
            return {
                ok: true,
                text: txt,
                model: "whisper.cpp",
                language: "auto",
                translated: translate,
                duration: 0
            }
        } catch as err {
            return { ok: false, error: "Local Whisper error: " err.Message }
        }
    }

    ; Fail-open light cleanup via Groq Chat Completions (returns { ok: false } on any error/guard rejection)
    LightCleanup(rawText, onStage := 0) {
        this.cancelRequested := false
        if (this.apiKey = "" || Trim(rawText) = "")
            return { ok: false }

        extra := InStr(this.cleanupModel, "openai/gpt-oss-") ? ',"reasoning_effort":"low"' : ""
        payload := '{"model":"' this._JsonEsc(this.cleanupModel) '","temperature":0,"max_completion_tokens":512' extra
            . ',"messages":[{"role":"system","content":"' this._JsonEsc(this.cleanupPrompt) '"}'
            . ',{"role":"user","content":"' this._JsonEsc(rawText) '"}]}'

        nBytes := StrPut(payload, "UTF-8") - 1
        bodyArr := ComObjArray(0x11, nBytes) ; VT_UI1
        pData := 0
        DllCall("oleaut32\SafeArrayAccessData", "ptr", ComObjValue(bodyArr), "ptr*", &pData)
        try StrPut(payload, pData, nBytes, "UTF-8")
        finally DllCall("oleaut32\SafeArrayUnaccessData", "ptr", ComObjValue(bodyArr))

        tStart := A_TickCount
        try {
            if !IsObject(this.http)
                this._NewHttp()
            this.http.Open("POST", this.chatUrl, true)
            this.http.SetRequestHeader("Authorization", "Bearer " this.apiKey)
            this.http.SetRequestHeader("Content-Type", "application/json; charset=utf-8")
            this.http.Send(bodyArr)

            loop {
                if (this.cancelRequested) {
                    try this.http.Abort()
                    this._NewHttp()
                    return { ok: false }
                }
                if this.http.WaitForResponse(0.05)
                    break
                if (A_TickCount - tStart >= this.cleanupTimeoutMs) {
                    try this.http.Abort()
                    this._NewHttp()
                    return { ok: false }
                }
                Sleep(10)
            }

            if (this.http.Status < 200 || this.http.Status >= 300)
                return { ok: false }

            parsed := JsonDecoder.Parse(this._ReadUtf8Response())
            if !(parsed is Map && parsed.Has("choices") && parsed["choices"].Length >= 1)
                return { ok: false }
            msg := parsed["choices"][1]["message"]
            cleaned := msg.Has("content") ? Trim(String(msg["content"]), " `t`r`n") : ""
            if (StrLen(cleaned) >= 2 && SubStr(cleaned, 1, 1) = '"' && SubStr(cleaned, -1) = '"'
                && SubStr(rawText, 1, 1) != '"')
                cleaned := Trim(SubStr(cleaned, 2, StrLen(cleaned) - 2))

            ; Sanity guard: reject empty, severely truncated (< 20%), or chatter-bloated (> 160%) output
            origLen := StrLen(rawText)
            if (cleaned = "" || (origLen >= 10 && (StrLen(cleaned) < origLen * 0.2 || StrLen(cleaned) > origLen * 1.6)))
                return { ok: false }

            return { ok: true, text: cleaned }
        } catch {
            this._NewHttp()
            return { ok: false }
        }
    }

    _JsonEsc(s) {
        out := StrReplace(s, "\", "\\")
        out := StrReplace(out, '"', '\"')
        out := StrReplace(out, "`r", "\r")
        out := StrReplace(out, "`n", "\n")
        out := StrReplace(out, "`t", "\t")
        return out
    }

    _TranslateBuf(wavBuf, langHint := "auto", duration := 0, onStage := 0, stageLabel :=
        "Translating to English (v3)...") {
        fields := Map(
            "model", this.fallbackModel,
            "response_format", "text",
            "temperature", "0"
        )
        if (this.translatePrompt != "")
            fields["prompt"] := this.translatePrompt

        tr := this._PostMultipart(this.translateUrl, wavBuf, fields, onStage, stageLabel)
        if !tr.ok
            return tr

        return {
            ok: true,
            text: Trim(tr.body, " `t`r`n"),
            model: this.fallbackModel,
            language: langHint,
            translated: true,
            duration: duration
        }
    }

    _NeedsTranslation(lang, text) {
        if (lang != "" && lang != "english" && lang != "en")
            return true
        ; Tamil Unicode block (catches code-mixed English + Tamil / Tanglish)
        if RegExMatch(text, "[\x{0B80}-\x{0BFF}]")
            return true
        ; Other common non-Latin scripts (ignores English smart quotes, dashes, ellipsis, currency)
        if RegExMatch(text,
            "[\x{0400}-\x{04FF}\x{0600}-\x{06FF}\x{0900}-\x{097F}\x{0980}-\x{09FF}\x{0C00}-\x{0CFF}\x{0D00}-\x{0D7F}\x{3040}-\x{30FF}\x{4E00}-\x{9FFF}\x{AC00}-\x{D7AF}]"
        )
            return true
        return false
    }

    _PostMultipart(url, fileBuf, fields, onStage := 0, stageLabel := "Transcribing...") {
        if (this.apiKey = "")
            return { ok: false, error: "GROQ_API_KEY not found. Check your .env file." }

        mp := this._BuildMultipart(fileBuf, "audio.wav", fields)

        ; Async WinHttp keeps the UI and Esc hotkey responsive and shows elapsed time.
        ; Retry once ONLY if attempt #1 fails fast (< 2s), e.g. dropped idle keep-alive socket.
        loop 2 {
            tStart := A_TickCount
            lastShownSec := -1
            if HasMethod(onStage, "Call")
                onStage(stageLabel)
            try {
                if !IsObject(this.http)
                    this._NewHttp()
                this.http.Open("POST", url, true)
                this.http.SetRequestHeader("Authorization", "Bearer " this.apiKey)
                this.http.SetRequestHeader("Content-Type", mp.contentType)
                this.http.Send(mp.body)

                loop {
                    if (this.cancelRequested) {
                        try this.http.Abort()
                        this._NewHttp()
                        return { ok: false, cancelled: true, error: "Cancelled" }
                    }
                    if this.http.WaitForResponse(0.05)
                        break
                    elapsedMs := A_TickCount - tStart
                    if (elapsedMs >= this.timeoutMs) {
                        try this.http.Abort()
                        this._NewHttp()
                        return { ok: false, error: "Request timed out after " (this.timeoutMs // 1000) "s. Check connection and retry." }
                    }
                    elapsedSec := elapsedMs // 1000
                    if (elapsedSec >= 2 && elapsedSec != lastShownSec) {
                        lastShownSec := elapsedSec
                        if HasMethod(onStage, "Call")
                            onStage(stageLabel " (" elapsedSec "s)")
                    }
                    Sleep(10)
                }

                if (this.cancelRequested)
                    return { ok: false, cancelled: true, error: "Cancelled" }

                status := this.http.Status
                body := this._ReadUtf8Response()
                if (status >= 200 && status < 300)
                    return { ok: true, status: status, body: body }
                retryAfterSec := (status = 429) ? this._ParseRetryAfterSec(body) : 0
                return { ok: false, status: status, retryAfterSec: retryAfterSec, error: this._FormatHttpError(status, body) }
            } catch as err {
                if (this.cancelRequested)
                    return { ok: false, cancelled: true, error: "Cancelled" }
                this._NewHttp()
                if (A_Index = 1 && (A_TickCount - tStart) < 2000)
                    continue
                return { ok: false, error: "Network error: " err.Message }
            }
        }
    }

    _BuildMultipart(fileBuf, fileName, fields) {
        boundary := "----AHKGroq" A_TickCount Random(1000, 9999)
        crlf := "`r`n"
        head := ""
        for k, v in fields {
            head .= "--" boundary crlf
            head .= 'Content-Disposition: form-data; name="' k '"' crlf crlf
            head .= v crlf
        }
        head .= "--" boundary crlf
        head .= 'Content-Disposition: form-data; name="file"; filename="' fileName '"' crlf
        head .= "Content-Type: audio/wav" crlf crlf
        tail := crlf "--" boundary "--" crlf

        headBytes := StrPut(head, "UTF-8") - 1
        tailBytes := StrPut(tail, "UTF-8") - 1
        total := headBytes + fileBuf.Size + tailBytes

        arr := ComObjArray(0x11, total) ; VT_UI1
        pData := 0
        DllCall("oleaut32\SafeArrayAccessData", "ptr", ComObjValue(arr), "ptr*", &pData)
        try {
            StrPut(head, pData, headBytes, "UTF-8")
            DllCall("kernel32\RtlMoveMemory", "ptr", pData + headBytes, "ptr", fileBuf.Ptr, "uptr", fileBuf.Size)
            StrPut(tail, pData + headBytes + fileBuf.Size, tailBytes, "UTF-8")
        } finally {
            DllCall("oleaut32\SafeArrayUnaccessData", "ptr", ComObjValue(arr))
        }
        return { body: arr, contentType: "multipart/form-data; boundary=" boundary }
    }

    _ReadUtf8Response() {
        try {
            raw := this.http.ResponseBody
            if IsObject(raw) {
                len := raw.MaxIndex() - raw.MinIndex() + 1
                if (len <= 0)
                    return ""
                pData := 0
                DllCall("oleaut32\SafeArrayAccessData", "ptr", ComObjValue(raw), "ptr*", &pData)
                try {
                    return StrGet(pData, len, "UTF-8")
                } finally {
                    DllCall("oleaut32\SafeArrayUnaccessData", "ptr", ComObjValue(raw))
                }
            }
        }
        return this.http.ResponseText
    }

    _ReadFileBuffer(path) {
        if !FileExist(path)
            return 0
        try {
            f := FileOpen(path, "r")
            buf := Buffer(f.Length)
            if (f.Length > 0)
                f.RawRead(buf, f.Length)
            f.Close()
            return buf
        } catch {
            return 0
        }
    }

    _ParseRetryAfterSec(body) {
        ; 1. Check standard HTTP Retry-After header (seconds)
        try {
            hdr := Trim(this.http.GetResponseHeader("Retry-After"))
            if RegExMatch(hdr, "^\d+(\.\d+)?$") {
                sec := Ceil(Float(hdr))
                if (sec > 0)
                    return sec
            }
        }
        ; 2. Parse Groq's error message: e.g. "Please try again in 1m12.5s" or "in 45s" or "in 500ms"
        if (body != "") {
            if RegExMatch(body, "i)try again in\s+(?:(\d+)h)?(?:(\d+)m)?(?:(\d+(?:\.\d+)?)s)?(?:(\d+)ms)?", &m) {
                total := 0.0
                if (m[1] != "")
                    total += Integer(m[1]) * 3600
                if (m[2] != "")
                    total += Integer(m[2]) * 60
                if (m[3] != "")
                    total += Float(m[3])
                if (m[4] != "")
                    total += Integer(m[4]) / 1000.0
                if (total > 0)
                    return Ceil(total)
            }
        }
        ; 3. Fallback: 60s (standard Groq per-minute window)
        return 60
    }

    _FormatHttpError(httpCode, body) {
        apiMsg := ""
        if (body != "") {
            try {
                parsed := JsonDecoder.Parse(body)
                if (parsed is Map && parsed.Has("error")) {
                    errObj := parsed["error"]
                    if (errObj is Map && errObj.Has("message"))
                        apiMsg := String(errObj["message"])
                    else if (errObj is String)
                        apiMsg := errObj
                }
            }
        }
        switch httpCode {
            case 401: return "Invalid Groq API key (401). Check GROQ_API_KEY in .env."
            case 403: return "Access denied by Groq API (403)." (apiMsg != "" ? " " apiMsg : "")
            case 413: return "Audio file is too large for Groq's limit (413)."
            case 429: return "Groq rate limit reached (429). Wait a moment and retry."
            default: return apiMsg != "" ? "Groq API error (" httpCode "): " apiMsg : "Groq API error (HTTP " httpCode ")."
        }
    }
}

; ---------------------------------------------------------------------
; Floating Status Pill (large, color-coded, draggable, no focus steal)
; ---------------------------------------------------------------------
class StatusOverlay {
    enabled := true
    hotkeyLabel := "Alt+Space"
    gui := 0
    barCtrl := 0
    dotCtrl := 0
    titleCtrl := 0
    subCtrl := 0
    hideTimer := 0
    saveTimer := 0
    regionApplied := false
    isVisible := false
    suppressSave := false
    posX := ""
    posY := ""
    opacity := 185
    onPosChange := 0
    winW := 0
    winH := 0

    __New(enabled := true, hotkeyLabel := "Alt+Space", posX := "", posY := "", onPosChange := 0, opacity := 185) {
        this.enabled := enabled
        this.hotkeyLabel := hotkeyLabel
        this.posX := posX
        this.posY := posY
        this.opacity := Max(80, Min(255, opacity))
        this.onPosChange := onPosChange
        this.hideTimer := ObjBindMethod(this, "Hide")
        this.saveTimer := ObjBindMethod(this, "SaveCurrentPos")
        ; No WS_EX_TRANSPARENT so the pill can be dragged; WS_EX_NOACTIVATE keeps focus in target app
        g := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000", "GroqSTTStatus")
        g.BackColor := "121216"
        g.MarginX := 0
        g.MarginY := 0
        this.barCtrl := g.Add("Text", "x0 y0 w6 h56 BackgroundEF4444", "")
        g.SetFont("s17 bold", "Segoe UI")
        this.dotCtrl := g.Add("Text", "x15 y11 w22 h32 Center cEF4444 Background121216", "●")
        g.SetFont("s12 bold", "Segoe UI")
        this.titleCtrl := g.Add("Text", "x42 y8 w258 h23 cFFFFFF Background121216", "")
        g.SetFont("s9 norm", "Segoe UI")
        this.subCtrl := g.Add("Text", "x42 y31 w258 h17 cA1A1AA Background121216", "")
        ; 5-bar compact live voice visualizer (tight right margin, hidden when idle)
        this.eqBars := []
        this.eqLevels := [0.0, 0.0, 0.0, 0.0, 0.0]
        this.eqVisible := false
        loop 5 {
            bx := 264 + (A_Index - 1) * 7
            b := g.Add("Text", "x" bx " y26 w4 h4 Background52525B Hidden", "")
            this.eqBars.Push(b)
        }
        this.gui := g

        OnMessage(0x0201, ObjBindMethod(this, "_OnLButtonDown"))   ; WM_LBUTTONDOWN -> drag
        OnMessage(0x0003, ObjBindMethod(this, "_OnMove"))          ; WM_MOVE -> debounced persist
        OnMessage(0x0232, ObjBindMethod(this, "_OnExitSizeMove"))  ; WM_EXITSIZEMOVE -> persist pos
    }

    _OnLButtonDown(wParam, lParam, msg, hwnd) {
        if !this.gui
            return
        root := DllCall("GetAncestor", "ptr", hwnd, "uint", 2, "ptr") ; GA_ROOT
        if (root = this.gui.Hwnd) {
            DllCall("ReleaseCapture")
            PostMessage(0x00A1, 2, , , "ahk_id " this.gui.Hwnd) ; WM_NCLBUTTONDOWN, HTCAPTION
            return 0
        }
    }

    _OnMove(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd || !this.isVisible || this.suppressSave)
            return
        SetTimer(this.saveTimer, -250)
    }

    _OnExitSizeMove(wParam, lParam, msg, hwnd) {
        if (!this.gui || hwnd != this.gui.Hwnd)
            return
        this.SaveCurrentPos()
    }

    SaveCurrentPos() {
        SetTimer(this.saveTimer, 0)
        if (!this.gui || !this.isVisible || this.suppressSave)
            return
        try WinGetPos(&nx, &ny, , , this.gui.Hwnd)
        catch
            return
        if (nx <= -30000 || ny <= -30000)
            return
        if (String(nx) = String(this.posX) && String(ny) = String(this.posY))
            return
        this.posX := nx
        this.posY := ny
        if HasMethod(this.onPosChange, "Call")
            this.onPosChange.Call(nx, ny)
    }

    _ComputePos(pw, ph, &outX, &outY) {
        if (this.posX != "" && this.posY != "") {
            try {
                cx := Integer(this.posX)
                cy := Integer(this.posY)
                vx := SysGet(76) ; SM_XVIRTUALSCREEN
                vy := SysGet(77) ; SM_YVIRTUALSCREEN
                vw := SysGet(78) ; SM_CXVIRTUALSCREEN
                vh := SysGet(79) ; SM_CYVIRTUALSCREEN
                outX := Max(vx, Min(vx + vw - pw, cx))
                outY := Max(vy, Min(vy + vh - ph, cy))
                return
            }
        }
        outX := (A_ScreenWidth - pw) // 2
        outY := A_ScreenHeight - ph - 76
    }

    ResetPosition() {
        SetTimer(this.saveTimer, 0)
        this.suppressSave := true
        this.posX := ""
        this.posY := ""
        if HasMethod(this.onPosChange, "Call")
            this.onPosChange.Call("", "")
        if (this.gui && this.winW > 0) {
            this._ComputePos(this.winW, this.winH, &rx, &ry)
            WinMove(rx, ry, , , this.gui.Hwnd)
        }
        this.suppressSave := false
    }

    Show(message, accentHex := "60A5FA", autoHideMs := 0, subtitle := "") {
        if !this.enabled
            return
        SetTimer(this.hideTimer, 0)
        this.barCtrl.Opt("Background" accentHex)
        this.barCtrl.Redraw()
        this.dotCtrl.SetFont("c" accentHex)
        this.titleCtrl.Value := message
        if (subtitle = "") {
            this.subCtrl.Visible := false
            this.titleCtrl.Move(, 17)
        } else {
            this.subCtrl.Value := subtitle
            this.subCtrl.Visible := true
            this.titleCtrl.Move(, 8)
        }

        if !this.regionApplied {
            this.gui.Show("NoActivate w312 h56 x0 y0 Hide")
            WinGetPos(, , &pw, &ph, this.gui.Hwnd)
            this.winW := pw
            this.winH := ph
            r := Round(16 * A_ScreenDPI / 96)
            WinSetRegion("0-0 w" pw " h" ph " r" r "-" r, this.gui.Hwnd)
            WinSetTransparent(this.opacity, this.gui.Hwnd)
            this.regionApplied := true
        }

        ; Only position when first becoming visible so dragging never snaps back mid-update
        if !this.isVisible {
            this.suppressSave := true
            this._ComputePos(this.winW, this.winH, &px, &py)
            this.gui.Show("NoActivate x" px " y" py)
            this.isVisible := true
            this.suppressSave := false
        }

        if (autoHideMs > 0)
            SetTimer(this.hideTimer, -autoHideMs)
    }

    SetEqVisible(show) {
        this.eqVisible := show
        w := show ? 214 : 258
        try {
            this.titleCtrl.Move(, , w)
            this.subCtrl.Move(, , w)
        }
        for b in this.eqBars
            b.Visible := show
        if (!show)
            this.eqLevels := [0.0, 0.0, 0.0, 0.0, 0.0]
    }

    UpdateEq(normLevel, active := false) {
        if (!this.eqVisible || !this.isVisible)
            return
        this.eqLevels.RemoveAt(1)
        this.eqLevels.Push(normLevel)
        col := active ? "EF4444" : "52525B"
        loop 5 {
            lvl := this.eqLevels[A_Index]
            bh := Max(4, Min(28, Round(4 + lvl * 24)))
            by := 28 - (bh // 2)
            bx := 264 + (A_Index - 1) * 7
            b := this.eqBars[A_Index]
            b.Opt("Background" col)
            b.Move(bx, by, 4, bh)
            b.Redraw()
        }
    }

    ShowRecording(elapsedSec) => this.Show(
        "Recording   " Format("{:d}:{:02d}", elapsedSec // 60, Mod(elapsedSec, 60)),
        "EF4444",
        0,
        "Press " this.hotkeyLabel " to stop  ·  Esc to cancel"
    )
    ShowListening(elapsedSec, silenceStopMs := 1500, speechSeen := false) => this.Show(
        "Listening...   " Format("{:d}:{:02d}", elapsedSec // 60, Mod(elapsedSec, 60)),
        "EF4444",
        0,
        speechSeen
            ? "Hearing you · stops after " Format("{:.1f}", silenceStopMs / 1000) "s silence"
            : "Speak now · waiting for speech..."
    )
    ShowProcessing(message := "Transcribing...") => this.Show(message, "F59E0B", 0, "Press Esc to cancel")
    ShowSuccess(message) => this.Show(message, cfg.accentColor, 3600)
    ShowError(message) => this.Show(message, "F87171", 6500, "Check tray icon or retry")

    Hide() {
        SetTimer(this.hideTimer, 0)
        if this.gui {
            this.SaveCurrentPos()
            this.gui.Hide()
            this.isVisible := false
        }
    }
}

; ---------------------------------------------------------------------
; Minimal JSON Decoder (supports Unicode escapes & surrogate pairs)
; ---------------------------------------------------------------------
class JsonDecoder {
    src := "", len := 0, pos := 1

    static Parse(jsonText) => JsonDecoder().Decode(jsonText)

    Decode(jsonText) {
        this.src := jsonText
        this.len := StrLen(jsonText)
        this.pos := 1
        this._SkipWs()
        if (this.pos > this.len)
            throw ValueError("Empty JSON input.")
        return this._ReadValue()
    }

    _SkipWs() {
        while (this.pos <= this.len) {
            ch := SubStr(this.src, this.pos, 1)
            if (ch = " " || ch = "`t" || ch = "`r" || ch = "`n")
                this.pos++
            else
                break
        }
    }

    _ReadValue() {
        this._SkipWs()
        if (this.pos > this.len)
            throw ValueError("Unexpected end of JSON.")
        ch := SubStr(this.src, this.pos, 1)
        if (ch = "{")
            return this._ReadObject()
        if (ch = "[")
            return this._ReadArray()
        if (ch = '"')
            return this._ReadString()
        if (ch = "t")
            return this._ReadLiteral("true", true)
        if (ch = "f")
            return this._ReadLiteral("false", false)
        if (ch = "n")
            return this._ReadLiteral("null", "")
        if (ch = "-" || (Ord(ch) >= 48 && Ord(ch) <= 57))
            return this._ReadNumber()
        throw ValueError("Unexpected JSON token '" ch "' at position " this.pos)
    }

    _ReadObject() {
        this.pos++
        obj := Map()
        this._SkipWs()
        if (this.pos <= this.len && SubStr(this.src, this.pos, 1) = "}") {
            this.pos++
            return obj
        }
        loop {
            this._SkipWs()
            key := this._ReadString()
            this._SkipWs()
            if (this.pos > this.len || SubStr(this.src, this.pos, 1) != ":")
                throw ValueError("Expected ':' at position " this.pos)
            this.pos++
            obj[key] := this._ReadValue()
            this._SkipWs()
            ch := SubStr(this.src, this.pos, 1)
            if (ch = "}") {
                this.pos++
                return obj
            }
            if (ch != ",")
                throw ValueError("Expected ',' or '}' at position " this.pos)
            this.pos++
        }
    }

    _ReadArray() {
        this.pos++
        arr := []
        this._SkipWs()
        if (this.pos <= this.len && SubStr(this.src, this.pos, 1) = "]") {
            this.pos++
            return arr
        }
        loop {
            arr.Push(this._ReadValue())
            this._SkipWs()
            ch := SubStr(this.src, this.pos, 1)
            if (ch = "]") {
                this.pos++
                return arr
            }
            if (ch != ",")
                throw ValueError("Expected ',' or ']' at position " this.pos)
            this.pos++
        }
    }

    _ReadString() {
        this.pos++
        out := ""
        while (this.pos <= this.len) {
            ch := SubStr(this.src, this.pos, 1)
            if (ch = '"') {
                this.pos++
                return out
            }
            if (ch = "\") {
                this.pos++
                esc := SubStr(this.src, this.pos, 1)
                this.pos++
                switch esc {
                    case '"': out .= '"'
                    case "\": out .= "\"
                    case "/": out .= "/"
                    case "b": out .= Chr(8)
                    case "f": out .= Chr(12)
                    case "n": out .= "`n"
                    case "r": out .= "`r"
                    case "t": out .= "`t"
                    case "u":
                        hex := SubStr(this.src, this.pos, 4)
                        this.pos += 4
                        code := Integer("0x" hex)
                        if (code >= 0xD800 && code <= 0xDBFF && SubStr(this.src, this.pos, 2) = "\u") {
                            low := Integer("0x" SubStr(this.src, this.pos + 2, 4))
                            if (low >= 0xDC00 && low <= 0xDFFF) {
                                this.pos += 6
                                code := 0x10000 + ((code - 0xD800) << 10) + (low - 0xDC00)
                            }
                        }
                        out .= Chr(code)
                    default:
                        throw ValueError("Invalid escape '\" esc "'")
                }
            } else {
                out .= ch
                this.pos++
            }
        }
        throw ValueError("Unterminated JSON string.")
    }

    _ReadLiteral(literal, value) {
        this.pos += StrLen(literal)
        return value
    }

    _ReadNumber() {
        if !RegExMatch(SubStr(this.src, this.pos), "^-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?", &m)
            throw ValueError("Invalid number at position " this.pos)
        this.pos += StrLen(m[0])
        return (InStr(m[0], ".") || InStr(m[0], "e") || InStr(m[0], "E")) ? Float(m[0]) : Integer(m[0])
    }
}
