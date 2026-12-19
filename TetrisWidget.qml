import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.Commons
import qs.Commons as Commons
import "TetrisEngine.js" as Engine

PanelWindow {
  id: win

  // Persisted settings & state owned by Service.qml
  property bool widgetVisible: true
  property string paletteId: "aurora"
  property string glassMode: "frosted" // clear | frosted | deep
  property string sizeMode: "mini"     // mini | large
  property bool soundEnabled: false    // muted by default
  property bool alwaysOnTop: false
  property int savedX: -1
  property int savedY: -1
  property int highScore: 0            // Endless best score
  property string gameMode: "endless"  // endless | marathon | sprint
  property int marathonBest: 0
  property int sprintBestMs: 0         // 0 = no completed sprint yet
  property string effectsMode: "full"  // full | lite
  property var leaderboard: ({})       // { endless: [...], marathon: [...], sprint: [...] }

  signal settingsModified(var patch)

  // Internal UI state
  property bool startupSettled: false
  property bool releasingFocus: false
  property bool dragging: false
  property bool styleDrawerOpen: false
  property bool pendingUnmuteChime: false
  property var game: Engine.createGame(0, "endless")
  property int renderTick: 0
  property string observedPhase: "ready"
  property int lockMoves: 0
  property real clearFlashProgress: 0
  property string bannerText: ""
  property real bannerOpacity: 0

  // Run clock (drives Sprint timer, also recorded for Marathon)
  property real elapsedMs: 0
  property real clockStamp: 0
  property bool clockFrozen: false
  property int runStartBest: 0
  property bool resultIsBest: false
  property int resultRank: 0           // leaderboard placing of the run just finished (0 = unranked)
  property real lastEntryDate: 0       // highlights the newest leaderboard row
  property bool leaderboardOpen: false
  property string leaderboardMode: "endless"
  property real lastEndAt: 0

  // Line-clear effects
  readonly property bool effectsFull: effectsMode !== "lite"
  // Style.duration() returns 0 when `omarchy toggle animations` turned motion off;
  // shard particles and the board shake run on timers, so gate them explicitly.
  function motionEnabled() { return Style.duration(100) > 0 }
  readonly property int clearAnimMs: effectsFull ? 240 : 145
  property var particles: []
  property bool fxActive: false
  property real fxStamp: 0
  property real shakeX: 0
  property real tetrisGlow: 0

  readonly property var modeInfo: Engine.getMode(gameMode)
  readonly property bool isSprint: gameMode === "sprint"
  readonly property int lineGoal: modeInfo.lineGoal

  // Proportional sizing for Mini vs Large (1 size bigger)
  readonly property bool isLarge: sizeMode === "large"
  readonly property int cellSize: isLarge ? 24 : 18
  readonly property int boardW: Engine.COLS * cellSize
  readonly property int boardH: Engine.ROWS * cellSize
  readonly property int sideW: isLarge ? 108 : 82
  readonly property int sideGap: isLarge ? 9 : 7
  readonly property int cardPad: isLarge ? 15 : 12
  readonly property int colGap: isLarge ? 12 : 10
  readonly property int headerH: isLarge ? 30 : 26
  readonly property int controlsH: isLarge ? 34 : 28
  readonly property int headerBtnW: isLarge ? 25 : 20
  readonly property int headerBtnH: isLarge ? 24 : 20
  readonly property int cardW: boardW + sideW + cardPad * 2 + colGap
  readonly property int cardH: boardH + headerH + controlsH + cardPad * 2 + 44
  readonly property int innerW: cardW - cardPad * 2

  // Active color palette (supports both curated glass palettes and live Omarchy sync)
  readonly property var activePalette: Engine.getPalette(paletteId)
  readonly property bool useSystemTheme: !!activePalette.useSystemTheme
  readonly property color surfaceBase: useSystemTheme ? Commons.Color.background : activePalette.surface
  readonly property color wellBase: useSystemTheme ? Qt.darker(Commons.Color.background, 1.35) : activePalette.well
  readonly property color accentColor: useSystemTheme ? Commons.Color.accent : activePalette.accent
  readonly property color accentAltColor: useSystemTheme ? Commons.Color.warning : activePalette.accentAlt
  readonly property color textColor: useSystemTheme ? Commons.Color.foreground : activePalette.text
  readonly property color mutedColor: useSystemTheme ? Commons.Color.muted : activePalette.muted
  readonly property var pieceColors: {
    if (!useSystemTheme) return activePalette.pieces
    return {
      I: Commons.Color.accent.toString(),
      O: Commons.Color.warning.toString(),
      T: Qt.lighter(Commons.Color.accent, 1.25).toString(),
      S: "#4ade80",
      Z: Commons.Color.urgent.toString(),
      J: "#60a5fa",
      L: "#fb923c"
    }
  }
  readonly property real cardAlpha: glassMode === "clear" ? 0.36 : (glassMode === "deep" ? 0.72 : 0.52)
  readonly property real wellAlpha: glassMode === "clear" ? 0.28 : (glassMode === "deep" ? 0.56 : 0.40)

  readonly property string gamePhase: (renderTick >= 0 && game) ? game.phase : "ready"
  readonly property int currentScore: (renderTick >= 0 && game) ? game.score : 0
  readonly property int currentBest: {
    var live = (renderTick >= 0 && game && game.mode === gameMode) ? game.highScore : 0
    if (gameMode === "marathon") return Math.max(marathonBest, live)
    if (gameMode === "sprint") return 0
    return Math.max(highScore, live)
  }
  readonly property int currentLevel: (renderTick >= 0 && game) ? game.level : 1
  readonly property int currentLines: (renderTick >= 0 && game) ? game.lines : 0
  readonly property string currentHold: (renderTick >= 0 && game) ? game.holdType : ""
  readonly property bool currentHoldUsed: (renderTick >= 0 && game) ? game.holdUsed : false
  readonly property var currentNext: (renderTick >= 0 && game && game.queue) ? game.queue.slice(0, 3) : []
  readonly property bool isFocused: keyCatcher.activeFocus

  visible: widgetVisible
  color: "transparent"
  surfaceFormat.opaque: false
  exclusionMode: ExclusionMode.Normal
  exclusiveZone: 0

  WlrLayershell.namespace: "omarchy-tetris"
  WlrLayershell.layer: alwaysOnTop ? WlrLayer.Top : WlrLayer.Bottom
  WlrLayershell.keyboardFocus: (!widgetVisible || !startupSettled || releasingFocus)
    ? WlrKeyboardFocus.None
    : WlrKeyboardFocus.OnDemand

  anchors {
    top: true
    bottom: true
    left: true
    right: true
  }

  mask: Region {
    item: win.dragging ? dragPlane : card
  }

  // Lazy-loaded sound engine — stays unloaded (zero streams) while muted
  Loader {
    id: audioLoader
    active: win.soundEnabled
    source: Qt.resolvedUrl("TetrisAudio.qml")
    onLoaded: {
      if (win.pendingUnmuteChime) {
        win.pendingUnmuteChime = false
        unmuteChimeTimer.restart()
      }
    }
  }

  Timer {
    id: unmuteChimeTimer
    interval: 60
    repeat: false
    onTriggered: win.playSfx("rotate")
  }

  Timer {
    id: levelUpSfxTimer
    interval: 210
    repeat: false
    onTriggered: win.playSfx("levelup")
  }

  function playSfx(kind) {
    if (!soundEnabled || !audioLoader.item) return
    audioLoader.item.play(kind)
  }

  function toggleSound() {
    var next = !soundEnabled
    settingsModified({ soundEnabled: next })
    if (next) {
      if (audioLoader.item) playSfx("rotate")
      else pendingUnmuteChime = true
    }
  }

  // Avoid stealing focus during shell boot
  Timer {
    id: startupSettleTimer
    interval: 260
    running: true
    repeat: false
    onTriggered: win.startupSettled = true
  }

  // Briefly drops keyboardFocus to None when user presses Esc so Hyprland
  // returns focus cleanly to the desktop/apps, then restores OnDemand.
  Timer {
    id: focusReleaseTimer
    interval: 140
    repeat: false
    onTriggered: win.releasingFocus = false
  }

  // Gravity tick — runs ONLY while actively playing
  Timer {
    id: gravityTimer
    interval: Engine.dropIntervalMs(win.currentLevel)
    running: win.visible && win.gamePhase === "playing" && win.game.clearingRows.length === 0
    repeat: true
    onTriggered: win.stepGravity()
  }

  // Modern lock delay (grace period when touching the floor)
  Timer {
    id: lockTimer
    interval: 420
    repeat: false
    onTriggered: win.commitLock()
  }

  // Brief luminous sweep before cleared rows collapse
  // Sprint / run clock — accumulates real time only while actively playing
  Timer {
    id: clockTimer
    interval: 50
    repeat: true
    running: win.visible && win.gamePhase === "playing" && !win.clockFrozen
    onRunningChanged: {
      if (running) win.clockStamp = Date.now()
      else win.tickClock()
    }
    onTriggered: win.tickClock()
  }

  // Glass shard particle simulation (only runs while shards are alive)
  Timer {
    id: fxTimer
    interval: 16
    repeat: true
    running: win.fxActive && win.visible
    onTriggered: win.stepParticles()
  }

  Timer {
    id: clearFinishTimer
    interval: win.clearAnimMs + 10
    repeat: false
    onTriggered: {
      var prevPhase = win.game.phase
      Engine.finishLineClear(win.game)
      win.clearFlashProgress = 0
      win.lockMoves = 0
      if (prevPhase !== "gameover" && win.game.phase === "gameover") {
        win.playSfx("gameover")
      }
      win.syncAndPaint()
    }
  }

  NumberAnimation {
    id: clearFlashAnim
    target: win
    property: "clearFlashProgress"
    from: 0.0
    to: 1.0
    duration: Style.duration(win.clearAnimMs)
    easing.type: win.effectsFull ? Easing.InOutQuad : Easing.OutCubic
    onRunningChanged: if (running) boardCanvas.requestPaint()
  }

  // Tetris impact: quick horizontal board shake + accent rim glow
  SequentialAnimation {
    id: shakeAnim
    NumberAnimation { target: win; property: "shakeX"; to: -5; duration: Style.duration(35); easing.type: Easing.OutQuad }
    NumberAnimation { target: win; property: "shakeX"; to: 4; duration: Style.duration(55); easing.type: Easing.InOutQuad }
    NumberAnimation { target: win; property: "shakeX"; to: -3; duration: Style.duration(50); easing.type: Easing.InOutQuad }
    NumberAnimation { target: win; property: "shakeX"; to: 1.5; duration: Style.duration(45); easing.type: Easing.InOutQuad }
    NumberAnimation { target: win; property: "shakeX"; to: 0; duration: Style.duration(45); easing.type: Easing.OutQuad }
  }

  NumberAnimation {
    id: glowAnim
    target: win
    property: "tetrisGlow"
    from: 1.0
    to: 0.0
    duration: Style.duration(560)
    easing.type: Easing.OutCubic
  }

  onClearFlashProgressChanged: if (game && game.clearingRows.length > 0) boardCanvas.requestPaint()

  SequentialAnimation {
    id: bannerAnim
    NumberAnimation {
      target: win
      property: "bannerOpacity"
      to: 1.0
      duration: Style.duration(130)
      easing.type: Easing.OutCubic
    }
    PauseAnimation { duration: 750 }
    NumberAnimation {
      target: win
      property: "bannerOpacity"
      to: 0.0
      duration: Style.duration(220)
      easing.type: Easing.OutCubic
    }
  }

  onHighScoreChanged: {
    if (game && game.mode === "endless" && highScore > game.highScore) {
      game.highScore = highScore
      renderTick++
    }
  }

  onMarathonBestChanged: {
    if (game && game.mode === "marathon" && marathonBest > game.highScore) {
      game.highScore = marathonBest
      renderTick++
    }
  }

  // Switching mode (style drawer, overlay pills or IPC) starts a fresh run in that mode
  onGameModeChanged: {
    if (game && game.mode === gameMode) return
    newGame(false)
  }

  onPaletteIdChanged: boardCanvas.requestPaint()
  onGlassModeChanged: boardCanvas.requestPaint()
  onPieceColorsChanged: boardCanvas.requestPaint()
  onSizeModeChanged: {
    reclampCard()
    boardCanvas.requestPaint()
  }
  onSavedXChanged: if (!dragging && width > 0) card.x = savedX >= 0 ? clampX(savedX) : defaultX()
  onSavedYChanged: if (!dragging && height > 0) card.y = savedY >= 0 ? clampY(savedY) : defaultY()
  onWidthChanged: reclampCard()
  onHeightChanged: reclampCard()

  function reclampCard() {
    if (dragging || width <= 0 || height <= 0) return
    card.x = savedX >= 0 ? clampX(savedX) : defaultX()
    card.y = savedY >= 0 ? clampY(savedY) : defaultY()
  }

  function clampX(val) {
    var margin = 16
    var maxX = Math.max(margin, win.width - cardW - margin)
    return Math.round(Math.max(margin, Math.min(maxX, val)))
  }

  function clampY(val) {
    var topMargin = 20
    var bottomMargin = 20
    var maxY = Math.max(topMargin, win.height - cardH - bottomMargin)
    return Math.round(Math.max(topMargin, Math.min(maxY, val)))
  }

  function defaultX() {
    return clampX(win.width - cardW - 44)
  }

  function defaultY() {
    return clampY(Math.round((win.height - cardH) * 0.22))
  }

  function focusWidget() {
    releasingFocus = false
    startupSettled = true
    keyCatcher.forceActiveFocus()
  }

  function releaseFocus() {
    if (game && game.phase === "playing") {
      game.phase = "paused"
      lockTimer.stop()
      syncAndPaint()
    }
    keyCatcher.focus = false
    releasingFocus = true
    focusReleaseTimer.restart()
  }

  function persistHighScoreIfNeeded() {
    if (!game) return
    if (game.mode === "endless" && game.highScore > win.highScore) {
      win.settingsModified({ highScore: game.highScore })
    } else if (game.mode === "marathon" && game.highScore > win.marathonBest) {
      win.settingsModified({ marathonBest: game.highScore })
    }
  }

  function modeBestScore() {
    var stored = gameMode === "marathon" ? marathonBest : (gameMode === "sprint" ? 0 : highScore)
    var live = (game && game.mode === gameMode && gameMode !== "sprint") ? game.highScore : 0
    return Math.max(stored, live)
  }

  // Fresh run in the current mode; startPlaying=false leaves it on the ready screen
  function newGame(startPlaying) {
    if (startPlaying) leaderboardOpen = false
    lockTimer.stop()
    clearFinishTimer.stop()
    clearFlashAnim.stop()
    clearFlashProgress = 0
    var best = modeBestScore()
    game = startPlaying ? Engine.restartGame(best, gameMode) : Engine.createGame(best, gameMode)
    lockMoves = 0
    elapsedMs = 0
    clockStamp = Date.now()
    clockFrozen = false
    runStartBest = best
    resultIsBest = false
    resultRank = 0
    if (startPlaying) gravityTimer.restart()
    syncAndPaint()
  }

  // Abandon the current run and go back to the start screen (mode picker)
  function actionMenu() {
    focusWidget()
    styleDrawerOpen = false
    leaderboardOpen = false
    clearEffects()
    newGame(false)
  }

  function openLeaderboard(mode) {
    focusWidget()
    if (game && game.phase === "playing") {
      game.phase = "paused"
      lockTimer.stop()
      syncAndPaint()
    }
    styleDrawerOpen = false
    leaderboardMode = Engine.normalizeMode(mode || gameMode)
    leaderboardOpen = true
  }

  function cycleLeaderboardMode(dir) {
    var order = Engine.MODE_ORDER
    var i = order.indexOf(leaderboardMode)
    leaderboardMode = order[(i + dir + order.length) % order.length]
  }

  // On the start / results screens: pick a mode by index or cycle through them
  function cycleMode(dir) {
    var order = Engine.MODE_ORDER
    var i = order.indexOf(gameMode)
    selectMode(order[(i + dir + order.length) % order.length])
  }

  function selectMode(mode) {
    var clean = Engine.normalizeMode(mode)
    if (clean === gameMode) return
    settingsModified({ gameMode: clean })
  }

  function tickClock() {
    var now = Date.now()
    if (!clockFrozen && clockStamp > 0) elapsedMs += Math.max(0, now - clockStamp)
    clockStamp = now
  }

  function onPhaseTransition(from, to) {
    if (to !== "gameover" && to !== "complete") return
    lastEndAt = Date.now()
    if (!clockFrozen) {
      tickClock()
      clockFrozen = true
    }
    var now = Date.now()
    var patch = {}
    var entry = null
    if (game.mode === "sprint") {
      resultIsBest = to === "complete" && (sprintBestMs <= 0 || elapsedMs < sprintBestMs)
      if (resultIsBest) patch.sprintBestMs = Math.max(1, Math.round(elapsedMs))
      // Only finished sprints count for the leaderboard
      if (to === "complete") {
        entry = { timeMs: Math.max(1, Math.round(elapsedMs)), lines: game.lines, level: game.level, date: now }
      }
    } else {
      resultIsBest = game.score > 0 && game.score > runStartBest
      if (game.score > 0) {
        entry = {
          score: game.score, lines: game.lines, level: game.level,
          timeMs: Math.round(elapsedMs), date: now, done: to === "complete"
        }
      }
    }
    resultRank = 0
    if (entry) {
      resultRank = Engine.leaderboardInsert(leaderboard, game.mode, entry).rank
      if (resultRank > 0) {
        lastEntryDate = now
        patch.leaderboardEntry = { mode: game.mode, entry: entry }
      }
    }
    if (patch.sprintBestMs || patch.leaderboardEntry) settingsModified(patch)
    if (to === "complete") {
      playSfx("tetris")
      triggerBanner(isSprint ? Engine.formatTime(elapsedMs) : strings.t("complete"))
    }
  }

  // ---- Line-clear glass shard particles ----
  function spawnClearParticles(rows, cleared) {
    if (!effectsFull || !motionEnabled() || !game || !rows || rows.length === 0) return
    var cs = cellSize
    var colors = pieceColors
    var big = cleared >= 4
    var perCell = big ? 3 : 2
    var list = particles.slice()
    var centerX = Engine.COLS * cs / 2
    for (var i = 0; i < rows.length; i++) {
      var r = rows[i]
      for (var c = 0; c < Engine.COLS; c++) {
        var type = game.board[r] ? game.board[r][c] : ""
        var hex = String(colors[type] || accentColor)
        var px = (c + 0.5) * cs
        var py = (r + 0.5) * cs
        var outward = (px - centerX) / centerX
        for (var k = 0; k < perCell; k++) {
          list.push({
            x: px + (Math.random() - 0.5) * cs * 0.6,
            y: py + (Math.random() - 0.5) * cs * 0.6,
            vx: outward * (60 + Math.random() * 120) + (Math.random() - 0.5) * 140,
            vy: -(70 + Math.random() * (big ? 260 : 170)),
            g: 620,
            size: cs * (0.16 + Math.random() * 0.22),
            rot: Math.random() * Math.PI,
            vr: (Math.random() - 0.5) * 14,
            age: 0,
            life: 520 + Math.random() * (big ? 520 : 340),
            color: hex,
            spark: false
          })
        }
        // Occasional bright white sparkle
        if (Math.random() < (big ? 0.6 : 0.3)) {
          list.push({
            x: px, y: py,
            vx: (Math.random() - 0.5) * 220,
            vy: -(40 + Math.random() * 160),
            g: 260,
            size: cs * (0.08 + Math.random() * 0.08),
            rot: 0, vr: 0, age: 0,
            life: 320 + Math.random() * 280,
            color: "#ffffff",
            spark: true
          })
        }
      }
    }
    // Keep the simulation light even on rapid combos
    if (list.length > 360) list = list.slice(list.length - 360)
    particles = list
    fxStamp = Date.now()
    fxActive = true
  }

  function stepParticles() {
    var now = Date.now()
    var dt = Math.min(0.05, Math.max(0, (now - fxStamp) / 1000))
    fxStamp = now
    var alive = []
    var limitY = Engine.ROWS * cellSize + cellSize
    for (var i = 0; i < particles.length; i++) {
      var p = particles[i]
      p.age += dt * 1000
      if (p.age >= p.life || p.y > limitY) continue
      p.vy += p.g * dt
      p.vx *= (1 - 1.2 * dt)
      p.x += p.vx * dt
      p.y += p.vy * dt
      p.rot += p.vr * dt
      alive.push(p)
    }
    particles = alive
    if (alive.length === 0) fxActive = false
    fxCanvas.requestPaint()
  }

  function clearEffects() {
    particles = []
    fxActive = false
    shakeAnim.stop()
    glowAnim.stop()
    shakeX = 0
    tetrisGlow = 0
    fxCanvas.requestPaint()
  }

  function triggerBanner(text) {
    if (!text) return
    bannerText = text
    bannerAnim.restart()
  }

  function syncAndPaint() {
    var ph = game ? game.phase : "ready"
    if (ph !== observedPhase) {
      var from = observedPhase
      observedPhase = ph
      onPhaseTransition(from, ph)
    }
    persistHighScoreIfNeeded()
    renderTick++
    boardCanvas.requestPaint()
  }

  function handleLockResult(res, prevLevel, prevPhase, wasHardDrop) {
    lockTimer.stop()
    lockMoves = 0
    if (res && res.cleared > 0) {
      // Stop the run clock the instant the goal line locks
      if (game.goalReached && !clockFrozen) {
        tickClock()
        clockFrozen = true
      }
      playSfx(res.cleared >= 4 ? "tetris" : "clear")
      if (game.level > prevLevel) levelUpSfxTimer.restart()
      spawnClearParticles(game.clearingRows, res.cleared)
      if (effectsFull && motionEnabled() && res.cleared >= 4) {
        shakeAnim.restart()
        glowAnim.restart()
      }
      triggerBanner(game.lastBanner)
      clearFlashProgress = 0
      clearFlashAnim.restart()
      clearFinishTimer.restart()
    } else if (prevPhase !== "gameover" && game.phase === "gameover") {
      playSfx("gameover")
    } else if (wasHardDrop) {
      playSfx("drop")
    } else if (res && res.locked) {
      playSfx("lock")
    }
    syncAndPaint()
  }

  function checkGroundLock(resetLock) {
    if (!game || game.phase !== "playing" || game.clearingRows.length > 0) {
      lockTimer.stop()
      return
    }
    if (Engine.isOnGround(game)) {
      if (resetLock && lockMoves < 8) {
        lockMoves++
        lockTimer.restart()
      } else if (!lockTimer.running) {
        lockTimer.restart()
      }
    } else {
      lockTimer.stop()
    }
  }

  function stepGravity() {
    if (!game || game.phase !== "playing" || game.clearingRows.length > 0) return
    var moved = Engine.move(game, 0, 1)
    if (moved) {
      checkGroundLock(false)
      syncAndPaint()
    } else {
      if (!lockTimer.running) lockTimer.restart()
    }
  }

  function commitLock() {
    if (!game || game.phase !== "playing" || game.clearingRows.length > 0) return
    if (!Engine.isOnGround(game)) return
    var prevLevel = game.level
    var prevPhase = game.phase
    var res = Engine.lockCurrent(game)
    handleLockResult(res, prevLevel, prevPhase, false)
  }

  function actionPlayOrResume() {
    focusWidget()
    styleDrawerOpen = false
    leaderboardOpen = false
    if (!game || game.phase === "gameover" || game.phase === "complete") {
      newGame(true)
      return
    }
    game = Engine.startGame(game)
    gravityTimer.restart()
    syncAndPaint()
  }

  function actionTogglePause() {
    focusWidget()
    if (!game) return
    if (game.phase === "playing") {
      game.phase = "paused"
      lockTimer.stop()
    } else if (game.phase === "paused" || game.phase === "ready") {
      styleDrawerOpen = false
      leaderboardOpen = false
      game = Engine.startGame(game)
      gravityTimer.restart()
    } else if (game.phase === "gameover" || game.phase === "complete") {
      styleDrawerOpen = false
      newGame(true)
      return
    }
    syncAndPaint()
  }

  function actionRestart() {
    focusWidget()
    styleDrawerOpen = false
    clearEffects()
    newGame(true)
  }

  function actionMove(dx, dy) {
    focusWidget()
    if (game.phase === "ready") actionPlayOrResume()
    if (game.phase !== "playing") return
    if (Engine.move(game, dx, dy)) {
      if (dx !== 0) playSfx("move")
      checkGroundLock(dy === 0)
      syncAndPaint()
    }
  }

  function actionRotate(dir) {
    focusWidget()
    if (game.phase === "ready") actionPlayOrResume()
    if (game.phase !== "playing") return
    if (Engine.rotate(game, dir)) {
      playSfx("rotate")
      checkGroundLock(true)
      syncAndPaint()
    }
  }

  function actionHardDrop() {
    focusWidget()
    if (game.phase === "ready" || game.phase === "paused") {
      actionPlayOrResume()
      return
    }
    if (game.phase === "gameover" || game.phase === "complete") {
      // Ignore the tail of a hard-drop burst so the result screen is not skipped
      if (Date.now() - lastEndAt < 700) return
      actionRestart()
      return
    }
    if (game.phase !== "playing") return
    var prevLevel = game.level
    var prevPhase = game.phase
    var res = Engine.hardDrop(game)
    handleLockResult(res, prevLevel, prevPhase, true)
  }

  function actionHold() {
    focusWidget()
    if (game.phase !== "playing") return
    var prevPhase = game.phase
    if (Engine.hold(game)) {
      playSfx(prevPhase !== "gameover" && game.phase === "gameover" ? "gameover" : "hold")
      lockTimer.stop()
      lockMoves = 0
      syncAndPaint()
    }
  }

  function resetPosition() {
    card.x = defaultX()
    card.y = defaultY()
    settingsModified({ x: -1, y: -1 })
  }

  function actionClose() {
    styleDrawerOpen = false
    if (game && game.phase === "playing") {
      game.phase = "paused"
      lockTimer.stop()
      syncAndPaint()
    }
    keyCatcher.focus = false
    settingsModified({ visible: false })
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  // Fullscreen plane used ONLY while actively dragging the card so fast pointer
  // sweeps never outrun the layer-shell input mask.
  Item {
    id: dragPlane
    anchors.fill: parent
  }

  // Main Frosted Glass Widget Card
  Item {
    id: card
    width: win.cardW
    height: win.cardH
    x: 40
    y: 80
    Component.onCompleted: win.reclampCard()

    opacity: win.visible ? 1.0 : 0.0
    scale: win.visible ? 1.0 : 0.96
    Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
    Behavior on scale { NumberAnimation { duration: Style.duration(180); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

    // Click anywhere on card to grab keyboard control
    MouseArea {
      anchors.fill: parent
      acceptedButtons: Qt.LeftButton
      propagateComposedEvents: true
      onPressed: function(mouse) {
        win.focusWidget()
        mouse.accepted = false
      }
    }

    // Subtle outer accent glow ring when actively focused
    Rectangle {
      anchors.fill: parent
      anchors.margins: -2
      radius: win.isLarge ? 22 : 20
      color: "transparent"
      border.width: win.isFocused ? 2 : 0
      border.color: Util.alpha(win.accentColor, win.isFocused ? 0.34 : 0.0)
      Behavior on border.color { ColorAnimation { duration: Style.duration(160) } }
    }

    // Frosted Glass Shell Body
    Rectangle {
      id: glassBody
      anchors.fill: parent
      radius: win.isLarge ? 20 : 18
      color: Util.alpha(win.surfaceBase, win.cardAlpha)
      border.width: 1
      border.color: win.isFocused
        ? Util.alpha(win.accentColor, 0.72)
        : Qt.rgba(1, 1, 1, 0.22)
      clip: true

      Behavior on border.color { ColorAnimation { duration: Style.duration(160) } }

      // Atmospheric diagonal glass sheen overlay
      Rectangle {
        anchors.fill: parent
        radius: parent.radius
        gradient: Gradient {
          orientation: Gradient.Vertical
          GradientStop { position: 0.0; color: Qt.rgba(1, 1, 1, 0.14) }
          GradientStop { position: 0.28; color: Qt.rgba(1, 1, 1, 0.03) }
          GradientStop { position: 0.72; color: Qt.rgba(0, 0, 0, 0.04) }
          GradientStop { position: 1.0; color: Util.alpha(win.accentColor, 0.09) }
        }
      }

      // Top glass specular rim highlight
      Rectangle {
        anchors.top: parent.top
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.topMargin: 1
        anchors.leftMargin: 18
        anchors.rightMargin: 18
        height: 1
        color: Qt.rgba(1, 1, 1, 0.34)
      }

      // Keyboard Focus Scope
      FocusScope {
        id: keyCatcher
        anchors.fill: parent
        focus: true

        onActiveFocusChanged: {
          if (!activeFocus && win.game && win.game.phase === "playing") {
            win.game.phase = "paused"
            lockTimer.stop()
            win.syncAndPaint()
          }
        }

        Keys.onPressed: function(event) {
          // Leaderboard panel has its own small key map
          if (win.leaderboardOpen) {
            if (event.key === Qt.Key_Escape || event.key === Qt.Key_L || event.key === Qt.Key_Backspace) {
              win.leaderboardOpen = false
            } else if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
              win.cycleLeaderboardMode(-1)
            } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D || event.key === Qt.Key_Tab) {
              win.cycleLeaderboardMode(1)
            } else if (event.key === Qt.Key_Space || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
              if (!event.isAutoRepeat) win.actionPlayOrResume()
            }
            event.accepted = true
            return
          }

          var onMenu = win.gamePhase === "ready" || win.gamePhase === "gameover" || win.gamePhase === "complete"
          if (event.key === Qt.Key_L) {
            if (!event.isAutoRepeat && win.gamePhase !== "playing") win.openLeaderboard(win.gameMode)
            event.accepted = true
            return
          }
          if (onMenu && (event.key === Qt.Key_1 || event.key === Qt.Key_2 || event.key === Qt.Key_3)) {
            win.selectMode(Engine.MODE_ORDER[event.key - Qt.Key_1])
            event.accepted = true
            return
          }
          if (onMenu && (event.key === Qt.Key_Tab || event.key === Qt.Key_Backtab)) {
            win.cycleMode(event.key === Qt.Key_Backtab ? -1 : 1)
            event.accepted = true
            return
          }
          if ((event.key === Qt.Key_Q || event.key === Qt.Key_Backspace) && win.gamePhase === "paused") {
            if (!event.isAutoRepeat) win.actionMenu()
            event.accepted = true
            return
          }

          if (event.key === Qt.Key_Escape) {
            if (win.styleDrawerOpen) {
              win.styleDrawerOpen = false
            } else {
              win.releaseFocus()
            }
            event.accepted = true
            return
          }

          if (event.key === Qt.Key_Left || event.key === Qt.Key_A) {
            win.actionMove(-1, 0)
            event.accepted = true
          } else if (event.key === Qt.Key_Right || event.key === Qt.Key_D) {
            win.actionMove(1, 0)
            event.accepted = true
          } else if (event.key === Qt.Key_Down || event.key === Qt.Key_S) {
            win.actionMove(0, 1)
            event.accepted = true
          } else if (event.key === Qt.Key_Up || event.key === Qt.Key_W || event.key === Qt.Key_X) {
            if (!event.isAutoRepeat) win.actionRotate(1)
            event.accepted = true
          } else if (event.key === Qt.Key_Z) {
            if (!event.isAutoRepeat) win.actionRotate(-1)
            event.accepted = true
          } else if (event.key === Qt.Key_Space) {
            if (!event.isAutoRepeat) win.actionHardDrop()
            event.accepted = true
          } else if (event.key === Qt.Key_C || event.key === Qt.Key_Shift) {
            if (!event.isAutoRepeat) win.actionHold()
            event.accepted = true
          } else if (event.key === Qt.Key_P || event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (!event.isAutoRepeat) win.actionTogglePause()
            event.accepted = true
          } else if (event.key === Qt.Key_R) {
            if (!event.isAutoRepeat) win.actionRestart()
            event.accepted = true
          } else if (event.key === Qt.Key_M) {
            if (!event.isAutoRepeat) win.toggleSound()
            event.accepted = true
          }
        }

        Column {
          anchors.fill: parent
          anchors.margins: win.cardPad
          spacing: win.isLarge ? 10 : 8

          // ---------------- HEADER BAR (DRAG HANDLE) ----------------
          Item {
            id: headerBar
            width: parent.width
            height: win.headerH

            // Smooth drag-to-reposition anywhere on desktop
            MouseArea {
              id: dragHandle
              anchors.fill: parent
              cursorShape: win.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
              property real grabOffsetX: 0
              property real grabOffsetY: 0

              onPressed: function(mouse) {
                win.focusWidget()
                var pt = mapToItem(win.contentItem, mouse.x, mouse.y)
                grabOffsetX = pt.x - card.x
                grabOffsetY = pt.y - card.y
                win.dragging = true
              }
              onPositionChanged: function(mouse) {
                if (!win.dragging) return
                var pt = mapToItem(win.contentItem, mouse.x, mouse.y)
                card.x = win.clampX(pt.x - grabOffsetX)
                card.y = win.clampY(pt.y - grabOffsetY)
              }
              onReleased: {
                if (!win.dragging) return
                win.dragging = false
                win.settingsModified({ x: Math.round(card.x), y: Math.round(card.y) })
              }
              onCanceled: win.dragging = false
            }

            Row {
              anchors.left: parent.left
              anchors.verticalCenter: parent.verticalCenter
              spacing: win.isLarge ? 8 : 6

              // Mini 4-tile tetromino logo badge
              Item {
                width: win.isLarge ? 18 : 15
                height: win.isLarge ? 18 : 15
                anchors.verticalCenter: parent.verticalCenter

                readonly property int sq: win.isLarge ? 6 : 5
                Rectangle { x: parent.sq; y: 1; width: parent.sq; height: parent.sq; radius: 1.5; color: win.accentColor }
                Rectangle { x: 0; y: parent.sq + 2; width: parent.sq; height: parent.sq; radius: 1.5; color: win.accentColor; opacity: 0.75 }
                Rectangle { x: parent.sq; y: parent.sq + 2; width: parent.sq; height: parent.sq; radius: 1.5; color: win.accentColor }
                Rectangle { x: parent.sq * 2; y: parent.sq + 2; width: parent.sq; height: parent.sq; radius: 1.5; color: win.accentAltColor }
              }

              PlainText {
                text: strings.t("title")
                color: win.textColor
                font.pixelSize: win.isLarge ? 14 : 12
                font.bold: true
                font.letterSpacing: win.isLarge ? 2.4 : 1.8
                anchors.verticalCenter: parent.verticalCenter
              }

              // Live Focus Pill
              Rectangle {
                height: win.isLarge ? 18 : 16
                width: focusRow.implicitWidth + 10
                radius: 9
                anchors.verticalCenter: parent.verticalCenter
                color: win.isFocused
                  ? Util.alpha(win.accentColor, 0.22)
                  : Qt.rgba(1, 1, 1, 0.08)
                border.width: 1
                border.color: win.isFocused
                  ? Util.alpha(win.accentColor, 0.55)
                  : Qt.rgba(1, 1, 1, 0.12)

                Row {
                  id: focusRow
                  anchors.centerIn: parent
                  spacing: 4

                  Rectangle {
                    width: 5
                    height: 5
                    radius: 2.5
                    anchors.verticalCenter: parent.verticalCenter
                    color: win.isFocused ? win.accentColor : win.mutedColor
                  }

                  PlainText {
                    text: win.isFocused ? strings.t("focusLive") : strings.t("focusIdle")
                    color: win.isFocused ? win.textColor : win.mutedColor
                    font.pixelSize: win.isLarge ? 9 : 8
                    font.bold: true
                    font.letterSpacing: 0.8
                    anchors.verticalCenter: parent.verticalCenter
                  }
                }
              }
            }

            // Header Action Icons
            Row {
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              spacing: win.isLarge ? 4 : 3

              // Sound Mute / Unmute (muted by default)
              Rectangle {
                width: win.headerBtnW; height: win.headerBtnH; radius: 7
                color: soundArea.containsMouse || win.soundEnabled
                  ? Util.alpha(win.accentColor, win.soundEnabled ? 0.26 : 0.16)
                  : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: win.soundEnabled ? Util.alpha(win.accentColor, 0.55) : Qt.rgba(1, 1, 1, 0.12)
                scale: soundArea.pressed ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: Style.duration(90) } }

                PlainText {
                  anchors.centerIn: parent
                  text: "♪"
                  color: win.soundEnabled ? win.accentColor : win.mutedColor
                  font.pixelSize: win.isLarge ? 12 : 11
                  font.bold: true
                }

                // Crisp diagonal mute slash when muted
                Rectangle {
                  visible: !win.soundEnabled
                  anchors.centerIn: parent
                  width: win.isLarge ? 14 : 12
                  height: 1.5
                  radius: 1
                  rotation: -42
                  color: win.mutedColor
                }

                MouseArea {
                  id: soundArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    win.focusWidget()
                    win.toggleSound()
                  }
                }
              }

              // Pin (Desktop vs On Top)
              Rectangle {
                width: win.headerBtnW; height: win.headerBtnH; radius: 7
                color: pinArea.containsMouse || win.alwaysOnTop
                  ? Util.alpha(win.accentColor, win.alwaysOnTop ? 0.28 : 0.16)
                  : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: win.alwaysOnTop ? Util.alpha(win.accentColor, 0.6) : Qt.rgba(1, 1, 1, 0.12)
                scale: pinArea.pressed ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: Style.duration(90) } }

                PlainText {
                  anchors.centerIn: parent
                  text: win.alwaysOnTop ? "▲" : "▽"
                  color: win.alwaysOnTop ? win.accentColor : win.textColor
                  font.pixelSize: win.isLarge ? 11 : 10
                  font.bold: true
                }
                MouseArea {
                  id: pinArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    win.focusWidget()
                    win.settingsModified({ alwaysOnTop: !win.alwaysOnTop })
                  }
                }
              }

              // Style / Palette / Size Drawer Toggle
              Rectangle {
                width: win.headerBtnW; height: win.headerBtnH; radius: 7
                color: styleArea.containsMouse || win.styleDrawerOpen
                  ? Util.alpha(win.accentColor, win.styleDrawerOpen ? 0.28 : 0.16)
                  : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: win.styleDrawerOpen ? Util.alpha(win.accentColor, 0.6) : Qt.rgba(1, 1, 1, 0.12)
                scale: styleArea.pressed ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: Style.duration(90) } }

                Rectangle {
                  width: win.isLarge ? 10 : 9
                  height: win.isLarge ? 10 : 9
                  radius: 5
                  anchors.centerIn: parent
                  color: win.accentColor
                  border.width: 1
                  border.color: Qt.rgba(1, 1, 1, 0.75)
                }
                MouseArea {
                  id: styleArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    win.focusWidget()
                    win.styleDrawerOpen = !win.styleDrawerOpen
                  }
                }
              }

              // Play / Pause
              Rectangle {
                width: win.headerBtnW; height: win.headerBtnH; radius: 7
                color: pauseArea.containsMouse
                  ? Util.alpha(win.accentColor, 0.22)
                  : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.12)
                scale: pauseArea.pressed ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: Style.duration(90) } }

                PlainText {
                  anchors.centerIn: parent
                  text: win.gamePhase === "playing" ? "❚❚" : "▶"
                  color: win.textColor
                  font.pixelSize: win.gamePhase === "playing" ? (win.isLarge ? 9 : 8) : (win.isLarge ? 10 : 9)
                }
                MouseArea {
                  id: pauseArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: win.actionTogglePause()
                }
              }

              // Restart
              Rectangle {
                width: win.headerBtnW; height: win.headerBtnH; radius: 7
                color: restartArea.containsMouse
                  ? Util.alpha(win.accentColor, 0.22)
                  : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.12)
                scale: restartArea.pressed ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: Style.duration(90) } }

                PlainText {
                  anchors.centerIn: parent
                  text: "↻"
                  color: win.textColor
                  font.pixelSize: win.isLarge ? 13 : 11
                  font.bold: true
                }
                MouseArea {
                  id: restartArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: win.actionRestart()
                }
              }

              // Close widget
              Rectangle {
                width: win.headerBtnW; height: win.headerBtnH; radius: 7
                color: closeArea.containsMouse
                  ? Util.alpha("#fb7185", 0.30)
                  : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: closeArea.containsMouse
                  ? Util.alpha("#fb7185", 0.72)
                  : Qt.rgba(1, 1, 1, 0.12)
                scale: closeArea.pressed ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: Style.duration(90) } }

                PlainText {
                  anchors.centerIn: parent
                  text: "✕"
                  color: closeArea.containsMouse ? "#fecdd3" : win.textColor
                  font.pixelSize: win.isLarge ? 11 : 10
                  font.bold: true
                }
                MouseArea {
                  id: closeArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: win.actionClose()
                }
              }
            }
          }

          // ---------------- MAIN GAME ROW (PLAYFIELD + SIDEBAR) ----------------
          Row {
            width: parent.width
            height: win.boardH
            spacing: win.colGap

            // Recessed Glass Playfield Well
            Rectangle {
              id: boardWell
              width: win.boardW
              height: win.boardH
              radius: win.isLarge ? 14 : 12
              color: Util.alpha(win.wellBase, win.wellAlpha)
              border.width: 1
              border.color: Qt.rgba(1, 1, 1, 0.14)
              clip: true
              transform: Translate { x: win.shakeX }

              Canvas {
                id: boardCanvas
                anchors.fill: parent
                renderStrategy: Canvas.Cooperative

                onPaint: {
                  var ctx = getContext("2d")
                  ctx.clearRect(0, 0, width, height)

                  var cs = win.cellSize
                  var g = win.game
                  var colors = win.pieceColors

                  // Subtle modern frosted grid
                  ctx.strokeStyle = "rgba(255, 255, 255, 0.045)"
                  ctx.lineWidth = 1
                  ctx.beginPath()
                  for (var cx = 1; cx < Engine.COLS; cx++) {
                    var lx = cx * cs + 0.5
                    ctx.moveTo(lx, 0)
                    ctx.lineTo(lx, height)
                  }
                  for (var cy = 1; cy < Engine.ROWS; cy++) {
                    var ly = cy * cs + 0.5
                    ctx.moveTo(0, ly)
                    ctx.lineTo(width, ly)
                  }
                  ctx.stroke()

                  if (!g) return

                  function drawGlassCell(col, row, hex, alpha, isGhost, cellScale) {
                    if (row < 0 || row >= Engine.ROWS || col < 0 || col >= Engine.COLS) return
                    var pad = cs >= 22 ? 1.6 : 1.3
                    var bx = col * cs + pad
                    var by = row * cs + pad
                    var bw = cs - pad * 2
                    var bh = cs - pad * 2
                    var rad = cs >= 22 ? 5.2 : 4.2
                    if (cellScale !== undefined && cellScale < 1) {
                      var sc = Math.max(0, cellScale)
                      if (sc <= 0.02) return
                      bx += bw * (1 - sc) / 2
                      by += bh * (1 - sc) / 2
                      bw *= sc
                      bh *= sc
                      rad *= sc
                    }

                    ctx.save()
                    ctx.globalAlpha = alpha

                    if (isGhost) {
                      ctx.beginPath()
                      ctx.roundedRect(bx + 0.6, by + 0.6, bw - 1.2, bh - 1.2, rad, rad)
                      ctx.fillStyle = Util.alpha(hex, 0.13).toString()
                      ctx.fill()
                      ctx.strokeStyle = Util.alpha(hex, 0.62).toString()
                      ctx.lineWidth = 1.2
                      ctx.stroke()
                      ctx.restore()
                      return
                    }

                    // Crystal beveled gradient fill
                    ctx.beginPath()
                    ctx.roundedRect(bx, by, bw, bh, rad, rad)
                    var grad = ctx.createLinearGradient(bx, by, bx + bw, by + bh)
                    grad.addColorStop(0.0, Qt.lighter(hex, 1.26).toString())
                    grad.addColorStop(0.5, hex)
                    grad.addColorStop(1.0, Qt.darker(hex, 1.34).toString())
                    ctx.fillStyle = grad
                    ctx.fill()

                    // Inner specular glass glint along upper facet
                    ctx.beginPath()
                    ctx.roundedRect(bx + 1.5, by + 1.5, bw - 3.0, Math.max(3, bh * 0.34), rad * 0.6, rad * 0.6)
                    var shine = ctx.createLinearGradient(bx, by, bx, by + bh * 0.45)
                    shine.addColorStop(0.0, "rgba(255, 255, 255, 0.48)")
                    shine.addColorStop(1.0, "rgba(255, 255, 255, 0.04)")
                    ctx.fillStyle = shine
                    ctx.fill()

                    // Crisp glass edge outline
                    ctx.beginPath()
                    ctx.roundedRect(bx + 0.5, by + 0.5, bw - 1, bh - 1, rad, rad)
                    ctx.strokeStyle = "rgba(255, 255, 255, 0.40)"
                    ctx.lineWidth = 0.95
                    ctx.stroke()

                    ctx.restore()
                  }

                  var clearingMap = {}
                  if (g.clearingRows && g.clearingRows.length > 0) {
                    for (var k = 0; k < g.clearingRows.length; k++) clearingMap[g.clearingRows[k]] = true
                  }

                  // Locked board tiles
                  var fp = win.clearFlashProgress
                  var fancy = win.effectsFull
                  for (var r = 0; r < Engine.ROWS; r++) {
                    var isClearing = !!clearingMap[r]
                    for (var c = 0; c < Engine.COLS; c++) {
                      var cellType = g.board[r][c]
                      if (!cellType) continue
                      var tileHex = colors[cellType] || "#38e8ff"
                      if (isClearing && fancy) {
                        // Dissolve from the centre outward: inner cells shatter first
                        var dist = Math.abs(c + 0.5 - Engine.COLS / 2) / (Engine.COLS / 2)
                        var local = Math.max(0, Math.min(1, (fp - dist * 0.42) / 0.58))
                        var bright = Qt.lighter(tileHex, 1.0 + 0.55 * Math.sin(Math.min(1, fp * 2.2) * Math.PI * 0.5)).toString()
                        drawGlassCell(c, r, bright, 1.0 - local * 0.85, false, 1.0 - local * local)
                      } else {
                        drawGlassCell(c, r, tileHex, isClearing ? (1.0 - fp * 0.5) : 0.92, false)
                      }
                    }
                    if (isClearing && fancy) {
                      // Horizontal light beam that expands from the centre of the row
                      ctx.save()
                      var beamA = Math.sin(Math.min(1, fp * 1.1) * Math.PI) * 0.9
                      var halfW = (width / 2) * Math.min(1, 0.2 + fp * 1.7)
                      var midX = width / 2
                      var halo = ctx.createLinearGradient(0, r * cs - cs * 0.4, 0, r * cs + cs * 1.4)
                      halo.addColorStop(0.0, Util.alpha(win.accentColor, 0).toString())
                      halo.addColorStop(0.5, Util.alpha(win.accentColor, beamA * 0.32).toString())
                      halo.addColorStop(1.0, Util.alpha(win.accentColor, 0).toString())
                      ctx.fillStyle = halo
                      ctx.fillRect(0, r * cs - cs * 0.4, width, cs * 1.8)
                      var beam = ctx.createLinearGradient(midX - halfW, 0, midX + halfW, 0)
                      beam.addColorStop(0.0, "rgba(255, 255, 255, 0)")
                      beam.addColorStop(0.5, "rgba(255, 255, 255, " + beamA.toFixed(3) + ")")
                      beam.addColorStop(1.0, "rgba(255, 255, 255, 0)")
                      ctx.fillStyle = beam
                      ctx.fillRect(midX - halfW, r * cs + cs * 0.3, halfW * 2, cs * 0.4)
                      ctx.restore()
                    } else if (isClearing) {
                      ctx.save()
                      var flashAlpha = Math.sin(win.clearFlashProgress * Math.PI) * 0.85
                      ctx.fillStyle = "rgba(255, 255, 255, " + flashAlpha.toFixed(3) + ")"
                      ctx.fillRect(0, r * cs, width, cs)
                      ctx.restore()
                    }
                  }

                  // Active piece + ghost piece
                  if (g.current && g.phase !== "gameover") {
                    var cur = g.current
                    var curHex = colors[cur.type] || "#38e8ff"
                    var cells = Engine.getPieceCells(cur.type, cur.rotation)
                    var ghostY = Engine.getGhostY(g)

                    if (ghostY > cur.y) {
                      for (var gi = 0; gi < cells.length; gi++) {
                        drawGlassCell(cur.x + cells[gi][0], ghostY + cells[gi][1], curHex, 0.9, true)
                      }
                    }

                    for (var pi = 0; pi < cells.length; pi++) {
                      drawGlassCell(cur.x + cells[pi][0], cur.y + cells[pi][1], curHex, 0.98, false)
                    }
                  }
                }
              }

              // Glass shard particles from line clears (drawn above the board)
              Canvas {
                id: fxCanvas
                anchors.fill: parent
                renderStrategy: Canvas.Cooperative
                visible: win.effectsFull

                onPaint: {
                  var ctx = getContext("2d")
                  ctx.clearRect(0, 0, width, height)
                  var list = win.particles
                  for (var i = 0; i < list.length; i++) {
                    var p = list[i]
                    var t = p.age / p.life
                    var a = Math.max(0, 1 - t * t)
                    var sz = p.size * (p.spark ? 1 : (1 - t * 0.35))
                    ctx.save()
                    ctx.globalAlpha = a
                    ctx.translate(p.x, p.y)
                    ctx.rotate(p.rot)
                    if (p.spark) {
                      ctx.fillStyle = "rgba(255, 255, 255, 0.95)"
                      ctx.fillRect(-sz / 2, -sz / 2, sz, sz)
                    } else {
                      ctx.fillStyle = p.color
                      ctx.fillRect(-sz / 2, -sz * 0.35, sz, sz * 0.7)
                      ctx.fillStyle = "rgba(255, 255, 255, 0.55)"
                      ctx.fillRect(-sz / 2, -sz * 0.35, sz, sz * 0.2)
                    }
                    ctx.restore()
                  }
                }
              }

              // Tetris rim glow
              Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Util.alpha(win.accentColor, win.tetrisGlow * 0.10)
                border.width: 2
                border.color: Util.alpha(win.accentColor, win.tetrisGlow * 0.9)
                visible: win.tetrisGlow > 0.01
              }

              // Click on playfield focuses (and resumes if paused/ready)
              MouseArea {
                anchors.fill: parent
                onClicked: {
                  win.focusWidget()
                  if (win.gamePhase === "ready" || win.gamePhase === "paused") {
                    win.actionPlayOrResume()
                  }
                }
              }

              // Floating Line-Clear Score Banner
              Rectangle {
                visible: win.bannerOpacity > 0.01
                opacity: win.bannerOpacity
                anchors.horizontalCenter: parent.horizontalCenter
                y: Math.round(parent.height * 0.24 - (1.0 - win.bannerOpacity) * 10)
                width: bannerLbl.implicitWidth + 20
                height: win.isLarge ? 28 : 24
                radius: win.isLarge ? 14 : 12
                color: Util.alpha(win.surfaceBase, 0.84)
                border.width: 1
                border.color: Util.alpha(win.accentColor, 0.75)

                PlainText {
                  id: bannerLbl
                  anchors.centerIn: parent
                  text: win.bannerText
                  color: win.accentColor
                  font.pixelSize: win.isLarge ? 12 : 10
                  font.bold: true
                  font.letterSpacing: 1.0
                }
              }

              // Ready / Paused / Game Over Frosted Overlay
              Rectangle {
                id: stateOverlay
                anchors.fill: parent
                radius: parent.radius
                visible: win.gamePhase !== "playing" && !win.leaderboardOpen
                color: Util.alpha(win.wellBase, 0.62)

                Column {
                  anchors.centerIn: parent
                  spacing: win.isLarge ? 13 : 10
                  width: parent.width - 24

                  PlainText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.gamePhase === "gameover"
                      ? strings.t("gameover")
                      : (win.gamePhase === "complete"
                        ? strings.t("complete")
                        : (win.gamePhase === "paused" ? strings.t("paused") : strings.t("title")))
                    color: win.gamePhase === "gameover"
                      ? "#fb7185"
                      : (win.gamePhase === "complete" ? win.accentColor : win.textColor)
                    font.pixelSize: win.isLarge ? 19 : 15
                    font.bold: true
                    font.letterSpacing: 2.2
                  }

                  // Run result: time for Sprint, score otherwise
                  PlainText {
                    visible: win.gamePhase === "gameover" || win.gamePhase === "complete"
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.isSprint
                      ? (win.gamePhase === "complete"
                        ? strings.t("time") + " " + Engine.formatTime(win.elapsedMs)
                        : strings.t("lines") + " " + win.currentLines + "/" + win.lineGoal)
                      : strings.t("score") + " " + win.currentScore
                    color: win.accentColor
                    font.pixelSize: win.isLarge ? 14 : 12
                    font.bold: true
                  }

                  PlainText {
                    visible: (win.resultIsBest || win.resultRank > 0) && (win.gamePhase === "gameover" || win.gamePhase === "complete")
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.resultIsBest ? strings.t("newBest") : strings.t("rank") + " #" + win.resultRank
                    color: win.accentAltColor
                    font.pixelSize: win.isLarge ? 11 : 9
                    font.bold: true
                    font.letterSpacing: 1.6
                  }

                  // Game mode picker (between runs)
                  Column {
                    visible: win.gamePhase === "ready" || win.gamePhase === "gameover" || win.gamePhase === "complete"
                    width: parent.width
                    spacing: win.isLarge ? 6 : 4

                    Row {
                      id: modeRow
                      anchors.horizontalCenter: parent.horizontalCenter
                      spacing: 4

                      Repeater {
                        model: Engine.MODE_ORDER
                        delegate: Rectangle {
                          required property string modelData
                          readonly property bool selected: win.gameMode === modelData
                          width: Math.floor((stateOverlay.width - 24 - 8) / 3)
                          height: win.isLarge ? 24 : 20
                          radius: height / 2
                          color: selected
                            ? Util.alpha(win.accentColor, 0.30)
                            : (modeMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.12) : Qt.rgba(1, 1, 1, 0.06))
                          border.width: 1
                          border.color: selected ? win.accentColor : Qt.rgba(1, 1, 1, 0.16)

                          PlainText {
                            anchors.centerIn: parent
                            text: strings.t("mode_" + modelData)
                            color: parent.selected ? win.textColor : win.mutedColor
                            font.pixelSize: win.isLarge ? 9 : 7
                            font.bold: true
                            font.letterSpacing: 0.4
                          }

                          MouseArea {
                            id: modeMouse
                            anchors.fill: parent
                            hoverEnabled: true
                            cursorShape: Qt.PointingHandCursor
                            onClicked: {
                              win.focusWidget()
                              win.selectMode(modelData)
                            }
                          }
                        }
                      }
                    }

                    PlainText {
                      width: parent.width
                      horizontalAlignment: Text.AlignHCenter
                      text: strings.t("modeDesc_" + win.gameMode)
                      color: win.mutedColor
                      font.pixelSize: win.isLarge ? 10 : 8
                      wrapMode: Text.WordWrap
                    }
                  }

                  // Tactile Glass CTA Button
                  Rectangle {
                    id: ctaBtn
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: win.isLarge ? 136 : 112
                    height: win.isLarge ? 36 : 30
                    radius: win.isLarge ? 18 : 15
                    color: ctaMouse.containsMouse
                      ? Util.alpha(win.accentColor, 0.36)
                      : Util.alpha(win.accentColor, 0.24)
                    border.width: 1
                    border.color: Util.alpha(win.accentColor, 0.78)
                    scale: ctaMouse.pressed ? 0.95 : 1.0
                    Behavior on scale { NumberAnimation { duration: Style.duration(90) } }

                    PlainText {
                      anchors.centerIn: parent
                      text: (win.gamePhase === "gameover" || win.gamePhase === "complete")
                        ? strings.t("restart")
                        : (win.gamePhase === "paused" ? strings.t("resume") : strings.t("play"))
                      color: win.textColor
                      font.pixelSize: win.isLarge ? 13 : 11
                      font.bold: true
                      font.letterSpacing: 1.5
                    }

                    MouseArea {
                      id: ctaMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        if (win.gamePhase === "gameover" || win.gamePhase === "complete") win.actionRestart()
                        else win.actionPlayOrResume()
                      }
                    }
                  }

                  // Secondary actions: back to mode menu (paused) + leaderboard
                  Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 6

                    Repeater {
                      model: win.gamePhase === "paused" ? ["menu", "scores"] : ["scores"]
                      delegate: Rectangle {
                        required property string modelData
                        width: win.isLarge ? 64 : 52
                        height: win.isLarge ? 26 : 22
                        radius: height / 2
                        color: secMouse.containsMouse ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: secMouse.containsMouse ? Util.alpha(win.accentColor, 0.6) : Qt.rgba(1, 1, 1, 0.18)
                        scale: secMouse.pressed ? 0.95 : 1.0
                        Behavior on scale { NumberAnimation { duration: Style.duration(90) } }

                        PlainText {
                          anchors.centerIn: parent
                          text: modelData === "menu" ? strings.t("menu") : strings.t("scores")
                          color: win.textColor
                          font.pixelSize: win.isLarge ? 10 : 8
                          font.bold: true
                          font.letterSpacing: 1.0
                        }

                        MouseArea {
                          id: secMouse
                          anchors.fill: parent
                          hoverEnabled: true
                          cursorShape: Qt.PointingHandCursor
                          onClicked: {
                            if (modelData === "menu") win.actionMenu()
                            else win.openLeaderboard(win.gameMode)
                          }
                        }
                      }
                    }
                  }

                  PlainText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: win.gamePhase === "paused"
                      ? strings.t("clickToFocus") + "\n" + strings.t("pausedKeys")
                      : strings.t("readyHint") + "\n" + strings.t("menuKeys")
                    color: win.mutedColor
                    font.pixelSize: win.isLarge ? 11 : 9
                    horizontalAlignment: Text.AlignHCenter
                    width: parent.width
                    wrapMode: Text.WordWrap
                  }
                }
              }

              // ---------------- LEADERBOARD PANEL ----------------
              Rectangle {
                id: leaderboardPanel
                anchors.fill: parent
                radius: parent.radius
                visible: opacity > 0.01
                opacity: win.leaderboardOpen ? 1.0 : 0.0
                color: Util.alpha(win.wellBase, 0.94)
                border.width: 1
                border.color: Util.alpha(win.accentColor, 0.35)
                Behavior on opacity { NumberAnimation { duration: Style.duration(150); easing.type: Easing.OutCubic } }

                readonly property var entries: (win.leaderboard && win.leaderboard[win.leaderboardMode])
                  ? win.leaderboard[win.leaderboardMode]
                  : []
                readonly property int rowH: win.isLarge ? 29 : 22

                // Absorb clicks so the board underneath does not start a game
                MouseArea {
                  anchors.fill: parent
                  enabled: win.leaderboardOpen
                  onClicked: win.focusWidget()
                }

                Column {
                  anchors.fill: parent
                  anchors.margins: win.isLarge ? 11 : 8
                  spacing: win.isLarge ? 7 : 5

                  PlainText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    text: strings.t("leaderboard")
                    color: win.accentColor
                    font.pixelSize: win.isLarge ? 14 : 11
                    font.bold: true
                    font.letterSpacing: 1.8
                  }

                  // Mode tabs
                  Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: 4
                    Repeater {
                      model: Engine.MODE_ORDER
                      delegate: Rectangle {
                        required property string modelData
                        readonly property bool selected: win.leaderboardMode === modelData
                        width: Math.floor((leaderboardPanel.width - (win.isLarge ? 22 : 16) - 8) / 3)
                        height: win.isLarge ? 22 : 18
                        radius: height / 2
                        color: selected ? Util.alpha(win.accentColor, 0.30) : Qt.rgba(1, 1, 1, 0.06)
                        border.width: 1
                        border.color: selected ? win.accentColor : Qt.rgba(1, 1, 1, 0.16)
                        PlainText {
                          anchors.centerIn: parent
                          text: strings.t("mode_" + modelData)
                          color: parent.selected ? win.textColor : win.mutedColor
                          font.pixelSize: win.isLarge ? 9 : 7
                          font.bold: true
                          font.letterSpacing: 0.4
                        }
                        MouseArea {
                          anchors.fill: parent
                          cursorShape: Qt.PointingHandCursor
                          onClicked: win.leaderboardMode = modelData
                        }
                      }
                    }
                  }

                  // Top 10 rows
                  Column {
                    width: parent.width
                    spacing: 0

                    Repeater {
                      model: 10
                      delegate: Rectangle {
                        required property int index
                        readonly property var entry: index < leaderboardPanel.entries.length ? leaderboardPanel.entries[index] : null
                        readonly property bool fresh: !!entry && win.lastEntryDate > 0 && entry.date === win.lastEntryDate
                        width: parent.width
                        height: leaderboardPanel.rowH
                        radius: 6
                        color: fresh
                          ? Util.alpha(win.accentColor, 0.20)
                          : (index % 2 === 0 ? Qt.rgba(1, 1, 1, 0.035) : "transparent")
                        border.width: fresh ? 1 : 0
                        border.color: Util.alpha(win.accentColor, 0.55)

                        PlainText {
                          x: 6
                          anchors.verticalCenter: parent.verticalCenter
                          width: win.isLarge ? 20 : 15
                          text: String(index + 1)
                          color: index === 0 && entry ? win.accentAltColor : win.mutedColor
                          font.pixelSize: win.isLarge ? 11 : 9
                          font.bold: true
                        }

                        PlainText {
                          x: win.isLarge ? 30 : 23
                          anchors.verticalCenter: parent.verticalCenter
                          text: !entry
                            ? "—"
                            : (win.leaderboardMode === "sprint" ? Engine.formatTime(entry.timeMs) : String(entry.score))
                              + (entry.done ? " ✓" : "")
                          color: entry ? win.textColor : win.mutedColor
                          font.pixelSize: win.isLarge ? 13 : 10
                          font.bold: !!entry
                        }

                        PlainText {
                          anchors.right: parent.right
                          anchors.rightMargin: 6
                          anchors.verticalCenter: parent.verticalCenter
                          visible: !!entry
                          text: {
                            if (!entry) return ""
                            var when = entry.date > 0 ? Qt.formatDate(new Date(entry.date), "d MMM") : strings.t("earlier")
                            if (win.isLarge && win.leaderboardMode !== "sprint" && entry.lines >= 0) {
                              return entry.lines + " " + strings.t("linesShort") + " · " + when
                            }
                            return when
                          }
                          color: win.mutedColor
                          font.pixelSize: win.isLarge ? 10 : 8
                        }
                      }
                    }
                  }

                  PlainText {
                    visible: leaderboardPanel.entries.length === 0
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    text: win.leaderboardMode === "sprint" ? strings.t("noRunsSprint") : strings.t("noRuns")
                    color: win.mutedColor
                    font.pixelSize: win.isLarge ? 10 : 8
                    wrapMode: Text.WordWrap
                  }

                  Rectangle {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: win.isLarge ? 96 : 76
                    height: win.isLarge ? 26 : 22
                    radius: height / 2
                    color: backMouse.containsMouse ? Util.alpha(win.accentColor, 0.32) : Util.alpha(win.accentColor, 0.20)
                    border.width: 1
                    border.color: Util.alpha(win.accentColor, 0.7)
                    PlainText {
                      anchors.centerIn: parent
                      text: strings.t("back")
                      color: win.textColor
                      font.pixelSize: win.isLarge ? 10 : 9
                      font.bold: true
                      font.letterSpacing: 1.2
                    }
                    MouseArea {
                      id: backMouse
                      anchors.fill: parent
                      hoverEnabled: true
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        win.focusWidget()
                        win.leaderboardOpen = false
                      }
                    }
                  }
                }
              }
            }

            // ---------------- RIGHT SIDEBAR (NEXT / HOLD / STATS) ----------------
            Column {
              width: win.sideW
              height: parent.height
              spacing: win.sideGap

              // NEXT 3 Preview Glass Card
              Rectangle {
                width: parent.width
                height: win.isLarge ? 176 : 128
                radius: win.isLarge ? 13 : 11
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.13)

                Column {
                  anchors.fill: parent
                  anchors.margins: win.isLarge ? 8 : 6
                  spacing: win.isLarge ? 5 : 3

                  PlainText {
                    text: strings.t("next")
                    color: win.mutedColor
                    font.pixelSize: win.isLarge ? 10 : 8
                    font.bold: true
                    font.letterSpacing: 1.4
                    anchors.horizontalCenter: parent.horizontalCenter
                  }

                  MiniPiece {
                    width: parent.width
                    height: win.isLarge ? 46 : 32
                    cellSize: win.isLarge ? 13 : 10
                    pieceType: win.currentNext.length > 0 ? win.currentNext[0] : ""
                    pieceColors: win.pieceColors
                  }
                  MiniPiece {
                    width: parent.width
                    height: win.isLarge ? 40 : 28
                    cellSize: win.isLarge ? 11 : 9
                    pieceType: win.currentNext.length > 1 ? win.currentNext[1] : ""
                    pieceColors: win.pieceColors
                    dimmed: false
                  }
                  MiniPiece {
                    width: parent.width
                    height: win.isLarge ? 36 : 26
                    cellSize: win.isLarge ? 10 : 8
                    pieceType: win.currentNext.length > 2 ? win.currentNext[2] : ""
                    pieceColors: win.pieceColors
                    dimmed: true
                  }
                }
              }

              // HOLD Glass Card (clickable!)
              Rectangle {
                width: parent.width
                height: win.isLarge ? 78 : 58
                radius: win.isLarge ? 13 : 11
                color: holdMouse.containsMouse
                  ? Util.alpha(win.accentColor, 0.14)
                  : Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: holdMouse.containsMouse
                  ? Util.alpha(win.accentColor, 0.45)
                  : Qt.rgba(1, 1, 1, 0.13)

                Column {
                  anchors.fill: parent
                  anchors.margins: win.isLarge ? 8 : 6
                  spacing: win.isLarge ? 4 : 2

                  PlainText {
                    text: strings.t("hold")
                    color: win.mutedColor
                    font.pixelSize: win.isLarge ? 10 : 8
                    font.bold: true
                    font.letterSpacing: 1.4
                    anchors.horizontalCenter: parent.horizontalCenter
                  }

                  MiniPiece {
                    width: parent.width
                    height: win.isLarge ? 42 : 32
                    cellSize: win.isLarge ? 13 : 10
                    pieceType: win.currentHold
                    pieceColors: win.pieceColors
                    dimmed: win.currentHoldUsed
                  }
                }

                MouseArea {
                  id: holdMouse
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: win.actionHold()
                }
              }

              // SCORE Glass Card
              Rectangle {
                width: parent.width
                height: win.isLarge ? 60 : 46
                radius: win.isLarge ? 12 : 10
                color: Qt.rgba(1, 1, 1, 0.06)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.12)

                Column {
                  anchors.centerIn: parent
                  spacing: win.isLarge ? 2 : 1

                  PlainText {
                    text: win.isSprint ? strings.t("time") : strings.t("score")
                    color: win.mutedColor
                    font.pixelSize: win.isLarge ? 10 : 8
                    font.bold: true
                    font.letterSpacing: 1.2
                    anchors.horizontalCenter: parent.horizontalCenter
                  }
                  PlainText {
                    text: win.isSprint ? Engine.formatTime(win.elapsedMs) : String(win.currentScore)
                    color: win.textColor
                    font.pixelSize: win.isLarge ? 17 : 13
                    font.bold: true
                    anchors.horizontalCenter: parent.horizontalCenter
                  }
                }
              }

              // BEST Glass Card
              Rectangle {
                width: parent.width
                height: win.isLarge ? 58 : 44
                radius: win.isLarge ? 12 : 10
                color: Qt.rgba(1, 1, 1, 0.05)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.10)

                Column {
                  anchors.centerIn: parent
                  spacing: win.isLarge ? 2 : 1

                  PlainText {
                    text: strings.t("best")
                    color: win.mutedColor
                    font.pixelSize: win.isLarge ? 10 : 8
                    font.bold: true
                    font.letterSpacing: 1.2
                    anchors.horizontalCenter: parent.horizontalCenter
                  }
                  PlainText {
                    text: win.isSprint
                      ? (win.sprintBestMs > 0 ? Engine.formatTime(win.sprintBestMs) : "--")
                      : String(win.currentBest)
                    color: win.accentColor
                    font.pixelSize: win.isLarge ? 16 : 12
                    font.bold: true
                    anchors.horizontalCenter: parent.horizontalCenter
                  }
                }
              }

              // LEVEL & LINES Glass Card
              Rectangle {
                width: parent.width
                height: win.isLarge ? 72 : 56
                radius: win.isLarge ? 12 : 10
                color: Qt.rgba(1, 1, 1, 0.05)
                border.width: 1
                border.color: Qt.rgba(1, 1, 1, 0.10)

                Column {
                  anchors.centerIn: parent
                  spacing: win.isLarge ? 5 : 3

                  Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: win.isLarge ? 14 : 10

                    Column {
                      spacing: 2
                      PlainText {
                        // Sprint has fixed speed, so show lines remaining instead of level
                        text: win.isSprint ? strings.t("left") : strings.t("level")
                        color: win.mutedColor
                        font.pixelSize: win.isLarge ? 10 : 8
                        font.bold: true
                        anchors.horizontalCenter: parent.horizontalCenter
                      }
                      PlainText {
                        text: win.isSprint
                          ? String(Math.max(0, win.lineGoal - win.currentLines))
                          : String(win.currentLevel)
                        color: win.textColor
                        font.pixelSize: win.isLarge ? 17 : 13
                        font.bold: true
                        anchors.horizontalCenter: parent.horizontalCenter
                      }
                    }

                    Rectangle {
                      width: 1
                      height: win.isLarge ? 32 : 24
                      anchors.verticalCenter: parent.verticalCenter
                      color: Qt.rgba(1, 1, 1, 0.12)
                    }

                    Column {
                      spacing: 2
                      PlainText {
                        text: strings.t("lines")
                        color: win.mutedColor
                        font.pixelSize: win.isLarge ? 10 : 8
                        font.bold: true
                        anchors.horizontalCenter: parent.horizontalCenter
                      }
                      PlainText {
                        text: String(win.currentLines)
                        color: win.textColor
                        font.pixelSize: win.isLarge ? 17 : 13
                        font.bold: true
                        anchors.horizontalCenter: parent.horizontalCenter
                      }
                    }
                  }

                  // Goal progress bar (Marathon / Sprint)
                  Rectangle {
                    visible: win.lineGoal > 0
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: win.sideW - (win.isLarge ? 24 : 18)
                    height: 3
                    radius: 1.5
                    color: Qt.rgba(1, 1, 1, 0.10)

                    Rectangle {
                      height: parent.height
                      radius: parent.radius
                      width: parent.width * Math.min(1, win.lineGoal > 0 ? win.currentLines / win.lineGoal : 0)
                      color: win.accentColor
                      Behavior on width { NumberAnimation { duration: Style.duration(220); easing.type: Easing.OutCubic } }
                    }
                  }
                }
              }
            }
          }

          // ---------------- TACTILE GLASS CONTROL BAR ----------------
          Row {
            id: controlRow
            width: parent.width
            height: win.controlsH
            spacing: win.isLarge ? 6 : 5

            readonly property int availW: width - spacing * 5
            readonly property int stdW: Math.floor(availW * 0.16)
            readonly property int dropW: Math.floor(availW * 0.19)
            readonly property int holdW: availW - stdW * 4 - dropW

            Repeater {
              model: [
                { id: "left",  label: "◀",    kind: "std" },
                { id: "down",  label: "▼",    kind: "std" },
                { id: "rot",   label: "↻",    kind: "std" },
                { id: "right", label: "▶",    kind: "std" },
                { id: "drop",  label: "⤓",    kind: "drop" },
                { id: "hold",  label: "HOLD", kind: "hold" }
              ]

              delegate: Rectangle {
                required property var modelData
                width: modelData.kind === "drop" ? controlRow.dropW : (modelData.kind === "hold" ? controlRow.holdW : controlRow.stdW)
                height: win.controlsH
                radius: win.isLarge ? 10 : 8
                color: btnArea.containsMouse
                  ? Util.alpha(win.accentColor, modelData.id === "drop" ? 0.34 : 0.20)
                  : (modelData.id === "drop" ? Util.alpha(win.accentColor, 0.16) : Qt.rgba(1, 1, 1, 0.07))
                border.width: 1
                border.color: btnArea.containsMouse || modelData.id === "drop"
                  ? Util.alpha(win.accentColor, 0.45)
                  : Qt.rgba(1, 1, 1, 0.13)
                scale: btnArea.pressed ? 0.93 : 1.0
                Behavior on scale { NumberAnimation { duration: Style.duration(80) } }

                PlainText {
                  anchors.centerIn: parent
                  text: modelData.label
                  color: win.textColor
                  font.pixelSize: modelData.id === "hold" ? (win.isLarge ? 11 : 9) : (win.isLarge ? 14 : 11)
                  font.bold: true
                }

                MouseArea {
                  id: btnArea
                  anchors.fill: parent
                  hoverEnabled: true
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (modelData.id === "left") win.actionMove(-1, 0)
                    else if (modelData.id === "right") win.actionMove(1, 0)
                    else if (modelData.id === "down") win.actionMove(0, 1)
                    else if (modelData.id === "rot") win.actionRotate(1)
                    else if (modelData.id === "drop") win.actionHardDrop()
                    else if (modelData.id === "hold") win.actionHold()
                  }
                }
              }
            }
          }

          // Subtle micro keybind hint strip
          PlainText {
            width: parent.width
            text: strings.t("keysHint")
            color: win.mutedColor
            font.pixelSize: win.isLarge ? 10 : 9
            horizontalAlignment: Text.AlignHCenter
            opacity: win.isFocused ? 0.92 : 0.62
          }
        }
      }

      // ---------------- SLIDE-DOWN GLASS STYLE DRAWER ----------------
      Rectangle {
        id: styleDrawer
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.topMargin: win.headerH + win.cardPad + 4
        anchors.leftMargin: win.cardPad - 2
        anchors.rightMargin: win.cardPad - 2
        height: styleContent.implicitHeight + 24
        radius: 14
        visible: opacity > 0.01
        opacity: win.styleDrawerOpen ? 1.0 : 0.0
        scale: win.styleDrawerOpen ? 1.0 : 0.96
        color: Util.alpha(win.surfaceBase, 0.92)
        border.width: 1
        border.color: Util.alpha(win.accentColor, 0.48)

        Behavior on opacity { NumberAnimation { duration: Style.duration(160); easing.type: Easing.OutCubic } }
        Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }

        // Absorb clicks so they don't hit the board beneath
        MouseArea { anchors.fill: parent }

        Column {
          id: styleContent
          anchors.fill: parent
          anchors.margins: 12
          spacing: 10

          // Palette Header
          PlainText {
            text: strings.t("palette")
            color: win.mutedColor
            font.pixelSize: 9
            font.bold: true
            font.letterSpacing: 1.2
          }

          // 5 Palette Swatch Pills
          Flow {
            width: parent.width
            spacing: 6

            Repeater {
              model: Engine.PALETTE_ORDER

              delegate: Rectangle {
                required property string modelData
                readonly property var pal: Engine.getPalette(modelData)
                readonly property bool selected: win.paletteId === modelData
                height: 24
                width: palRow.implicitWidth + 14
                radius: 12
                color: selected ? Util.alpha(pal.swatch, 0.28) : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: selected ? pal.swatch : Qt.rgba(1, 1, 1, 0.14)

                Row {
                  id: palRow
                  anchors.centerIn: parent
                  spacing: 5
                  Rectangle {
                    width: 8; height: 8; radius: 4
                    anchors.verticalCenter: parent.verticalCenter
                    color: pal.swatch
                  }
                  PlainText {
                    text: pal.label
                    color: win.textColor
                    font.pixelSize: 10
                    font.bold: selected
                  }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    win.settingsModified({ paletteId: modelData })
                  }
                }
              }
            }
          }

          // Glass Opacity Row
          Column {
            width: parent.width
            spacing: 5
            PlainText {
              text: strings.t("glass")
              color: win.mutedColor
              font.pixelSize: 9
              font.bold: true
              font.letterSpacing: 1.2
            }
            Row {
              width: parent.width
              spacing: 6
              Repeater {
                model: [
                  { id: "clear", label: strings.t("glassClear") },
                  { id: "frosted", label: strings.t("glassFrosted") },
                  { id: "deep", label: strings.t("glassDeep") }
                ]
                delegate: Rectangle {
                  required property var modelData
                  readonly property bool selected: win.glassMode === modelData.id
                  width: Math.floor((styleContent.width - 12) / 3)
                  height: 24
                  radius: 8
                  color: selected ? Util.alpha(win.accentColor, 0.26) : Qt.rgba(1, 1, 1, 0.07)
                  border.width: 1
                  border.color: selected ? win.accentColor : Qt.rgba(1, 1, 1, 0.13)

                  PlainText {
                    anchors.centerIn: parent
                    text: modelData.label
                    color: win.textColor
                    font.pixelSize: 10
                    font.bold: selected
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      win.settingsModified({ glassMode: modelData.id })
                    }
                  }
                }
              }
            }
          }

          // Size (Mini / Large) & Sound (Muted / On) Row
          Row {
            width: parent.width
            spacing: 8

            // Size Selector
            Column {
              width: Math.floor((parent.width - 8) * 0.56)
              spacing: 5

              PlainText {
                text: strings.t("size")
                color: win.mutedColor
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 1.2
              }

              Row {
                width: parent.width
                spacing: 5

                Repeater {
                  model: [
                    { id: "mini",  label: strings.t("sizeMini") },
                    { id: "large", label: strings.t("sizeLarge") }
                  ]
                  delegate: Rectangle {
                    required property var modelData
                    readonly property bool selected: win.sizeMode === modelData.id
                    width: Math.floor((parent.width - 5) / 2)
                    height: 24
                    radius: 8
                    color: selected ? Util.alpha(win.accentColor, 0.26) : Qt.rgba(1, 1, 1, 0.07)
                    border.width: 1
                    border.color: selected ? win.accentColor : Qt.rgba(1, 1, 1, 0.13)

                    PlainText {
                      anchors.centerIn: parent
                      text: modelData.label
                      color: win.textColor
                      font.pixelSize: 10
                      font.bold: selected
                    }
                    MouseArea {
                      anchors.fill: parent
                      cursorShape: Qt.PointingHandCursor
                      onClicked: {
                        win.settingsModified({ sizeMode: modelData.id })
                      }
                    }
                  }
                }
              }
            }

            // Sound Toggle
            Column {
              width: Math.floor((parent.width - 8) * 0.44)
              spacing: 5

              PlainText {
                text: strings.t("sound")
                color: win.mutedColor
                font.pixelSize: 9
                font.bold: true
                font.letterSpacing: 1.2
              }

              Rectangle {
                width: parent.width
                height: 24
                radius: 8
                color: win.soundEnabled ? Util.alpha(win.accentColor, 0.26) : Qt.rgba(1, 1, 1, 0.07)
                border.width: 1
                border.color: win.soundEnabled ? win.accentColor : Qt.rgba(1, 1, 1, 0.13)

                PlainText {
                  anchors.centerIn: parent
                  text: win.soundEnabled ? ("♪ " + strings.t("soundOn")) : strings.t("soundOff")
                  color: win.textColor
                  font.pixelSize: 10
                  font.bold: win.soundEnabled
                }
                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: win.toggleSound()
                }
              }
            }
          }

          // Game Mode Row (switching starts a fresh run in that mode)
          Column {
            width: parent.width
            spacing: 5
            PlainText {
              text: strings.t("mode")
              color: win.mutedColor
              font.pixelSize: 9
              font.bold: true
              font.letterSpacing: 1.2
            }
            Row {
              width: parent.width
              spacing: 6
              Repeater {
                model: Engine.MODE_ORDER
                delegate: Rectangle {
                  required property string modelData
                  readonly property bool selected: win.gameMode === modelData
                  width: Math.floor((styleContent.width - 12) / 3)
                  height: 24
                  radius: 8
                  color: selected ? Util.alpha(win.accentColor, 0.26) : Qt.rgba(1, 1, 1, 0.07)
                  border.width: 1
                  border.color: selected ? win.accentColor : Qt.rgba(1, 1, 1, 0.13)

                  PlainText {
                    anchors.centerIn: parent
                    text: strings.t("modeShort_" + modelData)
                    color: win.textColor
                    font.pixelSize: 10
                    font.bold: selected
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: win.selectMode(modelData)
                  }
                }
              }
            }
          }

          // Line-clear Effects Row
          Column {
            width: parent.width
            spacing: 5
            PlainText {
              text: strings.t("effects")
              color: win.mutedColor
              font.pixelSize: 9
              font.bold: true
              font.letterSpacing: 1.2
            }
            Row {
              width: parent.width
              spacing: 6
              Repeater {
                model: [
                  { id: "full", label: strings.t("effectsFull") },
                  { id: "lite", label: strings.t("effectsLite") }
                ]
                delegate: Rectangle {
                  required property var modelData
                  readonly property bool selected: win.effectsMode === modelData.id
                  width: Math.floor((styleContent.width - 6) / 2)
                  height: 24
                  radius: 8
                  color: selected ? Util.alpha(win.accentColor, 0.26) : Qt.rgba(1, 1, 1, 0.07)
                  border.width: 1
                  border.color: selected ? win.accentColor : Qt.rgba(1, 1, 1, 0.13)

                  PlainText {
                    anchors.centerIn: parent
                    text: modelData.label
                    color: win.textColor
                    font.pixelSize: 10
                    font.bold: selected
                  }
                  MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                      if (modelData.id === "lite") win.clearEffects()
                      win.settingsModified({ effectsMode: modelData.id })
                    }
                  }
                }
              }
            }
          }

          // Layer & Reset Position Row
          Row {
            width: parent.width
            spacing: 6

            Rectangle {
              width: Math.floor((parent.width - 6) * 0.54)
              height: 26
              radius: 8
              color: Qt.rgba(1, 1, 1, 0.08)
              border.width: 1
              border.color: win.alwaysOnTop ? win.accentColor : Qt.rgba(1, 1, 1, 0.15)

              PlainText {
                anchors.centerIn: parent
                text: strings.t("layer") + ": " + (win.alwaysOnTop ? strings.t("layerFloat") : strings.t("layerDesktop"))
                color: win.textColor
                font.pixelSize: 10
                font.bold: true
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  win.settingsModified({ alwaysOnTop: !win.alwaysOnTop })
                }
              }
            }

            Rectangle {
              width: Math.floor((parent.width - 6) * 0.46)
              height: 26
              radius: 8
              color: Qt.rgba(1, 1, 1, 0.08)
              border.width: 1
              border.color: Qt.rgba(1, 1, 1, 0.15)

              PlainText {
                anchors.centerIn: parent
                text: strings.t("resetPos")
                color: win.textColor
                font.pixelSize: 10
              }
              MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                  win.resetPosition()
                  win.styleDrawerOpen = false
                }
              }
            }
          }
        }
      }
    }
  }
}
