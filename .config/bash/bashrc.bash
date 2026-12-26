[[ $- == *i* ]] || return

# WSLg auto-sets WAYLAND_DISPLAY, but the socket is inaccessible in terminal sessions.
[[ -n $WSL_DISTRO_NAME ]] && unset WAYLAND_DISPLAY

# The XDG fallbacks cover a non-login shell whose parent never read bash_profile.
# Appending keeps concurrent shells from overwriting each other's history.
HISTFILE=${XDG_STATE_HOME:-$HOME/.local/state}/bash/history
mkdir -p "${HISTFILE%/*}"
HISTSIZE=10000
HISTCONTROL=ignoreboth
shopt -s histappend

set -o ignoreeof
# autocd needs bash 4+; macOS /bin/bash, still reachable as `bash`, lacks it.
shopt -s autocd 2>/dev/null
# Frees Ctrl-S from freezing the terminal; stty needs one to act on.
[[ -t 0 ]] && stty -ixon

alias du='du -h'
alias df='df -h'
alias ..='cd ..'
alias :q='exit'

# Ahead of the tools below, whose checks find mise-installed ones through it.
command -v mise >/dev/null && eval "$(mise activate bash)"

# The function that lets `rpo cd` change this shell's directory.
command -v rpo >/dev/null && eval "$(rpo init bash)"

# bash-completion reads completions/<command>.bash under this on the first Tab.
BASH_COMPLETION_USER_DIR=${XDG_CONFIG_HOME:-$HOME/.config}/bash
# Homebrew's, then apt's. The script itself skips bash < 4.2 and a second load.
# Homebrew's is read from opt/: mise's brew installer does not link a keg's etc/.
for _bc in /opt/homebrew/opt/bash-completion@2/etc/profile.d/bash_completion.sh /etc/profile.d/bash_completion.sh; do
  [[ -r $_bc ]] && source "$_bc" && break
done
unset _bc

if command -v fzf >/dev/null; then
  export FZF_DEFAULT_OPTS="
    --height 60%
    --layout=reverse
    --border
    --info=inline
    --preview-window=right:60%:wrap
    --bind ctrl-u:preview-half-page-up,ctrl-d:preview-half-page-down
    --bind ctrl-/:toggle-preview
  "
fi

if command -v eza >/dev/null; then
  alias ls='eza --icons --group-directories-first'
  alias ll='eza -l --icons --git --no-user --time-style=iso --group-directories-first'
  alias la='ll -a'
  alias ltr='ll --sort=modified'
  alias lst='ltr --reverse'
  alias tree='eza --tree --icons -I ".git" --group-directories-first'
fi

if command -v nvim >/dev/null; then
  # macOS man pipes into the pager even when its own stdout is not a terminal
  # (`man ls | rg`, agent shells), and nvim then waits for a UI that never comes.
  export MANPAGER='sh -c "if [ -t 1 ]; then exec nvim +Man!; else exec cat; fi"'
  alias v='nvim'
  alias vim=nvim
  alias vimdiff='nvim -d'
fi

if command -v starship >/dev/null; then
  export STARSHIP_CONFIG=${XDG_CONFIG_HOME:-$HOME/.config}/starship/starship.toml
  export STARSHIP_CACHE=${XDG_CACHE_HOME:-$HOME/.cache}/starship/cache
  eval "$(starship init bash)"
fi

# `type -t`, not `enable flyline`: a bare enable also loads a `flyline` file from `.`.
if ((BASH_VERSINFO[0] * 100 + BASH_VERSINFO[1] >= 404)) && [[ -t 0 && -t 1 ]] &&
  [[ -o emacs || -o vi ]] && [[ $(type -t flyline) != builtin ]]; then
  # mise's `latest` link, not `mise where`, which needs offline and trust workarounds.
  _flyline=("${MISE_INSTALLS_DIR:-${MISE_DATA_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/mise}/installs}"/github-hal-frgrd-flyline/latest/libflyline.*)
  if [[ -f ${_flyline[0]} ]] && enable -f "${_flyline[0]}" flyline; then
    # The default path is under ~/Library on macOS.
    flyline history --backend flyline \
      --jsonl-path "${XDG_STATE_HOME:-$HOME/.local/state}/flyline/history.jsonl"
    # readline's emacs keys. Ctrl+b is not remapped to Left, which at the start of the
    # line enters prompt directory selection.
    flyline key remap Ctrl+p Up
    flyline key remap Ctrl+n Down
    flyline key remap Ctrl+f Right
    flyline key bind Ctrl+b always=moveLeft
    flyline key bind Ctrl+h always=deleteLeft
    # nvim's terminal reads the CSI s / CSI u around these codes as DECSLRM, not
    # save / restore, and the prompt drifts.
    [[ -n ${NVIM-} ]] && flyline --send-shell-integration-codes none
  fi
  unset _flyline
fi

# fzf's key bindings and `**<Tab>` need readline.
if [[ $(type -t flyline) != builtin ]] && command -v fzf >/dev/null; then
  eval "$(fzf --bash)"
fi
