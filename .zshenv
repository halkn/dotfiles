# Point zsh at the XDG config dir for .zshrc. Nothing else: environment variables
# come from the parent login bash (docs/shell.md).
export ZDOTDIR="${XDG_CONFIG_HOME:-$HOME/.config}/zsh"
