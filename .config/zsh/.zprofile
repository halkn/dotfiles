# Login zsh, after /etc/zprofile, whose path_helper has moved the /etc/paths
# entries ahead of .zshenv's (docs/shell.md). typeset -U keeps the first copy.
path=($dotfiles_path $path)
