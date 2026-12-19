= Spaceman

Run `~/.config/scripts/return-to-aerospace.sh` in Terminal to pause Spaceman, restore its windows, and enable AeroSpace. Keep Spaceman's application support directory: it contains window recovery state. AeroSpace's configuration remains in `~/.config/aerospace/`.

App routing is configured in `config.toml`. Spaceman accepts numeric or single-letter workspace names. Rules route new windows; existing windows may need manual placement. Its first-match rule model cannot combine forced tiling and routing, so Isocast and Rex may float. Raymarch handles app launch shortcuts and ⌥ ⇧ M, which moves the focused window to the next monitor: Spaceman has no such binding, so `scripts/spaceman-window-to-next-display.sh` moves it to the visible workspace of the next display. See `KEYS.typ` for the current shortcuts.

AeroSpace is configured to start at login; disable it before resuming Spaceman if it starts again. For another trial run `aerospace enable off` before opening Spaceman and resuming tiling.
