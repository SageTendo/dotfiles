# .bash_profile

# Get the aliases and functions
if [ -f ~/.bashrc ]; then
    . ~/.bashrc
fi

# User specific environment and startup programs

# Added by Toolbox App
export PATH="$PATH:$HOME/.local/share/JetBrains/Toolbox/scripts"


export PATH=$PATH:$HOME/.spicetify
export PATH=$PATH:$HOME/go/bin

# Created by `pipx` on 2024-12-29 12:39:33
export PATH="$PATH:$HOME/.local/bin"
[ -f "$HOME/.cargo/env" ] && . "$HOME/.cargo/env"
export PATH="~/development/flutter/bin:$PATH"
