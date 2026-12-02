# dotfiles

My Fedora + GNOME setup: shell, editors, terminal, VS Code, Claude Code, and GNOME keyboard
shortcuts/settings/extensions. Works for any user (no hard-coded home paths).

## New machine / new user

```bash
git clone https://github.com/SageTendo/dotfiles.git ~/dotfiles
cd ~/dotfiles
./install.sh
```

Then log out and back in so GNOME picks up extensions and settings.

Run a subset with `--only`, e.g. `./install.sh --only links,vscode`.
Steps: `links` · `tools` · `vscode` · `gnome` · `claude`.

Before changing anything, the installer saves originals to `~/.dotfiles-backup/<timestamp>/`:
files it replaces are moved there, and all GNOME settings are snapshotted to `dconf-full.ini`
(local only). It's safe to re-run. To undo the GNOME changes exactly:

```bash
dconf reset -f / && dconf load / < ~/.dotfiles-backup/<timestamp>/dconf-full.ini
```

**Different person using it?** Create `~/.gitconfig.local` with your own `[user]` block, and put
machine-only shell bits (tokens, work aliases) in `~/.bashrc.local`. Neither is tracked.

## Saving changes from this machine

Files under `stow/` are symlinked into `$HOME`, so editing `~/.bashrc`, VS Code settings or
keybindings, etc. edits the repo directly. GNOME settings, extension lists and VS Code
extensions aren't plain files, so capture them with:

```bash
./backup.sh
git diff            # review
git commit -am "Update dotfiles" && git push
```

## What's in here

| Path | Goes to | Notes |
|---|---|---|
| `stow/bash` | `~/.bashrc`, `~/.bash_profile`, `~/.bash_aliases`, `~/.profile` | plain bash + starship prompt |
| `stow/git` | `~/.gitconfig` | includes `~/.gitconfig.local` |
| `stow/vim` | `~/.vimrc`, `~/.vim/autoload/plug.vim` | plugins installed by vim-plug |
| `stow/starship` | `~/.config/starship.toml` | |
| `stow/ghostty` | `~/.config/ghostty/` | needs Hack Nerd Font |
| `stow/vscode` | `~/.config/Code/User/{settings,keybindings}.json` | |
| `vscode/extensions.txt` | — | installed by `install.sh` |
| `claude/settings.json` | `~/.claude/settings.json` | **merged**, not symlinked (Claude Code rewrites it) |
| `claude/plugins.txt`, `marketplaces.txt` | — | plugins reinstalled via `claude plugin` |
| `claude/mcp-servers.json` | `~/.claude.json` | user-scope MCP servers, added via `claude mcp add-json` |
| `gnome/extensions.txt` | — | enabled GNOME Shell extensions |
| `gnome/dconf/*.ini` | dconf | shortcuts, desktop prefs, extension settings |
| `gnome/default-terminal/` | `~/.config/{,GNOME-}xdg-terminals.list` | default terminal (Ghostty); copied, not symlinked |
| `gnome/dconf-paths.txt` | — | **allowlist** of dconf dirs that get backed up |

GNOME capture is allowlist-only on purpose: wallpaper paths, GSConnect device IDs, Bluetooth
pairings, remote-desktop keys and shell history never leave the machine. To track another
setting, add its dconf dir to `gnome/dconf-paths.txt` and re-run `./backup.sh`
(find dirs with `dconf watch /` while changing the setting).

Claude Code capture never touches `.credentials.json`, `~/.claude.json` account data, history,
or `projects/` (transcripts & memory). MCP env vars/headers that look like secrets are stored as
`@SET_ME@`.

Personal paths in dconf dumps are stored as `@HOME@` and expanded on install.
