#Requires AutoHotkey v2.0
#SingleInstance Force

; ============================================================
;  PS99 AUTO RAID MACRO v10 - CLEANED
;  Notes:
;  - Fixed hotkey block syntax
;  - Fixed global scope issues
;  - Fixed v2 function-call syntax
;  - Removed invalid #Include-inside-function usage
;  - Simplified screenshot sending so the script stays stable
; ============================================================

; ============================================================
;  DISCORD CONFIG
; ============================================================
global WEBHOOK_URL := ""
global BOT_TOKEN   := ""
global CHANNEL_ID  := ""
global LAST_MSG_ID := "0"
global DISCORD_SS  := true

; ============================================================
;  DEFAULT CONFIG
; ============================================================
global CORDS := Map(
    "AutoRaid", [296, 531],
    "Lever",    [511, 496],
    "OkayBtn",  [734, 741]
)

global WALK_DOOR      := 4000
global WALK_BOSS      := 6000
global BOSS_KILL      := 25000
global RAID_DOWNTIME  := 27000
global AUTO_DELAY     := 4000
global LOADING_SCREEN := 4000

global CLICK_AREA := Map(
    "x1", 375, "y1", 214,
    "x2", 1488, "y2", 785
)

; ---- Runtime state ----
global toggle         := false
global paused         := false
global dryRun         := false
global loopsDone      := 0
global isHeroic       := false
global loopStartTime  := 0
global sessionStart   := 0
global lastPixelHash  := ""
global frozenCounter  := 0
global freezeRestarts := 0
global FREEZE_THRESH  := 5
global MAX_FREEZE_RST := 3
global loopTimings    := []
global maxLoops       := 0

; ============================================================
;  TRAY
; ============================================================
A_TrayMenu.Delete()
A_TrayMenu.Add("▶ Start", (*) => StartMacro())
A_TrayMenu.Add("■ Stop", (*) => StopMacro())
A_TrayMenu.Add("⏸ Pause", (*) => TogglePause())
A_TrayMenu.Add()
A_TrayMenu.Add("📋 Open Log", (*) => Run('notepad.exe "' A_ScriptDir '\PS99_log.txt"'))
A_TrayMenu.Add()
A_TrayMenu.Add("Exit", (*) => (ForceRelease(), ExitApp()))
A_IconTip := "PS99 Auto Raid"

; ============================================================
;  GUI HELPERS
; ============================================================
Section(label, y) {
    global MyGui
    MyGui.SetFont("s8 bold", "Segoe UI")
    MyGui.Add("Text", "x10 y" y " w280 BackgroundTrans c0x888888", label)
    MyGui.SetFont("s9 norm", "Segoe UI")
}

Div(y) {
    global MyGui
    MyGui.Add("Text", "x10 y" y " w280 h1 BackgroundTrans c0x2A2A2A", "")
}

AddCoordRow(label, y, x1, y1) {
    global MyGui
    MyGui.Add("Text", "x10 y" y " w100 BackgroundTrans c0xFFFFFF", label)
    ex := MyGui.Add("Edit", "x115 y" (y-3) " w55 Background0x1A1A1A c0xFFFFFF", x1)
    MyGui.Add("Text", "x174 y" y " w10 BackgroundTrans c0x555555", "/")
    ey := MyGui.Add("Edit", "x184 y" (y-3) " w55 Background0x1A1A1A c0xFFFFFF", y1)
    return [ex, ey]
}

AddTimingRow(label, y, defaultVal) {
    global MyGui
    MyGui.Add("Text", "x10 y" y " w130 BackgroundTrans c0xFFFFFF", label)
    ctrl := MyGui.Add("Edit", "x175 y" (y-3) " w80 Background0x1A1A1A c0xFFFFFF", defaultVal)
    MyGui.Add("UpDown", "Range0-999990", defaultVal)
    ctrl.OnEvent("Change", (*) => SnapTo10(ctrl))
    return ctrl
}

; ============================================================
;  GUI
; ============================================================
global MyGui := Gui("+AlwaysOnTop", "PS99 Auto Raid")
MyGui.BackColor := "0x0D0D0D"

MyGui.SetFont("s12 bold", "Segoe UI")
MyGui.Add("Text", "x10 y14 w280 Center BackgroundTrans c0xFFFFFF", "PS99 AUTO RAID")
MyGui.SetFont("s8 norm", "Segoe UI")
MyGui.Add("Text", "x10 y33 w280 Center BackgroundTrans c0x555555", "v10  —  F5 Start/Stop   F8 Stop   F9 Single Loop   F7 Pause")
Div(48)

; ---- Mode ----
Section("RAID MODE", 56)
global NormalBtn := MyGui.Add("Radio", "x10 y72 c0xFFFFFF Checked", "Normal / HC / NM")
global HeroicBtn := MyGui.Add("Radio", "x175 y72 c0xFFFFFF", "Heroic")
NormalBtn.OnEvent("Click", OnModeChange)
HeroicBtn.OnEvent("Click", OnModeChange)
global DryRunChk := MyGui.Add("CheckBox", "x10 y90 c0xFFAA00", "Dry run (no clicks — test timing only)")
Div(108)

; ---- Coords ----
Section("CLICK COORDINATES  (x / y)", 116)
ar := AddCoordRow("AutoRaid btn:", 134, CORDS["AutoRaid"][1], CORDS["AutoRaid"][2])
lv := AddCoordRow("Lever btn:", 158, CORDS["Lever"][1], CORDS["Lever"][2])
ok := AddCoordRow("Okay btn:", 182, CORDS["OkayBtn"][1], CORDS["OkayBtn"][2])

global ARX := ar[1], ARY := ar[2]
global LVX := lv[1], LVY := lv[2]
global OKX := ok[1], OKY := ok[2]

global LeverRowNote := MyGui.Add("Text", "x10 y158 w280 BackgroundTrans c0x444444", "Lever btn: not used in this mode")
LeverRowNote.Visible := false
Div(200)

; ---- Autoclicker area ----
Section("AUTOCLICKER AREA  (x1 y1 → x2 y2)", 208)
MyGui.Add("Text", "x10 y226 w25 BackgroundTrans c0x888888", "x1:")
global ACX1 := MyGui.Add("Edit", "x30 y223 w52 Background0x1A1A1A c0xFFFFFF", CLICK_AREA["x1"])
MyGui.Add("Text", "x88 y226 w25 BackgroundTrans c0x888888", "y1:")
global ACY1 := MyGui.Add("Edit", "x108 y223 w52 Background0x1A1A1A c0xFFFFFF", CLICK_AREA["y1"])
MyGui.Add("Text", "x166 y226 w25 BackgroundTrans c0x888888", "x2:")
global ACX2 := MyGui.Add("Edit", "x186 y223 w52 Background0x1A1A1A c0xFFFFFF", CLICK_AREA["x2"])
MyGui.Add("Text", "x244 y226 w25 BackgroundTrans c0x888888", "y2:")
global ACY2 := MyGui.Add("Edit", "x10 y244 w52 Background0x1A1A1A c0xFFFFFF", CLICK_AREA["y2"])
Div(264)

; ---- Timing ----
Section("TIMING  (▲▼ = ±10ms)", 272)
global WalkDoorEdit := AddTimingRow("Walk to door:",   290, WALK_DOOR)
global WalkBossEdit := AddTimingRow("Walk to boss:",   315, WALK_BOSS)
global BossKillEdit := AddTimingRow("Boss kill time:", 340, BOSS_KILL)
global RaidTimeEdit := AddTimingRow("Raid downtime:",  365, RAID_DOWNTIME)
global LoadEdit     := AddTimingRow("Loading screen:", 390, LOADING_SCREEN)
Div(410)

; ---- Loops ----
Section("LOOPS  (0 = ∞)", 418)
global LoopEdit := MyGui.Add("Edit", "x175 y415 w80 Background0x1A1A1A c0xFFFFFF", "0")
MyGui.Add("UpDown", "Range0-9999", 0)
Div(436)

; ---- Safety ----
Section("SAFETY", 444)
global FreezeChk   := MyGui.Add("CheckBox", "x10 y460 c0xFFFFFF Checked", "Auto-rejoin on freeze / lag")
global FocusChk    := MyGui.Add("CheckBox", "x10 y478 c0xFFFFFF Checked", "Pause if Roblox loses focus")
global WatchdogChk := MyGui.Add("CheckBox", "x10 y496 c0xFFFFFF Checked", "Watchdog (restart stuck loops)")
global SoundChk    := MyGui.Add("CheckBox", "x10 y514 c0xFFFFFF Checked", "Sound alerts on errors")
global IdleChk     := MyGui.Add("CheckBox", "x10 y532 c0xFFFFFF Checked", "Random idle pauses between loops")
Div(552)

; ---- Discord ----
Section("DISCORD", 560)
MyGui.Add("Text", "x10 y578 w60 BackgroundTrans c0x888888", "Webhook:")
global WebhookEdit := MyGui.Add("Edit", "x75 y575 w215 Background0x1A1A1A c0xFFFFFF", WEBHOOK_URL)
MyGui.Add("Text", "x10 y600 w60 BackgroundTrans c0x888888", "Bot token:")
global BotEdit := MyGui.Add("Edit", "x75 y597 w215 Background0x1A1A1A c0xFFFFFF Password", BOT_TOKEN)
MyGui.Add("Text", "x10 y622 w60 BackgroundTrans c0x888888", "Channel:")
global ChanEdit := MyGui.Add("Edit", "x75 y619 w215 Background0x1A1A1A c0xFFFFFF", CHANNEL_ID)
global SSChk := MyGui.Add("CheckBox", "x10 y642 c0xFFFFFF Checked", "Send screenshots with notifications")
Div(662)

; ---- Profile ----
Section("PROFILE", 670)
MyGui.SetFont("s9 norm", "Segoe UI")
global SaveBtn := MyGui.Add("Button", "x10  y686 w85 h24", "💾 Save")
global LoadBtn := MyGui.Add("Button", "x100 y686 w85 h24", "📂 Load")
global ResetBtn := MyGui.Add("Button", "x190 y686 w95 h24", "↺ Defaults")
SaveBtn.OnEvent("Click", SaveProfile)
LoadBtn.OnEvent("Click", LoadProfile)
ResetBtn.OnEvent("Click", ResetDefaults)
Div(718)

; ---- Status ----
MyGui.SetFont("s9 norm", "Segoe UI")
global StatusTxt  := MyGui.Add("Text", "x10 y726 w280 BackgroundTrans c0xFFFFFF", "Status: Idle")
global LoopTxt    := MyGui.Add("Text", "x10 y744 w280 BackgroundTrans c0x888888", "Loops done: 0")
global TimerTxt   := MyGui.Add("Text", "x10 y762 w280 BackgroundTrans c0x555555", "Loop time: —")
global SessionTxt := MyGui.Add("Text", "x10 y780 w280 BackgroundTrans c0x444444", "Session: —")
global AvgTxt     := MyGui.Add("Text", "x10 y798 w280 BackgroundTrans c0x444444", "Avg loop: —")
Div(816)

; ---- Buttons ----
MyGui.SetFont("s9 bold", "Segoe UI")
global StartBtn := MyGui.Add("Button", "x10  y824 w85 h30", "▶ START")
global StopBtn  := MyGui.Add("Button", "x100 y824 w85 h30", "■ STOP")
global PauseBtn := MyGui.Add("Button", "x190 y824 w95 h30", "⏸ PAUSE")
MyGui.SetFont("s8 norm", "Segoe UI")
MyGui.Add("Text", "x10 y862 w280 Center BackgroundTrans c0x444444", "Randomized timing  •  Human-like behavior")

StartBtn.OnEvent("Click", StartMacro)
StopBtn.OnEvent("Click", StopMacro)
PauseBtn.OnEvent("Click", TogglePause)
MyGui.OnEvent("Close", (*) => (ForceRelease(), ExitApp()))
MyGui.Show("w300 h885")

; ---- Timers ----
SetTimer(UpdateLoopTimer, 1000)
SetTimer(PollDiscordCmds, 3000)
SetTimer(UpdateSessionTime, 5000)

; ============================================================
;  HOTKEYS
; ============================================================
F5::
{
    global toggle
    if (toggle)
        StopMacro()
    else
        StartMacro()
}

F8::
{
    StopMacro()
}

F9::
{
    RunSingleLoop()
}

F7::
{
    TogglePause()
}

; ============================================================
;  START / STOP / PAUSE
; ============================================================
StartMacro(*) {
    global toggle, paused, loopsDone, isHeroic, sessionStart, freezeRestarts
    global WALK_DOOR, WALK_BOSS, BOSS_KILL, RAID_DOWNTIME, LOADING_SCREEN
    global WEBHOOK_URL, BOT_TOKEN, CHANNEL_ID, DISCORD_SS, maxLoops, dryRun
    global loopTimings
    global DryRunChk, HeroicBtn, WebhookEdit, BotEdit, ChanEdit, SSChk, LoopEdit
    global ARX, ARY, LVX, LVY, OKX, OKY
    global ACX1, ACY1, ACX2, ACY2
    global WalkDoorEdit, WalkBossEdit, BossKillEdit, RaidTimeEdit, LoadEdit
    global CORDS, CLICK_AREA

    if (toggle)
        return

    toggle := true
    paused := false
    loopsDone := 0
    freezeRestarts := 0
    sessionStart := A_TickCount
    loopTimings := []

    dryRun := (DryRunChk.Value = 1)
    isHeroic := (HeroicBtn.Value = 1)
    WEBHOOK_URL := WebhookEdit.Value
    BOT_TOKEN := BotEdit.Value
    CHANNEL_ID := ChanEdit.Value
    DISCORD_SS := (SSChk.Value = 1)

    try {
        maxLoops := Integer(LoopEdit.Value)
    } catch {
        maxLoops := 0
    }

    CORDS["AutoRaid"] := [SafeInt(ARX.Value), SafeInt(ARY.Value)]
    CORDS["Lever"]    := [SafeInt(LVX.Value), SafeInt(LVY.Value)]
    CORDS["OkayBtn"]  := [SafeInt(OKX.Value), SafeInt(OKY.Value)]

    CLICK_AREA["x1"] := SafeInt(ACX1.Value)
    CLICK_AREA["y1"] := SafeInt(ACY1.Value)
    CLICK_AREA["x2"] := SafeInt(ACX2.Value)
    CLICK_AREA["y2"] := SafeInt(ACY2.Value)

    WALK_DOOR      := SafeInt(WalkDoorEdit.Value, WALK_DOOR)
    WALK_BOSS      := SafeInt(WalkBossEdit.Value, WALK_BOSS)
    BOSS_KILL      := SafeInt(BossKillEdit.Value, BOSS_KILL)
    RAID_DOWNTIME  := SafeInt(RaidTimeEdit.Value, RAID_DOWNTIME)
    LOADING_SCREEN := SafeInt(LoadEdit.Value, LOADING_SCREEN)

    label := ""
    if (dryRun)
        label .= " [DRY RUN]"
    if (isHeroic)
        label .= " [Heroic]"

    SetStatus("Starting" label "...")
    LogWrite("=== Session started" label " ===")
    DiscordNotify("🟢 Macro started" label, true)

    if (!dryRun) {
        clickSpot(CORDS["AutoRaid"], 1000)
        Sleep(AUTO_DELAY)
        Sleep(LOADING_SCREEN)
    }

    while (toggle) {
        if (paused) {
            Sleep(200)
            continue
        }

        if (maxLoops > 0 && loopsDone >= maxLoops) {
            StopMacro()
            break
        }

        SetStatus("Loop " (loopsDone + 1) label "...")
        t1 := A_TickCount
        RunRaidLoop()

        if (!toggle)
            break

        loopsDone++
        loopTimings.Push(A_TickCount - t1)
        LoopTxt.Value := "Loops done: " loopsDone

        if (IdleChk.Value = 1) {
            idleMs := Random(2000, 5000)
            SetStatus("Idle pause " Round(idleMs / 1000, 1) "s...")
            Sleep(idleMs)
        }
    }
}

StopMacro(*) {
    global toggle, paused, loopsDone, TimerTxt, PauseBtn
    toggle := false
    paused := false
    ForceRelease()
    SetStatus("Stopped — " loopsDone " loops completed")
    TimerTxt.Value := "Loop time: —"
    PauseBtn.Text := "⏸ PAUSE"
    LogWrite("=== Session stopped. Loops: " loopsDone " ===")
    DiscordNotify("🔴 Macro stopped — " loopsDone " loops completed", true)
}

TogglePause(*) {
    global paused, toggle, PauseBtn
    if (!toggle)
        return

    paused := !paused
    if (paused) {
        ForceRelease()
        SetStatus("PAUSED — F7 or ⏸ to resume")
        PauseBtn.Text := "▶ RESUME"
        DiscordNotify("⏸ Macro paused")
    } else {
        SetStatus("Resumed...")
        PauseBtn.Text := "⏸ PAUSE"
        DiscordNotify("▶ Macro resumed")
    }
}

ForceRelease() {
    Send("{w up}{a up}{s up}{d up}{e up}{Space up}{LButton up}{RButton up}")
}

RunSingleLoop(*) {
    global toggle, dryRun, isHeroic, DryRunChk, HeroicBtn
    if (toggle)
        return

    dryRun := (DryRunChk.Value = 1)
    isHeroic := (HeroicBtn.Value = 1)
    SetStatus("Running single loop...")
    RunRaidLoop()
    SetStatus("Single loop done")
}

; ============================================================
;  MAIN RAID LOOP
; ============================================================
RunRaidLoop() {
    global loopStartTime, toggle, paused, isHeroic
    global frozenCounter, lastPixelHash, freezeRestarts, dryRun
    global RAID_DOWNTIME, WALK_DOOR, WALK_BOSS, BOSS_KILL, AUTO_DELAY, LOADING_SCREEN
    global MAX_FREEZE_RST, CORDS, CLICK_AREA
    global FocusChk, WatchdogChk, FreezeChk, SoundChk

    loopStartTime := A_TickCount
    frozenCounter := 0
    lastPixelHash := ""

    if (FocusChk.Value = 1 && !WinActive("Roblox")) {
        SetStatus("Paused — waiting for Roblox focus...")
        try WinWaitActive("Roblox",, 60)
    }

    if (!dryRun) {
        Sleep(500)
        if (!RaidStarted()) {
            SetStatus("Raid didn't start — retrying...")
            LogWrite("WARNING: Raid start failed, retrying")
            clickSpot(CORDS["AutoRaid"], 1000)
            Sleep(AUTO_DELAY)
            Sleep(LOADING_SCREEN)
        }
    }

    watchdogRef := A_TickCount
    expectedMax := (RAID_DOWNTIME + WALK_DOOR + WALK_BOSS + BOSS_KILL) * 3

    startTime := A_TickCount
    while (A_TickCount - startTime < RAID_DOWNTIME) {
        if (!toggle)
            return

        while (paused)
            Sleep(200)

        if (WatchdogChk.Value = 1 && (A_TickCount - watchdogRef > expectedMax)) {
            SetStatus("Watchdog: loop stuck — restarting")
            LogWrite("WARNING: Watchdog triggered")
            DiscordNotify("⚠️ Watchdog triggered — loop was stuck, restarting")
            if (SoundChk.Value = 1)
                SoundBeep(400, 500)
            return
        }

        if (FocusChk.Value = 1 && !WinActive("Roblox")) {
            SetStatus("Paused — Roblox lost focus...")
            try WinWaitActive("Roblox",, 60)
        }

        if (FreezeChk.Value = 1 && CheckFrozen()) {
            SetStatus("Freeze detected!")
            LogWrite("WARNING: Freeze detected")
            DiscordNotify("🧊 Freeze detected — restarting Roblox", true)
            if (SoundChk.Value = 1)
                SoundBeep(300, 800)

            freezeRestarts++
            if (freezeRestarts >= MAX_FREEZE_RST) {
                SetStatus("Too many freezes — stopping macro")
                LogWrite("ERROR: Max freeze restarts reached, stopping")
                DiscordNotify("🛑 Max freeze restarts reached — macro stopped", true)
                if (SoundChk.Value = 1)
                    SoundBeep(200, 1500)
                StopMacro()
                return
            }

            HandleFreeze()
            return
        }

        if (!dryRun) {
            SmoothClick(CLICK_AREA["x1"], CLICK_AREA["y1"], CLICK_AREA["x2"], CLICK_AREA["y2"])
        } else {
            Sleep(10)
        }
    }

    if (!dryRun) {
        clickSpot(CORDS["AutoRaid"], 1000)

        if (isHeroic)
            clickSpot(CORDS["Lever"], 1000)

        Send("{d down}")
        Sleep(WALK_DOOR + Random(-200, 200))
        Send("{d up}")
        Sleep(500)

        Send("{e}")
        Sleep(800)
        if (!OkayBtnVisible()) {
            Send("{e}")
            Sleep(500)
        }
        clickSpot(CORDS["OkayBtn"], 1000)

        Send("{d down}")
        Sleep(WALK_BOSS + Random(-200, 200))
        Send("{d up}")
        Sleep(500)

        Sleep(BOSS_KILL + Random(-500, 500))

        clickSpot(CORDS["AutoRaid"], 0)
        Sleep(AUTO_DELAY)
        Sleep(LOADING_SCREEN)
    } else {
        SetStatus("[DRY RUN] Would walk door, boss, restart...")
        Sleep(3000)
    }

    UpdateDynamicTiming()
    LogWrite("Loop " (loopsDone + 1) " completed in " Round((A_TickCount - loopStartTime) / 1000, 1) "s")
}

; ============================================================
;  DETECTION HELPERS
; ============================================================
RaidStarted() {
    try {
        PixelGetColor(&c, 960, 540)
        return (c != 0x000000)
    } catch {
        return true
    }
}

OkayBtnVisible() {
    try {
        return PixelSearch(&px, &py, 600, 600, 1300, 850, 0x4CAF50, 30)
    } catch {
        return false
    }
}

; ============================================================
;  FREEZE DETECTION
; ============================================================
CheckFrozen() {
    global lastPixelHash, frozenCounter, FREEZE_THRESH
    try {
        PixelGetColor(&c1, 640, 400)
        PixelGetColor(&c2, 960, 540)
        PixelGetColor(&c3, 1280, 400)
        hash := c1 "|" c2 "|" c3
        if (hash = lastPixelHash) {
            frozenCounter++
            return (frozenCounter >= FREEZE_THRESH)
        }
        frozenCounter := 0
        lastPixelHash := hash
        return false
    } catch {
        return false
    }
}

HandleFreeze() {
    global LOADING_SCREEN, dryRun, CORDS, AUTO_DELAY

    ForceRelease()
    try ProcessClose("RobloxPlayerBeta.exe")
    Sleep(3000)
    try Run("roblox://experiences/start?placeId=8737899170")
    Sleep(LOADING_SCREEN * 4)

    if (!dryRun) {
        clickSpot(CORDS["AutoRaid"], 1000)
        Sleep(AUTO_DELAY)
        Sleep(LOADING_SCREEN)
    }
}

; ============================================================
;  DYNAMIC TIMING
; ============================================================
UpdateDynamicTiming() {
    global loopTimings, RAID_DOWNTIME
    global WALK_DOOR, WALK_BOSS, BOSS_KILL, AUTO_DELAY, LOADING_SCREEN, RaidTimeEdit

    if (loopTimings.Length < 3)
        return

    recent := []
    start := Max(1, loopTimings.Length - 4)

    idx := start
    while (idx <= loopTimings.Length) {
        recent.Push(loopTimings[idx])
        idx++
    }

    total := 0
    for t in recent
        total += t

    avg := total // recent.Length
    suggested := Max(5000, avg - WALK_DOOR - WALK_BOSS - BOSS_KILL - AUTO_DELAY - LOADING_SCREEN)

    if (Abs(suggested - RAID_DOWNTIME) > 2000) {
        RAID_DOWNTIME := suggested
        RaidTimeEdit.Value := suggested
        LogWrite("Dynamic timing: adjusted RAID_DOWNTIME to " suggested "ms")
    }
}

; ============================================================
;  DISCORD
; ============================================================
DiscordNotify(msg, withScreenshot := false) {
    global WEBHOOK_URL, DISCORD_SS
    if (WEBHOOK_URL = "")
        return

    try {
        if (withScreenshot && DISCORD_SS) {
            ssPath := TakeScreenshot()
            if (ssPath != "")
                DiscordSendText(msg "`nScreenshot saved locally: " ssPath)
            else
                DiscordSendText(msg)
        } else {
            DiscordSendText(msg)
        }
    } catch {
        LogWrite("WARNING: Discord notification failed")
    }
}

DiscordSendText(msg) {
    global WEBHOOK_URL
    if (WEBHOOK_URL = "")
        return

    payload := '{"username":"PS99 Macro","content":"' EscapeJson(msg) '"}'
    whr := ComObject("WinHttp.WinHttpRequest.5.1")
    whr.Open("POST", WEBHOOK_URL, false)
    whr.SetRequestHeader("Content-Type", "application/json")
    whr.Send(payload)
}

TakeScreenshot() {
    try {
        ssPath := A_ScriptDir "\ps99_ss_" A_TickCount ".png"

        ; Try Alt+PrintScreen to clipboard
        Send("!{PrintScreen}")
        Sleep(500)

        psCmd :=
        (
        "Add-Type -AssemblyName System.Windows.Forms; " .
        "Add-Type -AssemblyName System.Drawing; " .
        "$img=[System.Windows.Forms.Clipboard]::GetImage(); " .
        "if($img -ne $null){ " .
        "$img.Save('" ssPath "', [System.Drawing.Imaging.ImageFormat]::Png) }"
        )

        RunWait('powershell.exe -NoProfile -WindowStyle Hidden -Command "' psCmd '"',, "Hide")

        if (FileExist(ssPath))
            return ssPath
        return ""
    } catch {
        return ""
    }
}

EscapeJson(str) {
    str := StrReplace(str, "\", "\\")
    str := StrReplace(str, '"', '\"')
    str := StrReplace(str, "`n", "\n")
    str := StrReplace(str, "`r", "\r")
    return str
}

; ============================================================
;  DISCORD BOT COMMAND POLLING
; ============================================================
PollDiscordCmds(*) {
    global BOT_TOKEN, CHANNEL_ID, LAST_MSG_ID
    if (BOT_TOKEN = "" || CHANNEL_ID = "")
        return

    try {
        url := "https://discord.com/api/v10/channels/" CHANNEL_ID "/messages?after=" LAST_MSG_ID "&limit=10"
        whr := ComObject("WinHttp.WinHttpRequest.5.1")
        whr.Open("GET", url, false)
        whr.SetRequestHeader("Authorization", "Bot " BOT_TOKEN)
        whr.SetRequestHeader("Content-Type", "application/json")
        whr.Send()
        resp := whr.ResponseText

        pos := 1
        while RegExMatch(resp, '"id":"(\d+)".*?"content":"([^"]+)"', &m, pos) {
            msgId := m[1]
            content := m[2]

            if (msgId > LAST_MSG_ID)
                LAST_MSG_ID := msgId

            ProcessDiscordCmd(StrLower(Trim(content)))
            pos := m.Pos + m.Len
        }
    } catch {
    }
}

ProcessDiscordCmd(cmd) {
    global toggle, paused, maxLoops, sessionStart, loopsDone
    global HeroicBtn, NormalBtn

    switch cmd {
        case "!start":
            if (!toggle) {
                DiscordReply("▶ Starting macro...")
                StartMacro()
            } else {
                DiscordReply("⚠️ Macro is already running")
            }

        case "!stop":
            if (toggle) {
                DiscordReply("■ Stopping macro...")
                StopMacro()
            } else {
                DiscordReply("⚠️ Macro is not running")
            }

        case "!pause":
            if (toggle) {
                TogglePause()
                DiscordReply(paused ? "⏸ Paused" : "▶ Resumed")
            } else {
                DiscordReply("⚠️ Macro is not running")
            }

        case "!status":
            elapsed := (A_TickCount - sessionStart) // 1000
            status := toggle ? (paused ? "⏸ Paused" : "▶ Running") : "■ Stopped"
            DiscordReply("Status: " status "`nLoops done: " loopsDone "`nSession: " Format("{:02d}:{:02d}:{:02d}", elapsed // 3600, Mod(elapsed // 60, 60), Mod(elapsed, 60)))

        case "!screenshot", "!ss":
            ssPath := TakeScreenshot()
            if (ssPath != "")
                DiscordReply("📸 Screenshot saved: " ssPath)
            else
                DiscordReply("⚠️ Screenshot failed")

        case "!loops":
            DiscordReply("Loops completed: " loopsDone)

        case "!heroic":
            HeroicBtn.Value := 1
            NormalBtn.Value := 0
            OnModeChange()
            DiscordReply("⚔️ Switched to Heroic mode")

        case "!normal":
            NormalBtn.Value := 1
            HeroicBtn.Value := 0
            OnModeChange()
            DiscordReply("🎮 Switched to Normal mode")

        case "!help":
            DiscordReply("Commands:`n!start`n!stop`n!pause`n!status`n!ss`n!loops`n!heroic`n!normal`n!help")
    }
}

DiscordReply(msg) {
    global WEBHOOK_URL
    if (WEBHOOK_URL = "")
        return
    DiscordSendText(msg)
}

; ============================================================
;  LOGGING
; ============================================================
LogWrite(msg) {
    logPath := A_ScriptDir "\PS99_log.txt"
    FileAppend("[" FormatTime(, "yyyy-MM-dd HH:mm:ss") "] " msg "`n", logPath)
}

; ============================================================
;  PROFILE SAVE / LOAD
; ============================================================
SaveProfile(*) {
    global ARX, ARY, LVX, LVY, OKX, OKY
    global ACX1, ACY1, ACX2, ACY2
    global WalkDoorEdit, WalkBossEdit, BossKillEdit, RaidTimeEdit, LoadEdit, LoopEdit
    global HeroicBtn, WebhookEdit, ChanEdit

    path := FileSelect("S", A_ScriptDir, "Save Profile", "INI Files (*.ini)")
    if (path = "")
        return

    IniWrite(ARX.Value,          path, "Coords",  "AutoRaidX")
    IniWrite(ARY.Value,          path, "Coords",  "AutoRaidY")
    IniWrite(LVX.Value,          path, "Coords",  "LeverX")
    IniWrite(LVY.Value,          path, "Coords",  "LeverY")
    IniWrite(OKX.Value,          path, "Coords",  "OkayX")
    IniWrite(OKY.Value,          path, "Coords",  "OkayY")
    IniWrite(ACX1.Value,         path, "Area",    "x1")
    IniWrite(ACY1.Value,         path, "Area",    "y1")
    IniWrite(ACX2.Value,         path, "Area",    "x2")
    IniWrite(ACY2.Value,         path, "Area",    "y2")
    IniWrite(WalkDoorEdit.Value, path, "Timing",  "WalkDoor")
    IniWrite(WalkBossEdit.Value, path, "Timing",  "WalkBoss")
    IniWrite(BossKillEdit.Value, path, "Timing",  "BossKill")
    IniWrite(RaidTimeEdit.Value, path, "Timing",  "RaidTime")
    IniWrite(LoadEdit.Value,     path, "Timing",  "Loading")
    IniWrite(LoopEdit.Value,     path, "Options", "Loops")
    IniWrite(HeroicBtn.Value,    path, "Options", "Heroic")
    IniWrite(WebhookEdit.Value,  path, "Discord", "Webhook")
    IniWrite(ChanEdit.Value,     path, "Discord", "Channel")

    SetStatus("Profile saved")
}

LoadProfile(*) {
    global ARX, ARY, LVX, LVY, OKX, OKY
    global ACX1, ACY1, ACX2, ACY2
    global WalkDoorEdit, WalkBossEdit, BossKillEdit, RaidTimeEdit, LoadEdit, LoopEdit
    global HeroicBtn, NormalBtn, WebhookEdit, ChanEdit

    path := FileSelect(, A_ScriptDir, "Load Profile", "INI Files (*.ini)")
    if (path = "")
        return

    ARX.Value          := IniRead(path, "Coords",  "AutoRaidX", ARX.Value)
    ARY.Value          := IniRead(path, "Coords",  "AutoRaidY", ARY.Value)
    LVX.Value          := IniRead(path, "Coords",  "LeverX",    LVX.Value)
    LVY.Value          := IniRead(path, "Coords",  "LeverY",    LVY.Value)
    OKX.Value          := IniRead(path, "Coords",  "OkayX",     OKX.Value)
    OKY.Value          := IniRead(path, "Coords",  "OkayY",     OKY.Value)
    ACX1.Value         := IniRead(path, "Area",    "x1",        ACX1.Value)
    ACY1.Value         := IniRead(path, "Area",    "y1",        ACY1.Value)
    ACX2.Value         := IniRead(path, "Area",    "x2",        ACX2.Value)
    ACY2.Value         := IniRead(path, "Area",    "y2",        ACY2.Value)
    WalkDoorEdit.Value := IniRead(path, "Timing",  "WalkDoor",  WalkDoorEdit.Value)
    WalkBossEdit.Value := IniRead(path, "Timing",  "WalkBoss",  WalkBossEdit.Value)
    BossKillEdit.Value := IniRead(path, "Timing",  "BossKill",  BossKillEdit.Value)
    RaidTimeEdit.Value := IniRead(path, "Timing",  "RaidTime",  RaidTimeEdit.Value)
    LoadEdit.Value     := IniRead(path, "Timing",  "Loading",   LoadEdit.Value)
    LoopEdit.Value     := IniRead(path, "Options", "Loops",     LoopEdit.Value)

    if (IniRead(path, "Options", "Heroic", "0") = "1") {
        HeroicBtn.Value := 1
        NormalBtn.Value := 0
    } else {
        HeroicBtn.Value := 0
        NormalBtn.Value := 1
    }
    OnModeChange()

    WebhookEdit.Value := IniRead(path, "Discord", "Webhook", WebhookEdit.Value)
    ChanEdit.Value    := IniRead(path, "Discord", "Channel", ChanEdit.Value)

    SetStatus("Profile loaded")
}

ResetDefaults(*) {
    global ARX, ARY, LVX, LVY, OKX, OKY
    global ACX1, ACY1, ACX2, ACY2
    global WalkDoorEdit, WalkBossEdit, BossKillEdit, RaidTimeEdit, LoadEdit, LoopEdit
    global HeroicBtn, NormalBtn

    ARX.Value := 296
    ARY.Value := 531
    LVX.Value := 511
    LVY.Value := 496
    OKX.Value := 734
    OKY.Value := 741

    ACX1.Value := 375
    ACY1.Value := 214
    ACX2.Value := 1488
    ACY2.Value := 785

    WalkDoorEdit.Value := 4000
    WalkBossEdit.Value := 6000
    BossKillEdit.Value := 25000
    RaidTimeEdit.Value := 27000
    LoadEdit.Value := 4000
    LoopEdit.Value := 0

    HeroicBtn.Value := 0
    NormalBtn.Value := 1
    OnModeChange()

    SetStatus("Defaults restored")
}

; ============================================================
;  UTILS
; ============================================================

; Smoothly moves mouse to a coordinate and clicks
clickSpot(coords, wait) {
    SmoothMove(coords[1], coords[2])
    Click(coords[1], coords[2])
    Sleep(wait)
}

clickSpotPos(x, y, wait) {
    SmoothMove(x, y)
    Click(x, y)
    Sleep(wait)
}

; Smoothly moves the mouse to a target position at a medium speed
SmoothMove(targetX, targetY) {
    MouseGetPos(&startX, &startY)
    steps := 25
    loop steps {
        t := A_Index / steps
        ease := t < 0.5 ? 2 * t * t : -1 + (4 - 2 * t) * t
        moveX := Round(startX + (targetX - startX) * ease)
        moveY := Round(startY + (targetY - startY) * ease)
        MouseMove(moveX, moveY, 0)
        Sleep(8)
    }
}

; Smoothly sweeps mouse left and right between x1 and x2 at Y=507, clicking every step
SmoothClick(x1, y1, x2, y2) {
    static direction := 1
    static currentX  := -1
    static fixedY    := 507

    if (currentX = -1)
        currentX := x1

    targetX := (direction = 1) ? x2 : x1

    steps := 10
    loop steps {
        t := A_Index / steps
        ease := t < 0.5 ? 2 * t * t : -1 + (4 - 2 * t) * t
        moveX := Round(currentX + (targetX - currentX) * ease)
        MouseMove(moveX, fixedY, 0)
        Click(moveX, fixedY)
        Sleep(1)
    }

    currentX  := targetX
    direction := (direction = 1) ? 2 : 1
}

SafeInt(val, defaultVal := 0) {
    try {
        return Integer(val)
    } catch {
        return defaultVal
    }
}

; ============================================================
;  STATUS / TIMER HELPERS
; ============================================================
SetStatus(msg) {
    global StatusTxt
    StatusTxt.Value := "Status: " msg
}

UpdateLoopTimer(*) {
    global loopStartTime, toggle, paused, TimerTxt, loopTimings, AvgTxt
    if (!toggle || paused || loopStartTime = 0)
        return

    elapsed := Round((A_TickCount - loopStartTime) / 1000, 1)
    TimerTxt.Value := "Loop time: " elapsed "s"

    if (loopTimings.Length > 0) {
        total := 0
        for t in loopTimings
            total += t
        avg := Round((total / loopTimings.Length) / 1000, 1)
        AvgTxt.Value := "Avg loop: " avg "s"
    }
}

UpdateSessionTime(*) {
    global sessionStart, toggle, SessionTxt
    if (!toggle)
        return

    elapsed := (A_TickCount - sessionStart) // 1000
    SessionTxt.Value := "Session: " Format("{:02d}:{:02d}:{:02d}", elapsed // 3600, Mod(elapsed // 60, 60), Mod(elapsed, 60))
}

OnModeChange(*) {
    global isHeroic, HeroicBtn, LeverRowNote, LVX, LVY
    isHeroic := (HeroicBtn.Value = 1)
    LeverRowNote.Visible := !isHeroic
    LVX.Enabled := isHeroic
    LVY.Enabled := isHeroic
}

SnapTo10(ctrl) {
    try {
        val := Integer(ctrl.Value)
        snapped := Round(val / 10) * 10
        if (val != snapped)
            ctrl.Value := snapped
    } catch {
    }
}
