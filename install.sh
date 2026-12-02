#!/usr/bin/env bash
# Set up a machine (or a new user account) from this repo. Safe to re-run.
#
#   ./install.sh                 everything that applies to this machine
#   ./install.sh --only links    just symlink the dotfiles
#
# Steps: links, tools, vscode, gnome
# Any file that would be replaced is moved to ~/.dotfiles-backup/<timestamp>/ first.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BACKUP="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"
PACKAGES=(bash git vim starship ghostty vscode)

STEPS=(links tools vscode gnome)
if [[ "${1:-}" == "--only" && -n "${2:-}" ]]; then
    IFS=, read -r -a STEPS <<<"$2"
elif [[ -n "${1:-}" ]]; then
    sed -n '2,8p' "$0"; exit 1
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

    if [[ ! -d "$HOME/.oh-my-bash" ]]; then
        # Clone instead of the official installer, which would overwrite ~/.bashrc.
        git clone --depth 1 https://github.com/ohmybash/oh-my-bash.git "$HOME/.oh-my-bash"
    fi
    echo "✓ oh-my-bash"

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
    info "GNOME extensions"
    local uuid
    while read -r uuid; do
        [[ -z "$uuid" ]] && continue
        if ! gnome-extensions info "$uuid" >/dev/null 2>&1; then
            echo "  installing $uuid (confirm the dialog)…"
            gdbus call --session --dest org.gnome.Shell.Extensions \
                --object-path /org/gnome/Shell/Extensions \
                --method org.gnome.Shell.Extensions.InstallRemoteExtension "$uuid" >/dev/null ||
                echo "  ✗ could not install $uuid (not available for this GNOME version?)"
        fi
        gnome-extensions enable "$uuid" 2>/dev/null || true
    done <"$DOTFILES/gnome/extensions.txt"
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

    echo "  ℹ Log out and back in for every extension/setting to take effect."
}

want links && link_dotfiles
want tools && install_tools
want vscode && install_vscode
want gnome && install_gnome

info "Done 🎉  Open a new terminal to load the shell config."
