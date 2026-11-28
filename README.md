# Caelestia Dino

Playable Chrome Dino runner embedded in the Caelestia sidebar notification dock.

To start the game, click the dino image when there are no notifications in the sidebar. Esc, Close button or the back arrow to exit.



https://github.com/user-attachments/assets/58162b0a-b23b-445c-8960-a53a8bae0b1c



## Features and *enhancements

- Full Chrome Dino gameplay: jump, duck and avoid cacti, pterodactyls
- *Animated pterodactyl (2-frame flap at 120ms, out of sync with dino run at 100ms)
- *Two parallax effect clouds (at different heights and speeds)
- *Persistent high score (saved in `~/.local/state/caelestia-dino.txt`)
- *Auto-pause on focus loss, resume on focus gain
- *1s restart debounce (prevents held-key instant restart)
- Konami code god mode (Up Up Down Down Left Right Left Right)
- All sprites tinted to match your Caelestia palette via `Colouriser`
- Click-to-play UX: static image is the entry point, game overlays on top

## Requirements

- `caelestia-shell` (AUR package, or installed via `caelestia-cli`)
- Hyprland (or any WM running Quickshell)
- No additional packages needed

## Installation

### 1. Clone or download

```bash
git clone https://github.com/nuknes/caelestia-dino.git
cd caelestia-dino
DINO_DIR=$(pwd)
```

### 2. Create user override (if you don't have one)

Quickshell checks `~/.config/quickshell/caelestia/` first, then falls back to `/etc/xdg/quickshell/caelestia/`. To make edits that survive package updates, copy the system install to the user path:

```bash
cp -r /etc/xdg/quickshell/caelestia ~/.config/quickshell/caelestia
```

If you already have `~/.config/quickshell/caelestia/`, skip this step.

### 3. Backup NotifDock.qml and copy the game component and assets

```bash
cp ~/.config/quickshell/caelestia/modules/sidebar/NotifDock.qml ~/.config/quickshell/caelestia/modules/sidebar/NotifDock.qml.bak
cp DinoGame.qml ~/.config/quickshell/caelestia/modules/sidebar/
mkdir -p ~/.config/quickshell/caelestia/assets/dino
cp assets/dino/*.png ~/.config/quickshell/caelestia/assets/dino/
```

### 4. Apply the NotifDock patch

```bash
cd ~/.config/quickshell/caelestia/modules/sidebar
patch < $DINO_DIR/NotifDock.patch
```

This modifies `NotifDock.qml` to add the `gameActive` state, the click-to-play trigger, and the `DinoGame` Loader.

<details>
<summary>**Click here** for instructions to manually patch the file (if you prefer to edit by hand)</summary>

Make a backup copy first
```
cp ~/.config/quickshell/caelestia/modules/sidebar/NotifDock.qml ~/.config/quickshell/caelestia/modules/sidebar/NotifDock.qml.bak
```

Then open and edit `~/.config/quickshell/caelestia/modules/sidebar/NotifDock.qml`

**A.** Add to the root `Item` (near the `required property` declarations):

```qml
property bool gameActive: false
```

**B.** Inside `clipRect`, find the `Loader` that displays `Config.paths.noNotifsPic`. Add a `MouseArea` to its `Image`:

```qml
MouseArea {
    anchors.fill: parent
    cursorShape: Qt.PointingHandCursor
    onClicked: root.gameActive = true
}
```

**C.** Add `visible: !root.gameActive` to the `StyledFlickable` (id: `view`).

**D.** Add after the `StyledFlickable`, still inside `clipRect`:

```qml
Loader {
    z: 2
    anchors.fill: parent
    active: root.gameActive
    visible: active
    sourceComponent: DinoGame {
        onExit: root.gameActive = false
    }
}
```

</details>

### 5. Restart the shell

```bash
pkill -x qs && caelestia shell -d
```

Or, if you don't have `caelestia-cli` installed:

```bash
pkill -x qs && qs -c caelestia &
```

## Controls

| Input | Action |
|---|---|
| Space / Up / Left click | Jump |
| Down / S / Right click (hold) | Duck |
| Escape / Back arrow button | Exit game |
| Konami code | Toggle god mode |

## Tuning

All gameplay constants are at the top of `DinoGame.qml`:

```qml
readonly property real gravity: 2000
readonly property real jumpForce: -600
readonly property real initialSpeed: 300
readonly property real maxSpeed: 800
```

Bird heights (inside `spawnObstacle()`):

```qml
if (heightLevel === 0) objY = ground.y - 95       // high: jump kills
else if (heightLevel === 1) objY = ground.y - 70  // middle: duck or jump
else objY = ground.y - 45                         // low: jump only
```

Cloud speed (inside the timer):

```qml
cloudX -= gameSpeed * 0.25 * dt    // cloud 1
cloud2X -= gameSpeed * 0.15 * dt   // cloud 2 (slower = more distant)
```

Sprite tint (search for `Colouriser`):

```qml
colorizationColor: Colours.palette.m3primary           // dino
colorizationColor: Colours.palette.m3secondary         // obstacles, threats
colorizationColor: Colours.palette.m3outlineVariant    // clouds, ground
```

## Color Hierarchy

| Color | Role | Elements |
|---|---|---|
| `m3primary` | **You** | Dino, "PLAY CAELESTIA DINO", Score (HI + current), "Score: %1" |
| `m3secondary` | **Threats / Failure** | Obstacles, "GAME OVER" |
| `m3outline` | **Neutral chrome** | Body text, instructions, buttons |
| `m3outlineVariant` | **Environment** | Clouds, ground |

The logic being primary is everything *yours* (player + performance), secondary is everything *against you* (obstacles + death verdict). On the game-over screen the pairing is "GAME OVER" in secondary (failure) with "Score: %1" in primary (your achievement).


## File Structure

```
caelestia-dino/
├── README.md
├── DinoGame.qml              # game component (drop into modules/sidebar/)
└── assets/
    └── dino/
        ├── Chrome_T-Rex_Left_Run.png
        ├── Chrome_T-Rex_Right_Run.png
        ├── Chrome_T-Rex_Left_Duck.png
        ├── Chrome_T-Rex_Right_Duck.png
        ├── Dead_Chrome_T-Rex.png
        ├── 1_Cactus_Chrome_Dino.png
        ├── 3_Cactus_Chrome_Dino.png
        ├── Chrome_Pterodactyl_Up.png
        ├── Chrome_Pterodactyl_Down.png
        └── 2_Cloud_Chrome_Dino.png
```

## Architecture

```
NotifDock.qml
└── clipRect
    ├── Loader (z:1)  static image, click to start
    ├── StyledFlickable  notification list (hidden during game)
    └── Loader (z:2)  DinoGame (active when gameActive)
```

The game is a single `Item` with a 16ms `Timer` driving physics, animation frames, cloud drift, and collision detection. Obstacles are managed as a JS array rendered through 4 `Loader` slots. The pterodactyl uses a separate 120ms accumulator for its flap cycle, independent of the dino's 100ms run cycle.

High score persistence uses `Quickshell.Io` `Process` to shell out to `cat`/`echo` (the Quickshell QML engine does not expose `QtCore.File` or `QtQuick.Controls.Settings`).

## Uninstall (but why?)

<details>
<summary>**Click here** for instructions to uninstall Dino Game</summary>

Delete `DinoGame.qml`

```
rm ~/.config/quickshell/caelestia/modules/sidebar/DinoGame.qml
```

Delete the game assets 

```
rm -rf ~/.config/quickshell/caelestia/assets/dino
```

Restore backup `NotifDock.qml`

```
mv ~/.config/quickshell/caelestia/modules/sidebar/NotifDock.qml.bak ~/.config/quickshell/caelestia/modules/sidebar/NotifDock.qml
```

Restart the shell

```bash
pkill -x qs && caelestia shell -d
```
</details>

## Credits

- Original caelestia dino QML implementation: [dim-ghub/midnight-shell](https://github.com/dim-ghub/midnight-shell) (archived)
- Sprite assets: [Wikipedia Commons](https://commons.wikimedia.org) (Chrome Dino sprite sheet)
- Game mechanics reference: [dinogame.gg](https://dinogame.gg/blog/pixel-art-chrome-dino-game/)

## License

MIT (code). Sprite assets are from the Chrome Dino game (Google) and Wikipedia Commons, used for personal/fair-use purposes.   
