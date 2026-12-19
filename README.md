# Glass Tetris for Omarchy

![Glass Tetris Preview](preview.png)

A modern, frosted-glass mini Tetris desktop widget built as a native **Omarchy Shell (`omarchy-shell`)** service plugin. It pins directly onto your Wayland desktop behind your windows (`WlrLayer.Bottom`), supports real Hyprland backdrop blur, stays fully controllable right on the desktop, and includes three game modes (Endless, Marathon, Sprint 40) with a local top-10 leaderboard, glass line-clear effects, customizable glass themes, two sizes, and optional crystalline sound effects.

## Features

- **Native Desktop Widget** — runs inside `omarchy-shell` (Quickshell / Qt Quick) on `WlrLayer.Bottom` behind windows, or pin it **On Top** (`WlrLayer.Top`) with one click.
- **Frosted Glass Styling** — 5 curated palettes (**Aurora**, **Omarchy** live theme sync, **Cyber Mint**, **Sunset**, **Frost**) and 3 glass opacity modes (**Air**, **Frost**, **Deep**).
- **Modern Guideline Tetris** — 7-bag randomizer, SRS rotation with wall kicks, ghost landing preview, Hold piece, 3-piece Next queue, lock delay, combos, and Back-to-Back Tetris bonuses.
- **Three Game Modes** — **Endless** (classic, speed keeps climbing), **Marathon** (clear 150 lines, speed caps at level 15), and **Sprint 40** (clear 40 lines against a live timer). Each mode keeps its own best score or best time. Pick a mode from the start screen, or pause and hit **MENU** to switch mid-game.
- **Local Leaderboard** — top 10 runs for each mode with dates (score for Endless/Marathon, time for Sprint). Your finishing rank (**NEW BEST!** or **RANK #n**) shows on the results screen, and the newest entry is highlighted. Open it any time with **SCORES** or `L`.
- **Line-Clear Effects** — cleared rows flare with a light beam and dissolve from the centre outward into glass shards; a Tetris shakes the board and lights up its rim. Switch to **Lite** in the style drawer for a simple flash.
- **Two Sizes** — switch between **Mini** (`296 × 480`) and **Large** (`390 × 616`) right from the style drawer.
- **Crystalline Sound Effects** — 9 lightweight synthesized glass audio cues via `QtMultimedia`, **muted by default** (zero audio streams until unmuted).
- **Full Desktop Control** — click the widget to focus keyboard controls (auto-pauses when you click another window), drag the header bar anywhere on screen, use the tactile bottom mouse buttons, or close (`✕`) and reopen anytime.
- **Scriptable** — show/hide, layer, size, palette, mode, effects and leaderboard are all available as `omarchy-shell` IPC commands, so you can bind them to hotkeys.

## Requirements

- **Omarchy** with `omarchy-shell` (Quickshell / Qt 6).
- **Qt Multimedia** (`qt6-multimedia`) — only for the optional sound effects. The audio engine is loaded only when you unmute, so the widget works without it; if sounds stay silent after unmuting, install it with `omarchy-pkg-add qt6-multimedia` and restart the shell.

No other dependencies. The plugin runs entirely inside `omarchy-shell`: it never runs shell commands, needs no network access or `sudo`, and only writes its own state file (`~/.local/state/omarchy/tetris-widget.json`).

## Installation

Install directly with the Omarchy CLI:

```bash
omarchy plugin add https://github.com/tonydeagle/omarchy-glass-tetris.git --enable
```

> **Note:** If the widget does not appear immediately after enabling, reload or restart the shell with `omarchy restart shell`.

### Enable Frosted Glass Blur (Recommended)

Add the Hyprland layer rule to `~/.config/hypr/looknfeel.lua` so Hyprland blurs your wallpaper behind the widget:

```lua
-- Glass Tetris desktop widget: enable Omarchy frosted glass blur behind its layer surface.
require("default.hypr.glass")()
hl.layer_rule({
  match = { namespace = "^omarchy-tetris$" },
  blur = true,
  ignore_alpha = 0.2,
})
```

Then reload Hyprland:

```bash
hyprctl reload
```

### Optional: App Launcher Entry (Reopen After Closing)

To reopen or toggle the widget from the Omarchy app launcher (`Super + Space`) after clicking `✕`:

```bash
mkdir -p ~/.local/share/applications ~/.local/share/icons
cp ~/.config/omarchy/plugins/tonydeagle.tetris/assets/glass-tetris.svg ~/.local/share/icons/glass-tetris.svg

cat <<EOF > ~/.local/share/applications/glass-tetris.desktop
[Desktop Entry]
Version=1.0
Type=Application
Name=Glass Tetris
Comment=Toggle the Glass Tetris Omarchy desktop widget
Exec=omarchy-shell tonydeagle.tetris toggle
Icon=$HOME/.local/share/icons/glass-tetris.svg
Terminal=false
Categories=Game;Utility;
Keywords=tetris;widget;desktop;glass;game;
EOF
```

### Optional: Keyboard Shortcut

Add a hotkey to show or hide the widget. Open your personal bindings from the Omarchy menu (`Super + Space` → **Setup → Keyboard → Keybindings**, which edits `~/.config/hypr/bindings.lua`) and add:

```lua
o.bind("SUPER + ALT + T", "Glass Tetris", "omarchy-shell tonydeagle.tetris toggle")
```

Save and close the editor; Omarchy reloads the bindings for you. If the key doesn't respond, log out and back in.

Optionally, bind a second key to float the widget above your windows:

```lua
o.bind("SUPER + ALT + SHIFT + T", "Glass Tetris on top", "omarchy-shell tonydeagle.tetris toggleLayer")
```

> `Super + Alt + T` isn't used by Omarchy's default hotkeys. Avoid `Super + Shift + T` (btop) and `Super + Ctrl + T` (theme picker). Any other `omarchy-shell tonydeagle.tetris …` command from [IPC Commands](#ipc-commands) can be bound the same way.

## Updating

Glass Tetris is installed as a git-managed shell plugin, so **Update > Omarchy** in the Omarchy menu does not update it — that updates Omarchy itself and your system packages. Update the widget with the plugin command, then restart the shell:

```bash
omarchy plugin update tonydeagle.tetris
```

```bash
omarchy restart shell
```

Running `omarchy plugin update` with no ID updates every git-installed plugin at once. The update fast-forwards your local copy to the latest commit, shows you the changes before applying them, and rolls back if the new version fails validation. Your settings, best scores and Sprint times are kept.

## Removal

Remove the plugin and restart the shell:

```bash
omarchy plugin remove tonydeagle.tetris
```

```bash
omarchy restart shell
```

Optionally clean up what the plugin or the optional setup steps above created:

```bash
rm -f ~/.local/state/omarchy/tetris-widget.json          # settings, best scores and leaderboard
rm -f ~/.local/share/applications/glass-tetris.desktop   # app launcher entry
rm -f ~/.local/share/icons/glass-tetris.svg              # launcher icon
```

If you added the blur rule to `~/.config/hypr/looknfeel.lua` or a hotkey to `~/.config/hypr/bindings.lua`, delete those lines too.

## Controls

| Action | Keyboard | Mouse / Widget |
|---|---|---|
| Move Left / Right | `←` / `→` or `A` / `D` | `◀` / `▶` |
| Soft Drop | `↓` / `S` | `▼` |
| Rotate CW / CCW | `↑` / `W` / `X` · `Z` | `↻` |
| Hard Drop | `Space` | `⤓` |
| Hold Piece | `C` / `Shift` | `HOLD` or Hold box |
| Pause / Resume | `P` / `Enter` | `▶` / `❚❚` |
| New Game | `R` | `↻` (header) |
| Back to Mode Menu (while paused) | `Q` / `Backspace` | `MENU` on the pause screen |
| Choose Mode (start / results screen) | `1` `2` `3` or `Tab` | Mode pills |
| Leaderboard | `L` (`←` / `→` switch mode, `Esc` close) | `SCORES` button |
| Toggle Sound | `M` | `♪` (header) |
| Pause & Unfocus | `Esc` | Click outside widget |
| Reposition Widget | — | Drag the `TETRIS` header bar |
| Close Widget | — | `✕` (header) |

## IPC Commands

Control the widget from scripts or Hyprland keybindings:

```bash
omarchy-shell tonydeagle.tetris toggle          # Show or hide the widget
omarchy-shell tonydeagle.tetris open            # Show the widget
omarchy-shell tonydeagle.tetris close           # Hide the widget
omarchy-shell tonydeagle.tetris toggleLayer     # Switch Desktop vs. On Top
omarchy-shell tonydeagle.tetris toggleSound     # Mute / unmute sound effects
omarchy-shell tonydeagle.tetris size large      # Switch size: mini | large
omarchy-shell tonydeagle.tetris palette aurora  # aurora | omarchy | cyber | sunset | frosted
omarchy-shell tonydeagle.tetris resetPosition   # Reset to default desktop position
omarchy-shell tonydeagle.tetris mode sprint     # Game mode: endless | marathon | sprint
omarchy-shell tonydeagle.tetris effects lite    # Line-clear effects: full | lite
omarchy-shell tonydeagle.tetris leaderboard sprint  # Print the top 10 for a mode
```

## Game Modes

| Mode | Goal | Speed | Best tracked |
|---|---|---|---|
| **Endless** | Survive as long as you can | Rises every 10 lines, no cap | Score |
| **Marathon** | Clear 150 lines | Rises every 10 lines, caps at level 15 | Score |
| **Sprint 40** | Clear 40 lines | Fixed at level 1 | Time |

Pick a mode from the pills on the start / results screen or from **Mode** in the style drawer. Mid-game, pause and press **MENU** (or `Q`) to end the run and return to the mode picker. Switching mode starts a fresh run.

Finished runs are added to that mode's top 10 leaderboard (open it with **SCORES** or `L`). Sprint only records completed 40-line runs; a Marathon run that reaches 150 lines is marked with ✓.

State (position, best scores and Sprint time, leaderboard, game mode, palette, glass opacity, size, sound, effects, and visibility) is stored in `~/.local/state/omarchy/tetris-widget.json`.

## Changelog

See [CHANGELOG.md](CHANGELOG.md).

## License

MIT — see [LICENSE](LICENSE).
