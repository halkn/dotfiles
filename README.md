# dotfiles

My personal dotfiles for macOS and WSL Ubuntu: bash, Neovim, Claude Code, and
the CLI tooling around them, set up by [mise](https://mise.jdx.dev/):
`mise.workstation.toml` declares the machine, `mise.toml` the tools for working on
this repository, and `.config/mise/config.toml` the tools used everywhere.

## Layout

| Path | Holds | Linked to |
| --- | --- | --- |
| `.config/` | Config for bash, a minimal zsh, git, Neovim, mise, herdr and other tools | `~/.config/*`; bash's two files also at `~/.bash_profile`, `~/.bashrc` |
| `.zshenv` | Points zsh at `.config/zsh` | `~/.zshenv` |
| `claude/` | Claude Code user settings, hooks and global instructions | `~/.claude/*` |
| `.claude/` | Claude Code settings for working on this repository | — |
| `mise.workstation.toml` | Links, OS packages, login shell and Claude Code; `.miserc.toml` selects it by default | — |
| `mise.toml`, `mise-tasks/` | This repository's own tools, and the tasks below | — |
| `pyproject.toml`, `uv.lock`, `tools.json` | The pinned tools for the checks | — |
| `scripts/` | Format (`scripts/fmt`) and check (`scripts/check`) this repository; CI runs all of them | — |
| `test/` | Tests for the Claude Code hooks, the git `pre-push` hook and the lint rules | — |
| `docs/` | [Design notes](docs/README.md) for changing this repository | — |
| `.github/` | CI, Dependabot and the pull request template | — |

## Setup

1. On WSL Ubuntu, make sure `git` and `curl` are installed. On macOS, accept
   the Xcode Command Line Tools install if the first `git` asks for it.

   ```sh
   sudo apt-get update && sudo apt-get install -y git curl
   ```

1. Install mise, then clone the dotfiles and bootstrap the machine from them.
   All repositories live under `~/repos` as `<host>/<path>`. It may prompt for
   sudo and for your password when changing the login shell.

   ```sh
   curl https://mise.run | sh
   export PATH="$HOME/.local/bin:$PATH"
   mise bootstrap --yes --update \
     --from https://github.com/halkn/dotfiles.git \
     --from-dir "$HOME/repos/github.com/halkn/dotfiles"
   mise trust "$HOME/repos/github.com/halkn/dotfiles/mise.toml"
   ```

   If a target like `~/.config/git` or Ubuntu's stock `~/.bashrc` already exists
   as a real file or directory, it stops and lists them. Add
   `--force-dotfiles` to link over them; the originals move to
   `~/.local/state/mise/dotfiles-backups/`. Check them for credentials and
   delete them or move them out: Claude Code is denied from reading that
   directory, but other programs are not.

   Until `gh auth login` below, mise calls the GitHub API anonymously, and one
   bootstrap uses about half of the hourly limit. If a rerun hits the limit,
   wait an hour, or run `gh auth login` if `gh` is already installed, then run
   the same command again.

1. Set your git identity and log in to GitHub. git authenticates to GitHub
   through `gh`, and `rpo` reads its login.

   ```sh
   git config -f "${XDG_CONFIG_HOME:-$HOME/.config}/git/config.local" user.name "Your Name"
   git config -f "${XDG_CONFIG_HOME:-$HOME/.config}/git/config.local" user.email "you@example.com"
   gh auth login
   ```

1. Reopen the terminal and run `herdr` to start [herdr](https://herdr.dev).

## Machine-local settings

These files are gitignored and hold what differs per machine:

| File | Holds |
| --- | --- |
| `.config/mise/config.local.toml` | mise tools and settings for this machine only |
| `mise.local.toml` | Overrides for this repository's mise config |
| `.config/git/config.local` | `user.name` / `user.email` |
| `.config/nvim/lua/local.lua` | Neovim settings |

## Keeping a machine current

| Task | Use it when |
| --- | --- |
| `mise run sync` | this repository changed and the machine should follow |
| `mise run update` | mise, tools, OS packages and Claude Code should move to newer versions |

Only `update` moves versions, and it does not pull, so run `sync` first.

### Neovim plugins

Most of the setup, including the choice of plugins, comes from
[kago.nvim](https://github.com/halkn/kago.nvim#distribution). Plugins are pinned
in `.config/nvim/nvim-pack-lock.json`; commit it with every plugin change.

| To | Run |
| --- | --- |
| update plugins | `:packupdate` |
| follow a pulled lockfile | `:restart`, then `:packupdate ++lockfile` |
| remove a plugin | delete its spec in kago.nvim and update it, `:restart`, then `:packdel {name}` |
| reinstall a plugin | `:packdel! {name}`, then `:restart` |
| try a local kago.nvim | `KAGO_DEV=<clone> nvim` |
| recover from a failed first install | `git restore .config/nvim/nvim-pack-lock.json`, then start Neovim again |

For Azure DevOps reviews in Atlas, set `AZURE_DEVOPS_ORG_URL` to
`https://dev.azure.com/<organization>` and sign in with `az login` before
starting Neovim.

## Daily use

- [`rpo`](https://github.com/halkn/rpo) finds, clones and creates
  repositories under `~/repos`.
- Outside this repository, Claude Code opens the work you ask for, and the pull
  requests it reviews, in a worktree under `<clone>/.claude/worktrees` and moves
  its herdr pane there. `alt+x` in herdr removes the worktree; its branch stays.
- `rpo` does not change your directory; it prints the path:
  `cd "$(rpo get)"` picks one not cloned yet (pick one: marking several
  with tab prints a path per line),
  `cd "$(rpo list --full-path | fzf)"` one that is.
- `rpo setup` (which `rpo create` also runs) installs, on a public
  repository, a ruleset that **blocks direct pushes to the default branch
  for everyone, admins included**. Run `rpo setup --dry-run` first. On a
  private one it skips the ruleset, which GitHub Free does not enforce
  there.
- On macOS, Claude Code looks at the HTML it writes with `playwright-cli`, a
  headless Chromium inside its sandbox. Do not start `playwright-cli`
  yourself: a browser opened outside the sandbox can be driven from inside it.
- herdr opens a workspace per clone or worktree. The keys are in
  `.config/herdr/config.toml`.

## Changing this repository

Read the design notes in [docs/](docs/README.md) for the area you are about to
change. [AGENTS.md](AGENTS.md) has the checks to run and the commit and pull
request conventions. It is written for coding agents and applies to people as
well.

The basic checks need no mise, so they also run in a cloud session or a plain
clone. They use bash, git, jq, ripgrep with PCRE2 and uv:

```sh
uv sync --locked
scripts/check
```

`uv sync` downloads from `pypi.org` and `files.pythonhosted.org`, and a Python
from GitHub if there is none for uv to use. After that, `scripts/check` works
offline. Without access to PyPI, `scripts/test` still runs the tests for the
hooks and the lint rules; it is not a substitute for `scripts/check`.

`scripts/check --all` adds the checks that run Neovim, StyLua, EmmyLua and herdr.
They need macOS on arm64 or Linux on x86_64, and unzip:

```sh
scripts/prepare
scripts/check --all
```

`scripts/prepare` runs `uv sync --locked`, then downloads the tools and the
Neovim plugins from GitHub into `.tools/`, apart from the ones you use. Run it
again when `tools.json` or `.config/nvim/nvim-pack-lock.json` changes.

`scripts/check --machine` checks the mise configuration, so it needs mise.

Dependabot updates `uv.lock`; by hand, it is `uv lock --upgrade`. For
`tools.json`, run `scripts/tools update`, which needs `gh` and takes
releases that are at least a day old, then `scripts/prepare`.
