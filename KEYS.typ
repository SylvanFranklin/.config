// Global keys cheatsheet. Colors and font match ghostty/config.
// Build: typst compile KEYS.typ

#let bg = black
#let fg = rgb("#d3c6aa")
#let dim = rgb("#859289")
#let line = rgb("#343f44")
#let green = rgb("#a7c080")
#let yellow = rgb("#dbbc7f")
#let blue = rgb("#7fbbb3")
#let aqua = rgb("#83c092")

#set page(paper: "a4", flipped: true, fill: bg, margin: 1.2cm)
#set text(font: "Menlo", size: 7.5pt, fill: fg)
#set par(leading: 0.5em)

#let key(k) = pad(right: 1.2em, text(fill: yellow, k))

// One section: a title, an optional note, and rows of (key, action).
#let section(title, rows, note: none, file: none) = block(breakable: false, below: 1.4em)[
  #text(fill: green, weight: "bold", size: 9pt)[\# #title]
  #if note != none { v(-0.3em); text(fill: dim, note) }
  #table(
    columns: (auto, 1fr),
    stroke: (x, y) => (bottom: 0.4pt + line),
    inset: (x: 0pt, y: 0.45em),
    ..rows.map(((k, a)) => (key(k), a)).flatten(),
  )
  #if file != none { text(fill: dim, size: 6.5pt)[→ #file] }
]

#show: columns.with(3, gutter: 1cm)

#section("karabiner", (
  ("caps (tap)", "escape"),
  ("caps (hold)", "control"),
  ("⌃ [", "escape"),
  ("right ⌥", "F5"),
  ("right ⌘", "hyper"),
  ("letters", "colemak mod-dh layout"),
  ("⌃ N / ⌃ P", "blick: down / up arrow"),
  ("⌘ R", "render Blick edit to its project and show in Finder"),
), file: "karabiner/karabiner.json")

#section("aerospace · apps (when enabled)", (
  ("⌥ A", "herdr → GHOSTTY"),
  ("⌥ W", "helium → HELIUM"),
  ("⌥ E", "finder → FINDER"),
  ("⌥ L", "ghostty → TERMINAL"),
  ("⌥ F", "openpencil → OPENPENCIL"),
  ("⌥ G", "messages → MSG"),
  ("⌥ M", "mail → MAIL"),
  ("⌥ N", "anki → ANKI"),
  ("⌥ S", "music → MUSIC"),
  ("⌥ X", "xcode → X"),
  ("⌥ Y", "Leaflet → LEAFLET"),
  ("hyper F", "figma → FIGMA"),
  ("hyper O", "isocast → ISOCAST"),
  ("hyper V", "davinci resolve → DAVINCI"),
  ("hyper X", "excel → X"),
), note: "open or focus the app on its home workspace")

#section("aerospace · workspaces (when enabled)", (
  ("⌥ 1…0", "go to workspace"),
  ("⌥ ⇧ 1…0", "move window to workspace"),
  ("⌥ K", "go to ANKI"),
  ("⌥ tab", "go to last workspace"),
  ("⌥ ⇧ C", "move window → AGENTHARNESS"),
  ("⌥ ⇧ S", "move window → MUSIC"),
  ("⌥ ⇧ Y", "move window → RAYCASTAI"),
), note: "1 GHOSTTY 2 HELIUM 3 LOCATOR 4 VESKTOP 5 MSG\n6 FIGMA 7 PROTONPASS 8 ANKI 9 LEAFLET 0 DAVINCI")

#section("aerospace · windows (when enabled)", (
  ("⌥ J / ⌥ ↑", "focus down / up"),
  ("⌥ ⇧ HJKL", "move window"),
  ("⌥ ⌃ HJKL", "join with window"),
  ("⌥ ⌘ H / L", "narrower / wider"),
  ("⌥ ⌘ J / K", "taller / shorter"),
  ("⌥ /", "tiles, change orientation"),
  ("⌥ ,", "tiles, horizontal"),
  ("⌥ space", "floating ↔ tiling"),
  ("⌥ `", "flatten workspace tree"),
  ("⌥ =", "balance sizes"),
))

#section("aerospace · monitors (when enabled)", (
  ("⌥ ← / →", "focus monitor left / right"),
  ("⌥ ⇧ ← / →", "move window to monitor"),
  ("⌥ ⇧ M", "move workspace to next monitor"),
))

#section("aerospace · service (when enabled; ⌥ ;)", (
  ("esc", "reload config"),
  ("R", "flatten workspace tree"),
  ("B", "balance sizes"),
  ("F", "floating ↔ tiling"),
  ("backspace", "close all other windows"),
  ("H / L", "focus monitor left / right"),
  ("⇧ H / ⇧ L", "move window to monitor"),
  ("M", "move workspace to next monitor"),
), note: "each key goes back to main mode", file: "aerospace/aerospace.toml")

#section("hammerspoon", (
  ("⌥ V", "type clipboard as keystrokes"),
), note: "⌥ D define popup is not loaded", file: "~/.hammerspoon/init.lua")

#section("herdr, tern", (
  ("⌘ G", "herdr: lazyjj for jj, lazygit for git; tern: lazygit"),
  ("⌘ ⇧ G", "open github"),
  ("⌘ H", "open home space"),
  ("⌘ ⇧ N", "herdr: go to neovim in ~/funny"),
  ("⌘ J", "herdr: agent grid on / off"),
  ("⌘ E / ⌘ B", "herdr: new codex / claude in the grid or a tab"),
  ("⌘ 1–4", "herdr: go to tab or grid agent"),
  ("⌥ ⌘ arrows", "herdr: move between panes or grid agents"),
  ("⌘ L", "go to last space"),
  ("⌘ M", "hide tab"),
  ("⌘ P", "pi tab"),
), file: "herdr-app/keys.json, tern/settings.json")

#section("raymarch", (
  ("⌘ space", "open raymarch (also on the mini)"),
  ("⌥ B", "toggle keyboard shortcuts"),
  ("hyper C", "toggle caffeination"),
  ("⇧ ⌘ O", "toggle Bloodrop theater"),
  ("⇧ ⌘ E", "open Hemogram"),
  ("⌥ ⇧ O", "toggle octopus"),
  ("⌥ ⇧ W", "toggle whip"),
  ("⌥ ⇧ N", "turn off cursor effects"),
  ("⌥ A/W/E/L", "Herdr / Hemium / Finder / Ghostty"),
  ("⌥ F/G/M/N", "OpenPencil / Messages / Mail / Anki"),
  ("⌥ S/X/Y/R/V", "Spotify / Xcode / Leaflet / Rex / Blick"),
  ("⌥ T", "ChatGPT"),
  ("hyper F/O/D/X/T", "Figma / Isocast / Vesktop / Excel / Tailscale"),
), file: "raymarch/config.toml")

#section("raycast", (
  ("⌥ I", "ai chat"),
  ("⌥ return", "ai on selected text"),
  ("⌥ D", "define word"),
  ("⌥ U", "Lung Collapse → workspace U"),
  ("⌥ C", "screenshot to clipboard"),
  ("⌥ P", "pick color"),
  ("⌥ ⇧ P", "spotify play / pause"),
  ("⌥ ⇧ I", "search menu items"),
  ("⌥ ⇧ S", "sleep (aerospace takes it)"),
  ("⌃ ⌘ space", "emoji picker"),
  ("⇧ ⌘ H", "clipboard history"),
  ("⇧ ⌘ K", "keepassxc search"),
  ("⇧ ⌘ B", "helium bookmarks"),
  ("⇧ ⌘ F", "helium tabs"),
  ("hyper P", "open in sioyek"),
  ("hyper X", "excel (aerospace takes it)"),
  ("⌥ T", "chatgpt"),
  ("⌥ Z", "uvm brightspace"),
  ("hyper B", "uvm brightspace"),
  ("hyper D", "~/Downloads"),
  ("hyper M", "~/Movies"),
  ("hyper S", "StormySeas project"),
), note: "from the 2026-12-02 .rayconfig export")

#section("macos", (
  ("⌘ ;", "next input source"),
  ("⌃ ← / →", "space left / right"),
), note: "spotlight (⌘ space) is off")

= bloodcirculation

⌥ Y opens or focuses Leaflet on workspace 6. ⌥ 6 switches there. ⇧ ⌘ P finds a PDF in Raymarch and opens it in Leaflet. Escape in the reader returns to the PDF picker.

⌥ 1–0 switches workspaces and ⌥ ⇧ 1–0 moves windows. ⌃ ⌥ H/J/K/L focuses windows and ⌘ ⌥ ⇧ H/J/K/L moves them. ⌥ space toggles floating, ⌥ / changes split direction, ⌥ = balances, and ⌥ tab returns to the previous workspace. ⌘ ⇧ M, ⌥ ⇧ M and Hyper M move the focused workspace to the next monitor directly. ⌃ ⌥ ⇧ C moves a window to workspace C. Hyper Y moves it to Y. The Raymarch commands `spaceman:workspace_to_next_display` and `spaceman:return_apps_home` remain available by name.

Raymarch command shortcuts: ⌥ D/P/O/C opens dictionary, color picker, OCR, or area screenshot. Choose Brew Install or Brew Uninstall from ⌘ K. ⌥ ⇧ S/P/T/V/I/D runs sleep, Spotify playback, transcription history, paste last transcription, menu search, or last download.
