# Mac configuration

This repository holds the MacBook configuration for Herdr, Rex, Ghostty, Karabiner-Elements, and other tools. It also has scripts for services on the Mac mini.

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

   The Brewfile includes Ghostty, Karabiner-Elements, Neovim, tmux, Yazi, and common shell tools. Install other apps when you need them.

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

7. Optional: build [dinky](https://github.com/mikker/Dinky) in `~/Dinky` (`IDENTITY="<codesign identity>" just install`) and add 16 desktops to the main display in Mission Control. `scripts/wm.sh toggle` (hyper W) switches between AeroSpace and dinky. `dinky/dinky.toml` is the port of `aerospace/aerospace.toml`.

8. Sign in to your apps and services. A clone only restores tracked files. It does not restore ignored files, credentials, SSH keys, app permissions, or uncommitted changes. Copy any required local Herdr, Rex, or other app data from a secure backup. Review the copied files before use.
