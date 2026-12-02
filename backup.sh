#!/usr/bin/env bash
# Capture the current machine's state into this repo.
#
# Files managed by stow (bash, git, vim, starship, ghostty, VS Code settings/keybindings)
# are symlinks into the repo, so edits to them are already tracked — nothing to copy.
# This script refreshes the things that live outside plain files:
#   - GNOME settings & keyboard shortcuts (dconf allowlist in gnome/dconf-paths.txt)
#   - GNOME extension list + settings of enabled extensions
#   - VS Code extension list
#
# Afterwards: review `git diff`, then commit & push.
set -euo pipefail

DOTFILES="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GNOME="$DOTFILES/gnome"

# Personal paths become @HOME@ so restores work for any user.
scrub_home() { sed "s#${HOME}#@HOME@#g"; }

# Keep only the top-level [/] section of a dconf dump.
top_level_only() { awk '/^\[/{keep = ($0 == "[/]")} keep'; }

# --------------------------------------------------------------------------- GNOME
backup_gnome() {
    if ! command -v dconf >/dev/null; then
        echo "⚠ dconf not found, skipping GNOME"; return
    fi
    mkdir -p "$GNOME/dconf"
    rm -f "$GNOME"/dconf/*.ini

    local dir file mode dump
    while read -r dir file mode; do
        [[ -z "$dir" || "$dir" == \#* ]] && continue
        dump=$(dconf dump "$dir")
        [[ "$mode" == shallow ]] && dump=$(top_level_only <<<"$dump")
        if grep -q '=' <<<"$dump"; then
            scrub_home <<<"$dump" >"$GNOME/dconf/$file"
            echo "✓ $dir → gnome/dconf/$file"
        fi
    done <"$GNOME/dconf-paths.txt"

    # Dock / dash favourites
    {
        echo "[/]"
        echo "favorite-apps=$(dconf read /org/gnome/shell/favorite-apps)"
    } >"$GNOME/dconf/shell.ini"
    echo "✓ favourite apps → gnome/dconf/shell.ini"

    backup_gnome_extensions
}

# Prints the dconf dir holding an extension's settings, or nothing.
extension_settings_dir() {
    local uuid=$1 base dir="" schema
    for base in "$HOME/.local/share/gnome-shell/extensions" \
        /usr/local/share/gnome-shell/extensions /usr/share/gnome-shell/extensions; do
        [[ -d "$base/$uuid" ]] && { dir="$base/$uuid"; break; }
    done
    [[ -n "$dir" && -f "$dir/metadata.json" ]] || return 0

    schema=$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("settings-schema",""))' \
        "$dir/metadata.json")
    local xmls=("$dir"/schemas/*.gschema.xml /usr/share/glib-2.0/schemas/*.gschema.xml)
    if [[ -n "$schema" ]]; then
        grep -h -o "<schema[^>]*id=\"${schema}\"[^>]*>" "${xmls[@]}" 2>/dev/null
    else
        grep -h -o '<schema[^>]*>' "$dir"/schemas/*.gschema.xml 2>/dev/null
    fi | grep -o 'path="[^"]*"' | head -1 | cut -d'"' -f2
}

backup_gnome_extensions() {
    command -v gnome-extensions >/dev/null || { echo "⚠ gnome-extensions not found"; return; }

    gnome-extensions list --enabled >"$GNOME/extensions.txt"
    echo "✓ $(wc -l <"$GNOME/extensions.txt") enabled extensions → gnome/extensions.txt"

    # Settings of enabled extensions, re-rooted under /org/gnome/shell/extensions/ so the
    # whole file loads with a single `dconf load`.
    local root=/org/gnome/shell/extensions/ out="$GNOME/dconf/extensions.ini" uuid path rel
    : >"$out"
    while read -r uuid; do
        # Device IDs / pairing data — never publish.
        [[ "$uuid" == gsconnect@* ]] && continue
        path=$(extension_settings_dir "$uuid" || true)
        [[ -n "$path" ]] || continue
        if [[ "$path" != "$root"* ]]; then
            echo "  ↷ $uuid stores settings at $path (outside $root), skipped"; continue
        fi
        rel=${path#"$root"}; rel=${rel%/}
        dconf dump "$path" | awk -v p="$rel" '
            /^\[\/\]$/ { print "[" p "]"; next }
            /^\[/      { print "[" p "/" substr($0, 2); next }
            { print }' | scrub_home >>"$out"
    done <"$GNOME/extensions.txt"
    echo "✓ extension settings → gnome/dconf/extensions.ini"
}

# --------------------------------------------------------------------------- VS Code
backup_vscode() {
    if command -v code >/dev/null; then
        code --list-extensions >"$DOTFILES/vscode/extensions.txt"
        echo "✓ $(wc -l <"$DOTFILES/vscode/extensions.txt") VS Code extensions → vscode/extensions.txt"
    else
        echo "⚠ VS Code (code) not found, skipping"
    fi
}

backup_gnome
backup_vscode

echo
echo "Done. Review with: git -C \"$DOTFILES\" diff --stat"
