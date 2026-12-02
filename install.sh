#!/usr/bin/env bash
# Set up a machine (or a new user account) from this repo. Safe to re-run.
#
#   ./install.sh                 everything that applies to this machine
#   ./install.sh --only links    just symlink the dotfiles
#
# Steps: links, tools, vscode, gnome, claude
# Before changing anything, originals go to ~/.dotfiles-backup/<timestamp>/:
#   replaced files are moved there, and GNOME settings are snapshotted to dconf-full.ini.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
PACKAGES=(bash git vim starship ghostty vscode)

STEPS=(links tools vscode gnome claude)
if [[ "${1:-}" == "--only" && -n "${2:-}" ]]; then
    IFS=, read -r -a STEPS <<<"$2"
elif [[ -n "${1:-}" ]]; then
    sed -n '2,9p' "$0"; exit 1
fi
want() { [[ " ${STEPS[*]} " == *" $1 "* ]]; }

info() { printf '\n\033[1;35m==> %s\033[0m\n' "$*"; }
have() { command -v "$1" >/dev/null 2>&1; }

pkg_install() {
    if have dnf; then sudo dnf install -y "$@"
    elif have apt-get; then sudo apt-get install -y "$@"
    elif have pacman; then sudo pacman -S --needed --noconfirm "$@"
    else echo "Install manually: $*"; return 1
    fi
}

# --------------------------------------------------------------------------- links
link_dotfiles() {
    info "Linking dotfiles with stow"
    have stow || pkg_install stow

    local pkg rel target
    for pkg in "${PACKAGES[@]}"; do
        # Move aside anything stow would conflict with (real files or foreign symlinks).
        while IFS= read -r -d '' rel; do
            rel=${rel#"$DOTFILES/stow/$pkg/"}
            target="$HOME/$rel"
            if [[ -L "$target" && "$(readlink -f "$target")" == "$DOTFILES/stow/$pkg/$rel" ]]; then
                continue
            fi
            if [[ -e "$target" || -L "$target" ]]; then
                mkdir -p "$BACKUP/$(dirname "$rel")"
                mv "$target" "$BACKUP/$rel"
                echo "  backed up ~/$rel"
            fi
        done < <(find "$DOTFILES/stow/$pkg" -type f -print0)

        stow --no-folding --restow -d "$DOTFILES/stow" -t "$HOME" "$pkg"
        echo "✓ $pkg"
    done
    if [[ -d "$BACKUP" ]]; then echo "Originals saved in $BACKUP"; fi

    [[ -f "$HOME/.gitconfig.local" ]] || cat <<'EOF'

  ℹ git identity comes from the tracked .gitconfig. A different user should create
    ~/.gitconfig.local with their own [user] name/email (it overrides the tracked one).
EOF
}

# --------------------------------------------------------------------------- tools
install_tools() {
    info "Shell & editor tooling"

    if ! have starship; then
        mkdir -p "$HOME/.local/bin"
        curl -fsSL https://starship.rs/install.sh | sh -s -- -y -b "$HOME/.local/bin"
    fi
    echo "✓ starship"

    if have vim; then
        vim -es -u "$HOME/.vimrc" -i NONE -c 'PlugInstall --sync' -c 'qa' || true
        echo "✓ vim plugins"
    fi

    if ! fc-list : family 2>/dev/null | grep -i 'Hack Nerd Font' >/dev/null; then
        echo "  ℹ Ghostty/Ptyxis use 'Hack Nerd Font Mono' and GNOME uses 'JetBrains Mono' — install them:"
        echo "    https://www.nerdfonts.com/font-downloads  (Hack)   ·   dnf install jetbrains-mono-fonts"
    fi
}

# --------------------------------------------------------------------------- vscode
install_vscode() {
    have code || { echo "VS Code not installed, skipping extensions"; return; }
    info "VS Code extensions"
    local installed ext
    installed=$(code --list-extensions | tr '[:upper:]' '[:lower:]')
    while read -r ext; do
        [[ -z "$ext" ]] && continue
        grep -qx "${ext,,}" <<<"$installed" && continue
        code --install-extension "$ext" --force >/dev/null && echo "  + $ext" || echo "  ✗ $ext"
    done <"$DOTFILES/vscode/extensions.txt"
    echo "✓ extensions in sync"
}

# --------------------------------------------------------------------------- gnome
install_gnome() {
    if [[ "${XDG_CURRENT_DESKTOP:-}" != *GNOME* ]] || ! have dconf; then
        echo "Not a GNOME session, skipping GNOME setup"; return
    fi
    # dconf READS follow $HOME but WRITES go to the logged-in user's real database, so with
    # an overridden HOME a read-modify-write (e.g. enabled-extensions) would clobber real data.
    if [[ "$HOME" != "$(getent passwd "$(id -un)" | cut -d: -f6)" ]]; then
        echo "⚠ HOME is overridden ($HOME); skipping GNOME step to protect the real dconf database"
        return
    fi

    # Snapshot ALL current GNOME settings before changing any. Stays local (may contain
    # device IDs etc.), readable only by you. Exact restore:
    #   dconf reset -f / && dconf load / < ~/.dotfiles-backup/<timestamp>/dconf-full.ini
    mkdir -p "$BACKUP"
    (umask 077; dconf dump / >"$BACKUP/dconf-full.ini")
    echo "  GNOME settings snapshot: $BACKUP/dconf-full.ini"
    info "GNOME extensions"
    local uuid shell_ver tmp
    shell_ver=$(gnome-shell --version | grep -oE '[0-9]+' | head -1)
    tmp=$(mktemp -d)
    while read -r uuid; do
        [[ -z "$uuid" ]] && continue
        if ! gnome-extensions info "$uuid" >/dev/null 2>&1; then
            # Download the build matching this GNOME version from extensions.gnome.org
            if curl -fsSL -o "$tmp/ext.zip" \
                "https://extensions.gnome.org/download-extension/${uuid}.shell-extension.zip?shell_version=${shell_ver}" &&
                gnome-extensions install --force "$tmp/ext.zip" 2>/dev/null; then
                echo "  + $uuid"
            else
                echo "  ✗ $uuid — no build for GNOME $shell_ver on extensions.gnome.org"
                continue
            fi
        fi
        # Enabling via dconf works even before the shell has loaded a freshly installed extension
        python3 -I - "$uuid" <<'PY'
import ast, subprocess, sys
key = "/org/gnome/shell/enabled-extensions"
cur = subprocess.run(["dconf", "read", key], capture_output=True, text=True).stdout.strip()
lst = ast.literal_eval(cur) if cur and not cur.startswith("@") else []
if sys.argv[1] not in lst:
    subprocess.run(["dconf", "write", key, repr(lst + [sys.argv[1]])], check=True)
PY
    done <"$DOTFILES/gnome/extensions.txt"
    rm -rf "$tmp"
    echo "✓ extensions"

    info "GNOME settings & keyboard shortcuts"
    local dir file _ f
    while read -r dir file _; do
        [[ -z "$dir" || "$dir" == \#* ]] && continue
        f="$DOTFILES/gnome/dconf/$file"
        if [[ -f "$f" ]]; then
            sed "s#@HOME@#${HOME}#g" "$f" | dconf load "$dir"
            echo "✓ $file"
        fi
    done <"$DOTFILES/gnome/dconf-paths.txt"
    dconf load /org/gnome/shell/ <"$DOTFILES/gnome/dconf/shell.ini"
    echo "✓ shell.ini"
    sed "s#@HOME@#${HOME}#g" "$DOTFILES/gnome/dconf/extensions.ini" | dconf load /org/gnome/shell/extensions/
    echo "✓ extensions.ini"

    local list src dst
    for list in xdg-terminals.list GNOME-xdg-terminals.list; do
        src="$DOTFILES/gnome/default-terminal/$list"; dst="$HOME/.config/$list"
        [[ -f "$src" ]] || continue
        if [[ -f "$dst" ]] && cmp -s "$src" "$dst"; then continue; fi
        if [[ -e "$dst" ]]; then
            mkdir -p "$BACKUP/.config"; cp -P "$dst" "$BACKUP/.config/$list"
        fi
        rm -f "$dst"; cp "$src" "$dst"
        echo "✓ default terminal: $(head -1 "$src")"
    done

    echo "  ℹ Log out and back in for every extension/setting to take effect."
}

# --------------------------------------------------------------------------- claude
install_claude() {
    local dir="$DOTFILES/claude"
    info "Claude Code"

    # Merge, don't overwrite: repo values win, keys Claude Code added on this machine
    # (e.g. extraKnownMarketplaces) are kept.
    mkdir -p "$HOME/.claude"
    local target="$HOME/.claude/settings.json" merged
    merged=$(sed "s#@HOME@#${HOME}#g" "$dir/settings.json" | python3 -I -c '
import json, os, sys
repo = json.load(sys.stdin)
path = sys.argv[1]
cur = json.load(open(path)) if os.path.exists(path) else {}
def merge(a, b):
    out = dict(a)
    for k, v in b.items():
        out[k] = merge(a[k], v) if isinstance(v, dict) and isinstance(a.get(k), dict) else v
    return out
m = merge(cur, repo)
print("" if m == cur else json.dumps(m, indent=2))
' "$target")
    if [[ -n "$merged" ]]; then
        if [[ -f "$target" ]]; then
            mkdir -p "$BACKUP/.claude"
            cp "$target" "$BACKUP/.claude/settings.json"
            echo "  backed up ~/.claude/settings.json"
        fi
        printf '%s\n' "$merged" >"$target"
    fi
    echo "✓ settings.json"

    if ! have claude; then
        echo "  Claude Code CLI not installed — skipping plugins & MCP servers"
        echo "  (install: https://docs.claude.com/en/docs/claude-code), then: ./install.sh --only claude"
        return
    fi

    local mname msrc
    while IFS=$'\t' read -r mname msrc; do
        [[ -z "$mname" ]] && continue
        if claude plugin marketplace list 2>/dev/null | grep -F "$mname" >/dev/null; then
            claude plugin marketplace update "$mname" >/dev/null 2>&1 || true
        else
            claude plugin marketplace add "$msrc" >/dev/null && echo "  + marketplace $mname" || echo "  ✗ marketplace $mname"
        fi
    done <"$dir/marketplaces.txt"

    local plugin
    while read -r plugin; do
        [[ -z "$plugin" ]] && continue
        if claude plugin list 2>/dev/null | grep -F "${plugin%@*}" >/dev/null; then continue; fi
        claude plugin install "$plugin" >/dev/null && echo "  + $plugin" || echo "  ✗ $plugin"
    done <"$dir/plugins.txt"
    echo "✓ plugins"

    local name json
    while IFS=$'\t' read -r name json; do
        [[ -z "$name" ]] && continue
        if claude mcp get "$name" >/dev/null 2>&1; then continue; fi
        claude mcp add-json -s user "$name" "$json" >/dev/null && echo "  + MCP $name" || echo "  ✗ MCP $name"
        if [[ "$json" == *@SET_ME@* ]]; then
            echo "    ⚠ $name has @SET_ME@ placeholders — fill them in ~/.claude.json"
        fi
    done < <(sed "s#@HOME@#${HOME}#g" "$dir/mcp-servers.json" |
        python3 -I -c 'import json,sys; [print(f"{k}\t{json.dumps(v)}") for k,v in json.load(sys.stdin).items()]')
    echo "✓ MCP servers"
}

want links && link_dotfiles
want tools && install_tools
want vscode && install_vscode
want gnome && install_gnome
want claude && install_claude

info "Done 🎉  Open a new terminal to load the shell config."
