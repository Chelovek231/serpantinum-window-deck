# Window Deck — Serpantinum Plugin

Mission control, deep window inspector, interactive workspace mini-map, and quick window controls for [Serpantinum](https://serpantinum.dev) (`>= 2.8.0`). Built purely on the official `qs.sdk` plugin API.

![Preview](preview.png)

## Features

- **Top Bar Module (`BarDeck.qml`)**:
  - Displays the focused application's smart icon, elided title (configurable), live open-window counter, and active workspace badge.
  - **Left-click**: toggles the Window Deck popup.
  - **Scroll wheel**: cycles through workspaces.
  - **Middle-click**: toggles floating mode on the focused window (when compositor controls are available).
- **Mission Control & Inspector Popup (`DeckPopup.qml`)**:
  - **Live search & workspace filters**: filter by title, app ID, workspace, PID, or floating state; sort by Workspace, Memory, CPU, or Name; full keyboard navigation (`↑`/`↓`, `Enter`, `Esc`).
  - **Interactive Workspace Mini-Map**: proportional monitor layout preview showing tiled and floating windows on the selected workspace; click to inspect, double-click to focus.
  - **Deep Window Inspector**: live geometry (`W×H @ X,Y`), workspace and output monitor, Wayland vs XWayland badge, floating/fullscreen/pinned/idle-inhibit badges, PID, RSS memory, CPU %, and process uptime (queried only while open).
  - **Quick Window Controls** (Hyprland, Niri, Sway; graceful read-only/focus fallback on other compositors or when `exec` is revoked):
    - Focus, Float/Tile, Fullscreen, Pin/Unpin (auto-floats on Hyprland), Center, floating size presets (`50%`, `70%`, `90%`), move to workspace (with optional Follow toggle), Close, and 2-step confirmed Force Kill.
- **Desktop Widget (`DeckWidget.qml`)**:
  - Two variants: **Mission Control** (workspace switcher + live mini-map + quick window list) and **Active HUD** (focused window readout + quick controls).
- **IPC support**:
  - Bind a shortcut to `serpantinum plugin ipc chelovek231.window-deck toggle` (also supports `open` and `close`).
- **Zero idle CPU**:
  - Telemetry polling only runs while the popup or a desktop widget is visible.

## Installation

```bash
serpantinum plugin install chelovek231.window-deck
```

Or link a local clone for development:

```bash
serpantinum plugin validate .
serpantinum plugin link .
```

## Permissions & Optional Programs

- **`compositor`**: reads open windows, workspaces, and active workspace, and focuses windows/workspaces via `plugin.compositor`.
- **`exec`**: runs optional compositor CLIs (`hyprctl`, `niri`, `swaymsg`) for window geometry/controls and `ps` (single batched call per refresh) for process RAM/CPU/uptime while the popup or widget is visible. All programs are optional; revoking `exec` disables advanced controls and metrics cleanly while keeping window listing, search, and focusing working.

## License

Licensed under **AGPL-3.0-or-later**.
