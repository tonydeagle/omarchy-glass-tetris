# Changelog

All notable changes to Glass Tetris. Versions match `version` in `manifest.json`.

## 1.2.1 — 2026-12-19

Alignment with the Omarchy plugin / marketplace guidelines.

### Changed
- Shard particles and the Tetris board shake now respect `omarchy toggle animations` (skipped when `Style.duration()` reports motion is off).
- `manifest.json` declares `"license": "MIT"`.

### Docs
- README: new **Requirements** section (documents the optional Qt Multimedia dependency and what the plugin does / doesn't touch) and **Removal** section with uninstall and cleanup steps.

## 1.2.0 — 2026-12-19

### Added
- Local leaderboard: top 10 runs per mode with dates (score for Endless / Marathon, time for completed Sprints). Results screen shows **NEW BEST!** or **RANK #n**; newest entry highlighted. Open with **SCORES** or `L`. Existing bests are carried over.
- **MENU** button on the pause screen (`Q` / `Backspace`) to end a run and return to the mode picker.
- Mode shortcuts on the start / results screens: `1` `2` `3` or `Tab`.
- IPC: `leaderboard <endless|marathon|sprint>` prints the top 10.
- README: Updating and Keyboard Shortcut sections; refreshed preview image.

## 1.1.0 — 2026-12-19

### Added
- Game modes: **Endless** (the original game), **Marathon** (150 lines, speed caps at level 15) and **Sprint 40** (40 lines against a timer), each with its own saved best.
- Line-clear effects: centre-out dissolve with a light beam, glass shard particles, and a board shake + rim glow on a Tetris. **Full / Lite** toggle in the style drawer.
- IPC: `mode <endless|marathon|sprint>` and `effects <full|lite>`.

### Fixed
- Pausing during a line-clear animation no longer resets the game when resumed.

## 1.0.0 — 2026-12-04

- Initial release: frosted-glass Tetris desktop widget for Omarchy Shell with 5 palettes, 3 glass modes, Mini / Large sizes, Hold and Next queue, SRS rotation, and optional sound effects.
