# Interactive zsh, kept minimal: zsh builtins only, no tools. Environment
# variables come from the parent login bash (docs/shell.md).

# WSLg auto-sets WAYLAND_DISPLAY, but the socket is inaccessible in terminal sessions.
[[ -n $WSL_DISTRO_NAME ]] && unset WAYLAND_DISPLAY

# The XDG fallbacks cover a zsh whose parent never read bash_profile.
zsh_state_dir=${XDG_STATE_HOME:-$HOME/.local/state}/zsh
zsh_cache_dir=${XDG_CACHE_HOME:-$HOME/.cache}/zsh
mkdir -p "$zsh_state_dir" "$zsh_cache_dir"

# ── History ──────────────────────────────────────────
HISTFILE=$zsh_state_dir/history
HISTSIZE=100000
SAVEHIST=10000
setopt hist_expire_dups_first
setopt hist_save_no_dups
setopt hist_find_no_dups
setopt hist_ignore_all_dups
setopt hist_ignore_space
setopt hist_reduce_blanks
setopt share_history

# ── options ──────────────────────────────────────────
setopt ignore_eof
setopt no_flow_control
setopt no_beep
setopt auto_cd
setopt auto_pushd
setopt pushd_ignore_dups
setopt list_rows_first
setopt numeric_glob_sort
setopt list_packed
setopt extended_glob
setopt long_list_jobs
setopt mark_dirs
setopt interactive_comments

# ── keybind ──────────────────────────────────────────
bindkey -e

# ── completion ───────────────────────────────────────
autoload -Uz compinit
compinit -d "$zsh_cache_dir/.zcompdump"

# ── aliases ──────────────────────────────────────────
alias du='du -h'
alias df='df -h'
alias ..='cd ..'
alias zs='exec zsh'
alias :q='exit'
alias ll='ls -lhF'
alias la='ls -lhAF'

unset zsh_state_dir zsh_cache_dir
