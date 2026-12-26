= Spaceman

Run `switch-wm blood` to try bloodcirculation with a copy of the current Spaceman configuration. Use `switch-wm spaceman` to return or `switch-wm status` to check both apps. The script lives in `~/bloodcirculation/scripts/switch-wm`. Login items stay unchanged. Both Raymarch actions below keep their Spaceman names and follow the manager that is tiling.

Run `~/.config/scripts/return-to-aerospace.sh` in Terminal to pause Spaceman, restore its windows, and enable AeroSpace. Keep Spaceman's application support directory: it contains window recovery state. AeroSpace's configuration remains in `~/.config/aerospace/`.

App routing is configured in `config.toml`. Spaceman accepts numeric or single-letter workspace names. Rules route new windows; existing windows may need manual placement. Its first-match rule model cannot combine forced tiling and routing, so Isocast and Rex may float. Raymarch handles app launch shortcuts and ⌥ ⇧ M (`spaceman:workspace_to_next_display`), which moves the focused workspace to the next monitor. Workspace numbers stay the same, so ⌥ 1–0 still works. The Raymarch command `spaceman:return_apps_home` moves every app with a route rule back to its workspace. See `KEYS.typ` for the current shortcuts.

AeroSpace does not start at login. Do not run both: they fight over windows, which then blink. Before you go back to Spaceman, run `aerospace enable off` and quit AeroSpace.
