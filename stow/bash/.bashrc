# .bashrc — plain bash + starship (no framework)

# System defaults (Fedora: ls colours, `ll`, histappend, bash-completion for git/gh/ssh, …)
[ -f /etc/bashrc ] && . /etc/bashrc

[ -f ~/.bash_aliases ] && source ~/.bash_aliases

if [ $TILIX_ID ] || [ $VTE_VERSION ]; then
    [ -f /etc/profile.d/vte.sh ] && source /etc/profile.d/vte.sh
fi

# Everything below is for interactive shells only
case $- in
    *i*) ;;
    *) return;;
esac

command -v fastfetch >/dev/null && fastfetch

# History: unlimited, no duplicates, shared across terminals
# (oh-my-bash used to set these; without them bash truncates ~/.bash_history to 1000 lines)
HISTSIZE=-1
HISTFILESIZE=-1
HISTCONTROL=ignoreboth:erasedups
shopt -s histappend cmdhist

# ---------------------------------------------------------------- toolchains & PATH
[ -f "$HOME/.ghcup/env" ] && . "$HOME/.ghcup/env" # ghcup-env

export SDKMAN_DIR="$HOME/.sdkman"
[[ -s "$HOME/.sdkman/bin/sdkman-init.sh" ]] && source "$HOME/.sdkman/bin/sdkman-init.sh"

export PATH="$PATH:$HOME/.local/bin"
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
export PATH="~/development/flutter/bin:$PATH"

export ANDROID_HOME=~/Android/Sdk
export PATH=$ANDROID_HOME/emulator/:$PATH
export PATH=$ANDROID_HOME/platform-tools/:$PATH
export PATH=$ANDROID_HOME/cmdline-tools/latest/bin/:$PATH

alias dirb=~/dirb

# pnpm
export PNPM_HOME=$HOME/.local/share/pnpm
case ":$PATH:" in
    *":$PNPM_HOME:"*) ;;
    *) export PATH="$PNPM_HOME:$PATH" ;;
esac
# pnpm end

export PATH=$PATH:$HOME/.spicetify

# ---------------------------------------------------------------- prompt
# Starship (must stay at the end)
export PATH="$HOME/.local/bin:$PATH"
command -v starship >/dev/null && eval "$(starship init bash)"

# Machine-specific overrides (not tracked)
[ -f ~/.bashrc.local ] && source ~/.bashrc.local
