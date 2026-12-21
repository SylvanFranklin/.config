# Mac configuration

This repository holds the MacBook configuration for Herdr, Tern, Rex, Ghostty, Karabiner-Elements, and other tools. 

## Set up a new MacBook

1. Install the Xcode command line tools and [Homebrew](https://brew.sh/):

   ```sh
   xcode-select --install
   /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
   ```

   Follow the Homebrew installer's instructions to add `brew` to your shell.

2. Clone this repository to `~/.config`. If that directory already exists, move or back it up first. It can contain settings from other apps. Copy those settings back only after you review them.

   ```sh
   git clone https://github.com/SylvanFranklin/.config.git ~/.config
   ```

3. Install the core tools, then install Herdr and Rex from their normal sources:

   ```sh
   brew bundle --file ~/.config/Brewfile
   ```

   The Brewfile includes Spaceman, AeroSpace, Ghostty, Helium, Karabiner-Elements, Raymarch, Tailscale, the Herdr CLI, Neovim, tmux, Yazi, and common shell tools. If Homebrew refuses the Raymarch tap, run `brew trust sylvanfranklin/raymarch` first. Install other apps when you need them.

   Spaceman is the default window manager. Open it, grant Accessibility access, and turn on Launch at Login. Its config is `spaceman/config.toml`. AeroSpace stays installed only as a fallback: keep it off (`aerospace enable off`). See `spaceman/README.typ`.

   Tern copies the Herdr app's look and keys. Install it from [stencil.so/tern](https://stencil.so/tern), then link its config:

   ```sh
   d="$HOME/Library/Application Support/Tern"
   mkdir -p "$d"
   ln -s ~/.config/tern/settings.json "$d/settings.json"
   ln -s ~/.config/tern/themes "$d/themes"
   /Applications/Tern.app/Contents/MacOS/tern plugin link ~/.config/tern/plugin
   ```

4. Set up the shell. Back up any existing `~/.zshrc` before you change it. Add this line to `~/.zshrc`:

   ```sh
   source "$HOME/.config/zsh/.zshrc"
   ```

   Restart the terminal. The shell config can also use pyenv and nvm if you install them.

5. Open Karabiner-Elements and grant the requested macOS permissions. The tracked `karabiner/karabiner.json` includes the selected Colemak Mod-DH ANSI rule. Check the active profile and test the keys. The mapping assumes an ANSI keyboard.

6. Apply the appearance settings:

   ```sh
   ~/.config/scripts/apply-macbook-defaults.sh
   ```

   This hides the Dock with a 1,000-second reveal delay, turns on Reduce Motion, hides the menu bar, selects Dark appearance, and keeps scroll bars visible. The script restarts the Dock and SystemUIServer.

7. Sign in to your apps and services. A clone only restores tracked files. It does not restore ignored files, credentials, SSH keys, app permissions, or uncommitted changes. Copy any required local Herdr, Rex, or other app data from a secure backup. Review the copied files before use.
