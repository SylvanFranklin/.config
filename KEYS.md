# Global keys

This sheet lists the global keys that this config defines.
Keys that work only in one application (Rex, Ghostty, Neovim, tmux) are not in this sheet.

- ⌥ = Option, ⌘ = Command, ⌃ = Control, ⇧ = Shift.
- Hyper = ⌘⌃⌥⇧. The right Command key gives Hyper (Karabiner).

## Karabiner (key changes)

| Key | Result |
| --- | --- |
| Caps Lock (tap) | Escape |
| Caps Lock (hold) | Control |
| ⌃ [ | Escape |
| Right Option | F5 |
| Right Command | Hyper |
| All letters | Colemak Mod-DH layout |

File: `karabiner/karabiner.json`

## AeroSpace: open apps

Each key opens the app, or focuses it, on its home workspace.

| Key | App | Workspace |
| --- | --- | --- |
| ⌥ A | Herdr | GHOSTTY |
| ⌥ W | Helium | HELIUM |
| ⌥ E | Finder | FINDER |
| ⌥ G | Messages | MSG |
| ⌥ M | Mail | MAIL |
| ⌥ N | Anki | ANKI |
| ⌥ R | Sioyek | SIOYEK |
| ⌥ O | OBS | DAVINCI |
| ⌥ S | Music | MUSIC |
| ⌥ Y | Raycast AI Chat | RAYCASTAI |
| Hyper F | Figma | FIGMA |
| Hyper V | DaVinci Resolve | DAVINCI |

## AeroSpace: workspaces

| Key | Action |
| --- | --- |
| ⌥ 1 … 0 | Go to GHOSTTY, HELIUM, FINDER, VESKTOP, MSG, FIGMA, PROTONPASS, ANKI, SIOYEK, DAVINCI |
| ⌥ ⇧ 1 … 0 | Move the window to that workspace |
| ⌥ K | Go to ANKI |
| ⌥ Tab | Go to the last workspace |
| ⌥ ⇧ C | Move the window to AGENTHARNESS |
| ⌥ ⇧ S | Move the window to MUSIC |
| ⌥ ⇧ Y | Move the window to RAYCASTAI |

## AeroSpace: windows and layout

| Key | Action |
| --- | --- |
| ⌥ J / ⌥ ↑ | Focus down / up |
| ⌥ ⇧ H J K L | Move the window left, down, up, right |
| ⌥ ⌃ H J K L | Join with the window left, down, up, right |
| ⌥ ⌘ H / L | Make the window narrower / wider |
| ⌥ ⌘ J / K | Make the window taller / shorter |
| ⌥ / | Tiles layout, change the orientation |
| ⌥ , | Tiles layout, horizontal |
| ⌥ Space | Change between floating and tiling |
| ⌥ ` | Flatten the workspace tree |
| ⌥ = | Make the window sizes equal |

## AeroSpace: monitors

| Key | Action |
| --- | --- |
| ⌥ ← / → | Focus the monitor on the left / right |
| ⌥ ⇧ ← / → | Move the window to the monitor on the left / right |
| ⌥ ⇧ M | Move the workspace to the next monitor |

## AeroSpace: service mode (⌥ ;)

Push ⌥ ; then one of these keys. Each key goes back to the main mode.

| Key | Action |
| --- | --- |
| Esc | Reload the config |
| R | Flatten the workspace tree |
| B | Make the window sizes equal |
| F | Change between floating and tiling |
| Backspace | Close all windows but the current one |
| H / L | Focus the monitor on the left / right |
| ⇧ H / ⇧ L | Move the window to the monitor on the left / right |
| M | Move the workspace to the next monitor |

File: `aerospace/aerospace.toml`

## Hammerspoon

| Key | Action |
| --- | --- |
| ⌥ V | Type the clipboard text as keystrokes |

File: `~/.hammerspoon/init.lua`.
The ⌥ D definition popup (`hammerspoon/define.lua`) is not loaded.

## Raycast

| Key | Action |
| --- | --- |
| ⌘ Space | Open Raycast |

Raycast keeps the keys for each command in an encrypted database.
To see or change them, open Raycast Settings > Extensions.

## macOS

| Key | Action |
| --- | --- |
| ⌘ ; | Select the next input source |
| ⌃ ← / → | Go to the Space on the left / right |

Spotlight (⌘ Space) is off.
