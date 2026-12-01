# dotfiles

Sets up a Mac for development with one command:

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/StevenMetz/dotfiles/main/install.sh)"
```

To pass options, add `--` first, e.g. `... install.sh)" -- --dry-run`:

| Option | Effect |
| --- | --- |
| `--dry-run` | Print what would happen, change nothing |
| `--minimal` | Command-line tools and shell only |
| `--no-personal` | Skip personal apps |

It is safe to re-run. Files it replaces are moved to `~/.dotfiles-backup/`.
It asks for your Mac password, your git name and email, and (optionally) a signing key.

## Changing things

| To change | Edit |
| --- | --- |
| Command-line tools | `Brewfile` |
| Apps | `Brewfile.dev`, `Brewfile.personal` |
| Language versions | `mise/global.toml` |
| Shell | `zsh/` |
| Editor extensions | `vscode/extensions.txt`, `cursor/extensions.txt` |

Most configs are symlinked, so edits on one machine show up in `git diff` here.
This repo is public: review the diff before pushing. Private settings go in
`~/.zshrc.local`. `~/.gitconfig` and `~/.claude/settings.json` stay local.
