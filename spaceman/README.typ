= bloodcirculation and Spaceman

bloodcirculation starts at login and reads `~/Library/Application Support/bloodcirculation/config.toml`. Spaceman keeps its own copy here. Both managers bind ⌘ ⇧ M, ⌥ ⇧ M and Hyper M directly to `move-workspace next`. The focused workspace moves to the other monitor and keeps its number.

Use `switch-wm status` to check the running manager. For a temporary fallback, run `switch-wm spaceman`. Returning with `switch-wm blood` imports Spaceman’s settings again and backs up a different bloodcirculation file. The script lives in `~/bloodcirculation/scripts/switch-wm`. It leaves login items alone.

Raymarch still offers `spaceman:workspace_to_next_display` and `spaceman:return_apps_home` by name. Both scripts follow the active manager. The second returns routed apps to their assigned workspaces. See `KEYS.typ` for shortcuts.

To return to AeroSpace, switch to Spaceman first, then run `~/.config/scripts/return-to-aerospace.sh` in Terminal. Keep both managers’ application support directories for window recovery. AeroSpace’s configuration remains in `~/.config/aerospace/`.

For fallback, Spaceman accepts numeric or single-letter workspace names. Rules route new windows; existing windows may need manual placement. Its first-match rule model cannot combine forced tiling and routing, so Isocast and Rex may float.

AeroSpace does not start at login. Use one window manager at a time. Before you switch back, run `aerospace enable off` and quit AeroSpace.
