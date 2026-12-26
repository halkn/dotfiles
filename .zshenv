export ZDOTDIR="${XDG_CONFIG_HOME:-$HOME/.config}/zsh"
# Read by the global zshrc of Debian and Ubuntu, which otherwise runs its own
# compinit with the dump in $HOME ahead of .zshrc's.
skip_global_compinit=1
