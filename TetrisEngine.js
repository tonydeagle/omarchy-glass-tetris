.pragma library

var COLS = 10
var ROWS = 20

var PIECE_TYPES = ["I", "O", "T", "S", "Z", "J", "L"]

// SRS rotation states (x, y) inside each piece's local grid
var SHAPES = {
  I: [
    [[0, 1], [1, 1], [2, 1], [3, 1]],
    [[2, 0], [2, 1], [2, 2], [2, 3]],
    [[0, 2], [1, 2], [2, 2], [3, 2]],
    [[1, 0], [1, 1], [1, 2], [1, 3]]
  ],
  O: [
    [[1, 0], [2, 0], [1, 1], [2, 1]],
    [[1, 0], [2, 0], [1, 1], [2, 1]],
    [[1, 0], [2, 0], [1, 1], [2, 1]],
    [[1, 0], [2, 0], [1, 1], [2, 1]]
  ],
  T: [
    [[1, 0], [0, 1], [1, 1], [2, 1]],
    [[1, 0], [1, 1], [2, 1], [1, 2]],
    [[0, 1], [1, 1], [2, 1], [1, 2]],
    [[1, 0], [0, 1], [1, 1], [1, 2]]
  ],
  S: [
    [[1, 0], [2, 0], [0, 1], [1, 1]],
    [[1, 0], [1, 1], [2, 1], [2, 2]],
    [[1, 1], [2, 1], [0, 2], [1, 2]],
    [[0, 0], [0, 1], [1, 1], [1, 2]]
  ],
  Z: [
    [[0, 0], [1, 0], [1, 1], [2, 1]],
    [[2, 0], [1, 1], [2, 1], [1, 2]],
    [[0, 1], [1, 1], [1, 2], [2, 2]],
    [[1, 0], [0, 1], [1, 1], [0, 2]]
  ],
  J: [
    [[0, 0], [0, 1], [1, 1], [2, 1]],
    [[1, 0], [2, 0], [1, 1], [1, 2]],
    [[0, 1], [1, 1], [2, 1], [2, 2]],
    [[1, 0], [1, 1], [0, 2], [1, 2]]
  ],
  L: [
    [[2, 0], [0, 1], [1, 1], [2, 1]],
    [[1, 0], [1, 1], [1, 2], [2, 2]],
    [[0, 1], [1, 1], [2, 1], [0, 2]],
    [[0, 0], [1, 0], [1, 1], [1, 2]]
  ]
}

// SRS wall kick tables (dx, dy where +y is downward on screen)
var JLSTZ_KICKS = {
  "0>1": [[0, 0], [-1, 0], [-1, -1], [0, 2], [-1, 2]],
  "1>0": [[0, 0], [1, 0], [1, 1], [0, -2], [1, -2]],
  "1>2": [[0, 0], [1, 0], [1, 1], [0, -2], [1, -2]],
  "2>1": [[0, 0], [-1, 0], [-1, -1], [0, 2], [-1, 2]],
  "2>3": [[0, 0], [1, 0], [1, -1], [0, 2], [1, 2]],
  "3>2": [[0, 0], [-1, 0], [-1, 1], [0, -2], [-1, -2]],
  "3>0": [[0, 0], [-1, 0], [-1, 1], [0, -2], [-1, -2]],
  "0>3": [[0, 0], [1, 0], [1, -1], [0, 2], [1, 2]]
}

var I_KICKS = {
  "0>1": [[0, 0], [-2, 0], [1, 0], [-2, 1], [1, -2]],
  "1>0": [[0, 0], [2, 0], [-1, 0], [2, -1], [-1, 2]],
  "1>2": [[0, 0], [-1, 0], [2, 0], [-1, -2], [2, 1]],
  "2>1": [[0, 0], [1, 0], [-2, 0], [1, 2], [-2, -1]],
  "2>3": [[0, 0], [2, 0], [-1, 0], [2, -1], [-1, 2]],
  "3>2": [[0, 0], [-2, 0], [1, 0], [-2, 1], [1, -2]],
  "3>0": [[0, 0], [1, 0], [-2, 0], [1, 2], [-2, -1]],
  "0>3": [[0, 0], [-1, 0], [2, 0], [-1, -2], [2, 1]]
}

// Game modes
//   endless  — classic play forever, speed keeps climbing
//   marathon — clear 150 lines, speed caps at level 15
//   sprint   — clear 40 lines as fast as possible at level 1 gravity
var MODE_ORDER = ["endless", "marathon", "sprint"]

var MODES = {
  endless:  { id: "endless",  lineGoal: 0,   maxLevel: 0 },
  marathon: { id: "marathon", lineGoal: 150, maxLevel: 15 },
  sprint:   { id: "sprint",   lineGoal: 40,  maxLevel: 1 }
}

function getMode(id) {
  return MODES[id] || MODES.endless
}

function normalizeMode(id) {
  return MODES[id] ? id : "endless"
}

// 83456 ms -> "1:23.45"
function formatTime(ms) {
  var total = Math.max(0, Math.floor(Number(ms) || 0))
  var cs = Math.floor(total / 10) % 100
  var sec = Math.floor(total / 1000) % 60
  var min = Math.floor(total / 60000)
  return min + ":" + (sec < 10 ? "0" : "") + sec + "." + (cs < 10 ? "0" : "") + cs
}

var PALETTE_ORDER = ["aurora", "omarchy", "cyber", "sunset", "frosted"]

var PALETTES = {
  aurora: {
    id: "aurora",
    label: "Aurora",
    swatch: "#38e8ff",
    surface: "#0d1324",
    well: "#070b16",
    accent: "#38e8ff",
    accentAlt: "#a855f7",
    text: "#eef6ff",
    muted: "#8ea4c8",
    pieces: {
      I: "#38e8ff",
      O: "#facc15",
      T: "#b36bff",
      S: "#34d399",
      Z: "#fb5b86",
      J: "#5b8cff",
      L: "#ff9b42"
    }
  },
  omarchy: {
    id: "omarchy",
    label: "Omarchy",
    swatch: "#7aa2f7",
    useSystemTheme: true,
    surface: "#101315",
    well: "#090b0e",
    accent: "#7aa2f7",
    accentAlt: "#bb9af7",
    text: "#e2e8f0",
    muted: "#94a3b8",
    pieces: {
      I: "#67e8f9",
      O: "#fde047",
      T: "#c084fc",
      S: "#4ade80",
      Z: "#fb7185",
      J: "#60a5fa",
      L: "#fb923c"
    }
  },
  cyber: {
    id: "cyber",
    label: "Cyber Mint",
    swatch: "#2ee6b8",
    surface: "#081718",
    well: "#040d0e",
    accent: "#2ee6b8",
    accentAlt: "#38bdf8",
    text: "#e6fff8",
    muted: "#7db2a9",
    pieces: {
      I: "#2ee6b8",
      O: "#c7f464",
      T: "#7c7cff",
      S: "#00f59b",
      Z: "#ff4f87",
      J: "#38bdf8",
      L: "#ffb347"
    }
  },
  sunset: {
    id: "sunset",
    label: "Sunset",
    swatch: "#ff7e67",
    surface: "#1c101b",
    well: "#110912",
    accent: "#ff7e67",
    accentAlt: "#f472b6",
    text: "#fff1f2",
    muted: "#c69aa8",
    pieces: {
      I: "#fda4af",
      O: "#fcd34d",
      T: "#c084fc",
      S: "#fb923c",
      Z: "#f43f5e",
      J: "#818cf8",
      L: "#f97316"
    }
  },
  frosted: {
    id: "frosted",
    label: "Frost",
    swatch: "#dbeafe",
    surface: "#121720",
    well: "#0a0d13",
    accent: "#e2f1ff",
    accentAlt: "#93c5fd",
    text: "#f8fafc",
    muted: "#9aa8ba",
    pieces: {
      I: "#e0f2fe",
      O: "#f1f5f9",
      T: "#cbd5e1",
      S: "#bae6fd",
      Z: "#93c5fd",
      J: "#a5b4fc",
      L: "#d8e2ef"
    }
  }
}

function getPalette(id) {
  return PALETTES[id] || PALETTES.aurora
}

function makeEmptyBoard() {
  var rows = []
  for (var r = 0; r < ROWS; r++) {
    var row = []
    for (var c = 0; c < COLS; c++) row.push("")
    rows.push(row)
  }
  return rows
}

function shuffledBag() {
  var bag = PIECE_TYPES.slice()
  for (var i = bag.length - 1; i > 0; i--) {
    var j = Math.floor(Math.random() * (i + 1))
    var tmp = bag[i]
    bag[i] = bag[j]
    bag[j] = tmp
  }
  return bag
}

function refillQueue(queue) {
  var q = queue ? queue.slice() : []
  while (q.length < 7) {
    q = q.concat(shuffledBag())
  }
  return q
}

function getPieceCells(type, rotation) {
  var shapeSet = SHAPES[type]
  if (!shapeSet) return []
  return shapeSet[((rotation % 4) + 4) % 4]
}

function collides(board, type, rotation, px, py) {
  var cells = getPieceCells(type, rotation)
  for (var i = 0; i < cells.length; i++) {
    var x = px + cells[i][0]
    var y = py + cells[i][1]
    if (x < 0 || x >= COLS || y >= ROWS) return true
    if (y >= 0 && board[y][x] !== "") return true
  }
  return false
}

function spawnPiece(game) {
  var queue = refillQueue(game.queue)
  var type = queue.shift()
  queue = refillQueue(queue)
  var px = 3
  var py = type === "I" ? -1 : 0
  game.queue = queue
  game.current = { type: type, rotation: 0, x: px, y: py }
  game.holdUsed = false
  if (collides(game.board, type, 0, px, py)) {
    // Try one row higher before declaring top-out
    if (!collides(game.board, type, 0, px, py - 1)) {
      game.current.y = py - 1
    } else {
      game.phase = "gameover"
    }
  }
}

function createGame(highScore, mode) {
  var modeId = normalizeMode(mode)
  var game = {
    mode: modeId,
    lineGoal: getMode(modeId).lineGoal,
    goalReached: false,
    board: makeEmptyBoard(),
    queue: refillQueue([]),
    current: null,
    holdType: "",
    holdUsed: false,
    score: 0,
    highScore: Math.max(0, Number(highScore) || 0),
    lines: 0,
    level: 1,
    combo: -1,
    backToBack: false,
    phase: "ready", // ready | playing | paused | gameover | complete
    clearingRows: [],
    lastBanner: "",
    lastBannerSeq: 0
  }
  spawnPiece(game)
  return game
}

function startGame(game) {
  if (game.phase === "gameover" || game.phase === "complete" || !game.current) {
    var fresh = createGame(game.highScore, game.mode)
    fresh.phase = "playing"
    return fresh
  }
  game.phase = "playing"
  return game
}

function restartGame(highScore, mode) {
  var fresh = createGame(highScore, mode)
  fresh.phase = "playing"
  return fresh
}

function getGhostY(game) {
  if (!game || !game.current) return 0
  var c = game.current
  var gy = c.y
  while (!collides(game.board, c.type, c.rotation, c.x, gy + 1)) {
    gy++
  }
  return gy
}

function move(game, dx, dy) {
  if (!game || game.phase !== "playing" || !game.current || game.clearingRows.length > 0) return false
  var c = game.current
  if (!collides(game.board, c.type, c.rotation, c.x + dx, c.y + dy)) {
    c.x += dx
    c.y += dy
    if (dy > 0) {
      game.score += dy
      if (game.score > game.highScore) game.highScore = game.score
    }
    return true
  }
  return false
}

function rotate(game, dir) {
  if (!game || game.phase !== "playing" || !game.current || game.clearingRows.length > 0) return false
  var c = game.current
  if (c.type === "O") return true
  var from = c.rotation
  var to = (from + (dir > 0 ? 1 : 3)) % 4
  var key = from + ">" + to
  var table = c.type === "I" ? I_KICKS : JLSTZ_KICKS
  var kicks = table[key] || [[0, 0]]
  for (var i = 0; i < kicks.length; i++) {
    var nx = c.x + kicks[i][0]
    var ny = c.y + kicks[i][1]
    if (!collides(game.board, c.type, to, nx, ny)) {
      c.x = nx
      c.y = ny
      c.rotation = to
      return true
    }
  }
  return false
}

function hold(game) {
  if (!game || game.phase !== "playing" || !game.current || game.holdUsed || game.clearingRows.length > 0) return false
  var prevHold = game.holdType
  game.holdType = game.current.type
  if (prevHold) {
    var py = prevHold === "I" ? -1 : 0
    game.current = { type: prevHold, rotation: 0, x: 3, y: py }
    if (collides(game.board, prevHold, 0, 3, py)) {
      game.phase = "gameover"
    }
  } else {
    spawnPiece(game)
  }
  game.holdUsed = true
  return true
}

function findFullRows(board) {
  var rows = []
  for (var r = 0; r < ROWS; r++) {
    var full = true
    for (var c = 0; c < COLS; c++) {
      if (board[r][c] === "") {
        full = false
        break
      }
    }
    if (full) rows.push(r)
  }
  return rows
}

function lockCurrent(game) {
  if (!game || !game.current) return { locked: false, cleared: 0 }
  var c = game.current
  var cells = getPieceCells(c.type, c.rotation)
  var aboveTop = true
  for (var i = 0; i < cells.length; i++) {
    var x = c.x + cells[i][0]
    var y = c.y + cells[i][1]
    if (y >= 0 && y < ROWS && x >= 0 && x < COLS) {
      game.board[y][x] = c.type
      aboveTop = false
    }
  }
  if (aboveTop) {
    game.current = null
    game.phase = "gameover"
    return { locked: true, cleared: 0 }
  }

  var fullRows = findFullRows(game.board)
  if (fullRows.length > 0) {
    game.clearingRows = fullRows
    game.current = null
    applyLineScore(game, fullRows.length)
    return { locked: true, cleared: fullRows.length }
  }

  game.combo = -1
  spawnPiece(game)
  return { locked: true, cleared: 0 }
}

function applyLineScore(game, count) {
  var basePoints = [0, 100, 300, 500, 800]
  var names = ["", "SINGLE", "DOUBLE", "TRIPLE", "TETRIS!"]
  var pts = (basePoints[count] || 800) * game.level
  var label = names[count] || "CLEAR!"

  if (count === 4) {
    if (game.backToBack) {
      pts = Math.round(pts * 1.5)
      label = "B2B TETRIS!"
    }
    game.backToBack = true
  } else {
    game.backToBack = false
  }

  game.combo += 1
  if (game.combo > 0) {
    pts += 50 * game.combo * game.level
    label = label + " x" + (game.combo + 1)
  }

  game.score += pts
  if (game.score > game.highScore) game.highScore = game.score
  game.lines += count
  var lvl = Math.floor(game.lines / 10) + 1
  var maxLevel = getMode(game.mode).maxLevel
  if (maxLevel > 0) lvl = Math.min(lvl, maxLevel)
  game.level = lvl
  if (game.lineGoal > 0 && game.lines >= game.lineGoal) game.goalReached = true
  game.lastBanner = label + " +" + pts
  game.lastBannerSeq += 1
}

function finishLineClear(game) {
  if (!game || game.clearingRows.length === 0) return false
  var toRemove = {}
  for (var i = 0; i < game.clearingRows.length; i++) {
    toRemove[game.clearingRows[i]] = true
  }
  var nextBoard = []
  for (var r = 0; r < ROWS; r++) {
    if (!toRemove[r]) nextBoard.push(game.board[r])
  }
  while (nextBoard.length < ROWS) {
    var empty = []
    for (var c = 0; c < COLS; c++) empty.push("")
    nextBoard.unshift(empty)
  }
  game.board = nextBoard
  game.clearingRows = []
  if (game.goalReached) {
    game.current = null
    game.phase = "complete"
  } else if (game.phase !== "gameover") {
    // Spawn even when paused mid-clear so resuming continues the same game
    spawnPiece(game)
  }
  return true
}

function hardDrop(game) {
  if (!game || game.phase !== "playing" || !game.current || game.clearingRows.length > 0) {
    return { dropped: 0, cleared: 0 }
  }
  var gy = getGhostY(game)
  var dist = Math.max(0, gy - game.current.y)
  game.current.y = gy
  game.score += dist * 2
  if (game.score > game.highScore) game.highScore = game.score
  var res = lockCurrent(game)
  return { dropped: dist, cleared: res.cleared }
}

function isOnGround(game) {
  if (!game || !game.current) return false
  var c = game.current
  return collides(game.board, c.type, c.rotation, c.x, c.y + 1)
}

function dropIntervalMs(level) {
  // Smooth modern speed curve from 780ms at Lv1 down to 95ms at Lv15+
  var lvl = Math.max(1, Number(level) || 1)
  return Math.max(95, Math.round(780 * Math.pow(0.86, lvl - 1)))
}

// Compute compact bounding box for mini piece previews (Hold / Next)
function previewCells(type) {
  if (!type || !SHAPES[type]) return { cells: [], cols: 0, rows: 0 }
  var raw = SHAPES[type][0]
  var minX = 99, maxX = -99, minY = 99, maxY = -99
  for (var i = 0; i < raw.length; i++) {
    if (raw[i][0] < minX) minX = raw[i][0]
    if (raw[i][0] > maxX) maxX = raw[i][0]
    if (raw[i][1] < minY) minY = raw[i][1]
    if (raw[i][1] > maxY) maxY = raw[i][1]
  }
  var norm = []
  for (var j = 0; j < raw.length; j++) {
    norm.push([raw[j][0] - minX, raw[j][1] - minY])
  }
  return {
    cells: norm,
    cols: maxX - minX + 1,
    rows: maxY - minY + 1
  }
}

// ---------------- Local leaderboard (top 10 per mode) ----------------
// Entry: { score, lines, level, timeMs, date, done }
//   endless / marathon rank by score (desc), sprint ranks by timeMs (asc).
//   Ties go to the earlier run. date is a ms timestamp (0 = unknown/imported).

var LEADERBOARD_SIZE = 10

function emptyLeaderboard() {
  return { endless: [], marathon: [], sprint: [] }
}

function isValidEntry(mode, e) {
  if (!e || typeof e !== "object") return false
  if (mode === "sprint") return typeof e.timeMs === "number" && isFinite(e.timeMs) && e.timeMs > 0
  return typeof e.score === "number" && isFinite(e.score) && e.score > 0
}

function cleanEntry(e) {
  return {
    score: Math.max(0, Math.floor(Number(e.score) || 0)),
    lines: Math.floor(Number(e.lines) >= 0 ? Number(e.lines) : -1),
    level: Math.max(0, Math.floor(Number(e.level) || 0)),
    timeMs: Math.max(0, Math.round(Number(e.timeMs) || 0)),
    date: Math.max(0, Math.floor(Number(e.date) || 0)),
    done: !!e.done
  }
}

function compareEntries(mode, a, b) {
  if (mode === "sprint") {
    if (a.timeMs !== b.timeMs) return a.timeMs - b.timeMs
  } else if (a.score !== b.score) {
    return b.score - a.score
  }
  return a.date - b.date
}

function normalizeLeaderboard(raw) {
  var out = emptyLeaderboard()
  if (!raw || typeof raw !== "object") return out
  for (var i = 0; i < MODE_ORDER.length; i++) {
    var mode = MODE_ORDER[i]
    var list = Array.isArray(raw[mode]) ? raw[mode] : []
    var clean = []
    for (var j = 0; j < list.length; j++) {
      if (isValidEntry(mode, list[j])) clean.push(cleanEntry(list[j]))
    }
    clean.sort(function(a, b) { return compareEntries(mode, a, b) })
    out[mode] = clean.slice(0, LEADERBOARD_SIZE)
  }
  return out
}

// Returns { board, rank } where rank is 1-based, or 0 if the entry did not make the list.
function leaderboardInsert(board, mode, entry) {
  var modeId = normalizeMode(mode)
  var next = normalizeLeaderboard(board)
  if (!isValidEntry(modeId, entry)) return { board: next, rank: 0 }
  var e = cleanEntry(entry)
  var list = next[modeId].slice()
  list.push(e)
  list.sort(function(a, b) { return compareEntries(modeId, a, b) })
  var rank = list.indexOf(e) + 1
  if (rank > LEADERBOARD_SIZE) rank = 0
  next[modeId] = list.slice(0, LEADERBOARD_SIZE)
  return { board: next, rank: rank }
}

// Seed an empty mode list from a best score/time saved before the leaderboard existed.
function seedLeaderboard(board, highScore, marathonBest, sprintBestMs) {
  var next = normalizeLeaderboard(board)
  if (next.endless.length === 0 && highScore > 0) next.endless.push(cleanEntry({ score: highScore, lines: -1 }))
  if (next.marathon.length === 0 && marathonBest > 0) next.marathon.push(cleanEntry({ score: marathonBest, lines: -1 }))
  if (next.sprint.length === 0 && sprintBestMs > 0) next.sprint.push(cleanEntry({ timeMs: sprintBestMs, lines: 40 }))
  return next
}
