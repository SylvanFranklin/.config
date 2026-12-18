= Spaceman trial

Run `~/.config/scripts/return-to-aerospace.sh` in Terminal to pause Spaceman, restore its windows, and enable AeroSpace. Keep Spaceman's application support directory: it contains window recovery state. AeroSpace's configuration remains in `~/.config/aerospace/`.

Workspaces 1–10 correspond to GHOSTTY, HELIUM, LOCATOR, VESKTOP, MSG, FIGMA, PROTONPASS, ANKI, SIOYEK, DAVINCI. Other assignments use F Finder, O OpenPencil, M Mail, U Music, Y Raycast AI, C AgentHarness, B Obsidian, X Xcode/Excel, R Rex, I Isocast, D DiffusionBee, S Safari, T Steam. Spaceman accepts only numeric or single-letter workspace names. Rules route new windows; existing windows may need manual placement. Its first-match rule model cannot combine forced tiling and routing, so Isocast and Rex may float. Launcher shortcuts, relative resizing, and service mode have no direct equivalent in this configuration.

AeroSpace is configured to start at login; disable it before resuming Spaceman if it starts again. For another trial run `aerospace enable off` before opening Spaceman and resuming tiling.
