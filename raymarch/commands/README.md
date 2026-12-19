# Personal Raymarch commands

Use Lua 5.4 or newer and a Raymarch build with the `items` and `search` output modes.
Remove a top-level Lua file to drop that command.

## Media links

`piracy.lua` reads `lib/piracy.local.tsv`. This file is local to each machine and
ignored by Git. Each line holds a display title, a tab and an HTTP or HTTPS URL.
The launcher filters locally and opens the selected URL in the default browser.

## Tailscale servers

`tailscale-procs.lua` lists the web servers on all online Tailscale computers. Each row
shows the page title and the machine. Return opens the link and ⌘C copies it.
It reads `tailscale serve status` on this Mac and on the machines in its `ssh` table. On
every machine it also tries the common development ports in its `ports` table. A server on
a different port shows only if Tailscale Serve has it on this Mac or on an `ssh` machine.
Use the `names` table to correct a page title.

## Reverse dictionary

`reverse_dictionary.lua` passes a description to the helper in `lib/reverse`.
The first search compiles it using the Xcode command line tools. The helper uses
the macOS dictionary, Accelerate, and a local OpenAI-compatible embeddings server.
See `WordIndexer.Settings` for the endpoint, model, vector width and word list.

The helper reuses the existing `~/Library/Caches/dev.raymarch.Raymarch/words.index`.
A missing or incompatible index is rebuilt on demand, which can take several minutes.
To test without opening the launcher, run this from the commands folder.

```sh
RAYMARCH_QUERY='fear of small spaces' sh lib/reverse/run.sh
```

The output is a JSON array with titles, part-of-speech labels and definitions.

## Apple logo

Run `macos:proled:backlogo` on a MacBook Pro with a PROLED XDR display.
Approve the macOS administrator prompt to switch between off and automatic
illumination for all accounts. [Apple describes the setting here](https://support.apple.com/en-us/149248).

To skip the prompt, run `sh ~/.config/raymarch/commands/lib/allow-backlogo.sh`
once in Terminal as your normal account. This lets any process running as you
read, disable or restore logo illumination without a password. To restore
the prompt, run `sudo rm /private/etc/sudoers.d/raymarch-backlogo`.
