# Repository instructions

When you change a global hotkey, update KEYS.typ.

On a new clone, set the herdr zoom filter (`.gitattributes`):
`git config filter.herdr-zoom.clean "jq 'del(.zoom)'"; git config filter.herdr-zoom.smudge cat`

## Clean tree

- Before you stop, `git status --short` must be empty.
- Commit all changes, also changes you did not make (app-written settings, manual edits). Use one commit for each topic.
- After each commit, run `git push`.
- If an app writes a file again and again, add the file to `.gitignore` and run `git rm --cached`. Do not commit it.
