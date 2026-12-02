#!/usr/bin/env bash
# Capture the current machine's state into this repo.
#
# Files managed by stow (bash, git, vim, starship, ghostty, VS Code settings/keybindings)
# are symlinks into the repo, so edits to them are already tracked — nothing to copy.
# This script refreshes the things that live outside plain files:
#   - GNOME settings & keyboard shortcuts (dconf allowlist in gnome/dconf-paths.txt)
#   - GNOME extension list + settings of enabled extensions
#   - VS Code extension list
#   - Claude Code settings, plugin list, user MCP servers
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

    # Default terminal for "Open in Terminal" etc. (xdg-terminal-exec spec). Copied, not
    # symlinked: terminals and GNOME Settings rewrite these files when you change the default.
    mkdir -p "$GNOME/default-terminal"
    local list
    for list in xdg-terminals.list GNOME-xdg-terminals.list; do
        if [[ -f "$HOME/.config/$list" ]]; then
            cp "$HOME/.config/$list" "$GNOME/default-terminal/$list"
            echo "✓ ~/.config/$list → gnome/default-terminal/$list"
        fi
    done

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

    # Enabled (dconf) ∩ installed on disk. Unlike `gnome-extensions list --enabled`, this also
    # catches extensions installed this session that the shell only loads after re-login.
    python3 -I - "$HOME" >"$GNOME/extensions.txt" <<'PY'
import ast, json, os, subprocess, sys
def read(key):
    v = subprocess.run(["dconf", "read", f"/org/gnome/shell/{key}"], capture_output=True, text=True).stdout.strip()
    return ast.literal_eval(v) if v and not v.startswith("@") else []
disabled = set(read("disabled-extensions"))  # GNOME: disabled wins over enabled
enabled = [u for u in read("enabled-extensions") if u not in disabled]
dirs = [os.path.join(sys.argv[1], ".local/share/gnome-shell/extensions"),
        "/usr/local/share/gnome-shell/extensions", "/usr/share/gnome-shell/extensions"]
shell_major = subprocess.run(["gnome-shell", "--version"], capture_output=True, text=True).stdout.split()[-1].split(".")[0]
for uuid in enabled:
    meta = next((os.path.join(d, uuid, "metadata.json") for d in dirs
                 if os.path.isfile(os.path.join(d, uuid, "metadata.json"))), None)
    if not meta:
        continue
    # Skip extensions that don't support this GNOME version (shell shows them as OUT OF DATE)
    versions = [str(v).split(".")[0] for v in json.load(open(meta)).get("shell-version", [])]
    if versions and shell_major not in versions:
        print(f"skipping {uuid}: supports GNOME {versions}, running {shell_major}", file=sys.stderr)
        continue
    print(uuid)
PY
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

# --------------------------------------------------------------------------- Claude Code
# Copied (not symlinked): Claude Code rewrites settings.json itself and may replace a symlink.
# Never touched: .credentials.json, ~/.claude.json (account), history, projects/ (transcripts, memory).
backup_claude() {
    local dir="$DOTFILES/claude"
    if [[ ! -d "$HOME/.claude" ]]; then echo "⚠ ~/.claude not found, skipping Claude Code"; return; fi
    mkdir -p "$dir"

    if [[ -f "$HOME/.claude/settings.json" ]]; then
        scrub_home <"$HOME/.claude/settings.json" >"$dir/settings.json"
        echo "✓ ~/.claude/settings.json → claude/settings.json"
    fi

    python3 -I - "$HOME" "$dir" <<'PY'
import json, os, re, sys
home, out = sys.argv[1], sys.argv[2]
secretish = re.compile(r"key|token|secret|pass|auth|cookie|credential", re.I)

def scrub(v):
    return json.loads(json.dumps(v).replace(home, "@HOME@"))

# Plugins: just the IDs; install.sh reinstalls them from their marketplaces.
plugins = {}
p = os.path.join(home, ".claude/plugins/installed_plugins.json")
if os.path.exists(p):
    plugins = json.load(open(p)).get("plugins", {})
with open(os.path.join(out, "plugins.txt"), "w") as f:
    f.writelines(f"{pid}\n" for pid in sorted(plugins))
print(f"✓ {len(plugins)} plugins → claude/plugins.txt")

# Marketplaces the plugins come from (GitHub repos / git URLs; local paths aren't portable).
known = {}
p = os.path.join(home, ".claude/plugins/known_marketplaces.json")
if os.path.exists(p):
    known = json.load(open(p))
with open(os.path.join(out, "marketplaces.txt"), "w") as f:
    for name, m in sorted(known.items()):
        src = m.get("source", {})
        ref = src.get("repo") or src.get("url")
        if ref:
            f.write(f"{name}\t{ref}\n")
print(f"✓ plugin marketplaces → claude/marketplaces.txt")

# User-scope MCP servers from ~/.claude.json (the rest of that file is account data).
servers = {}
p = os.path.join(home, ".claude.json")
if os.path.exists(p):
    servers = json.load(open(p)).get("mcpServers", {})
for name, cfg in servers.items():
    for field in ("env", "headers"):
        for k in list(cfg.get(field, {})):
            if secretish.search(k):
                cfg[field][k] = "@SET_ME@"
                print(f"  ⚠ {name}.{field}.{k} looks secret — stored as @SET_ME@")
with open(os.path.join(out, "mcp-servers.json"), "w") as f:
    json.dump(scrub(servers), f, indent=2)
    f.write("\n")
print(f"✓ {len(servers)} user MCP servers → claude/mcp-servers.json")
PY
}

backup_gnome
backup_vscode
backup_claude

echo
echo "Done. Review with: git -C \"$DOTFILES\" diff --stat"
