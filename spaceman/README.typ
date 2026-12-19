= Spaceman

Run `~/.config/scripts/return-to-aerospace.sh` in Terminal to pause Spaceman, restore its windows, and enable AeroSpace. Keep Spaceman's application support directory: it contains window recovery state. AeroSpace's configuration remains in `~/.config/aerospace/`.

App routing is configured in `config.toml`. Spaceman accepts numeric or single-letter workspace names. Rules route new windows; existing windows may need manual placement. Its first-match rule model cannot combine forced tiling and routing, so Isocast and Rex may float. Raymarch handles app launch shortcuts and ⌥ ⇧ M (`spaceman:workspace_to_next_display`), which moves the focused workspace to the next monitor. Workspace numbers stay the same, so ⌥ 1–0 still works. The Raymarch command `spaceman:return_apps_home` moves every app with a route rule back to its workspace. See `KEYS.typ` for the current shortcuts.

AeroSpace is configured to start at login; disable it before resuming Spaceman if it starts again. For another trial run `aerospace enable off` before opening Spaceman and resuming tiling.
