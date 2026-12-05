# Point zsh at the XDG config dir for .zshrc. Environment variables come from
# the parent login bash (docs/shell.md).
export ZDOTDIR="${XDG_CONFIG_HOME:-$HOME/.config}/zsh"
# Read by the global zshrc of Debian and Ubuntu, which otherwise runs its own
# compinit with the dump in $HOME ahead of .zshrc's.
skip_global_compinit=1
