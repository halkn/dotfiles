# dotfiles

My personal dotfiles for macOS and WSL Ubuntu: bash, Neovim, Claude Code, and
the CLI tooling around them, set up by [mise](https://mise.jdx.dev/):
`mise.toml` declares the machine and `.config/mise/config.toml` the tools.

## Layout

| Path | Holds | Linked to |
| --- | --- | --- |
| `.config/` | Config for bash, a minimal zsh, git, Neovim, mise, herdr and other tools | `~/.config/*`; bash's two files also at `~/.bash_profile`, `~/.bashrc` |
| `.zshenv` | Points zsh at `.config/zsh` | `~/.zshenv` |
| `claude/` | Claude Code user settings, hooks and global instructions | `~/.claude/*` |
| `.claude/` | Claude Code settings for working on this repository | — |
| `mise.toml`, `mise-tasks/` | What a machine gets besides tools (links, OS packages, login shell), and the tasks below | — |
| `scripts/` | Format (`scripts/fmt`) and check (`scripts/check`) this repository, as CI does | — |
| `test/` | Tests for the Claude Code hooks, the git `pre-push` hook and the lint rules | — |
| `docs/` | [Design notes](docs/README.md) for changing this repository | — |
| `.github/` | CI, Dependabot and the pull request template | — |

## Setup

1. On WSL Ubuntu, make sure `git` and `curl` are installed. On macOS, accept
   the Xcode Command Line Tools install if the first `git` asks for it.

   ```sh
   sudo apt-get update && sudo apt-get install -y git curl
   ```

1. Clone the dotfiles. All repositories live under `~/repos` as
   `<host>/<path>`.

   ```sh
   git clone https://github.com/halkn/dotfiles.git "$HOME/repos/github.com/halkn/dotfiles"
   cd "$HOME/repos/github.com/halkn/dotfiles"
   ```

1. Install mise and bootstrap the machine. It may prompt for sudo and for your
   password when changing the login shell.

   ```sh
   curl https://mise.run | sh
   export PATH="$HOME/.local/bin:$PATH"
   mise trust
   mise bootstrap --yes --update
   ```

   If a target like `~/.config/git` or Ubuntu's stock `~/.bashrc` already exists
   as a real file or directory, it stops and lists them. Add
   `--force-dotfiles` to link over them; the originals move to
   `~/.local/state/mise/dotfiles-backups/`. Claude Code's sandbox can read that
   directory, so check them for credentials and delete them or move them out.

   Until `gh auth login` below, mise calls the GitHub API anonymously, and one
   bootstrap uses about half of the hourly limit. If a rerun hits the limit,
   wait an hour, or run `gh auth login` if `gh` is already installed, then run
   `mise bootstrap --yes --update` again.

1. Set your git identity and log in to GitHub. git authenticates to GitHub
   through `gh`, `hw` calls it too, and `rpo` reads its login.

   ```sh
   git config -f "${XDG_CONFIG_HOME:-$HOME/.config}/git/config.local" user.name "Your Name"
   git config -f "${XDG_CONFIG_HOME:-$HOME/.config}/git/config.local" user.email "you@example.com"
   gh auth login
   ```

1. Reopen the terminal and run `herdr` to start [herdr](https://herdr.dev).

## Claude Code cloud environment

Paste this into the environment's **Setup script** on
[claude.ai/code](https://claude.ai/code). It installs the format and lint tools
the image lacks, without mise. The default **Limited** network access is enough
when **Allow package managers** is checked.

```sh
#!/bin/bash
curl -fsSL https://raw.githubusercontent.com/halkn/dotfiles/main/scripts/cloud-setup | bash || true
```

The environment is cached for about two days. To pick up a change to
`scripts/cloud-setup` sooner, edit the setup script, for example by adding a comment.

## Machine-local settings

These files are gitignored and hold what differs per machine:

| File | Holds |
| --- | --- |
| `.config/mise/config.local.toml` | mise tools and settings for this machine only |
| `mise.local.toml` | Overrides for this repository's mise config, except tools: `mise run update` only upgrades the global config |
| `.config/git/config.local` | `user.name` / `user.email` |
| `.config/nvim/lua/local.lua` | Neovim settings |

## Keeping a machine current

| Task | Use it when |
| --- | --- |
| `mise run sync` | this repository changed and the machine should follow |
| `mise run update` | mise, tools, OS packages and Claude Code should move to newer versions |

Only `update` moves versions, and it does not pull, so run `sync` first.

### Neovim plugins

Plugins are pinned in `.config/nvim/nvim-pack-lock.json`; commit it with every
plugin change.

| To | Run |
| --- | --- |
| update plugins | `:packupdate` |
| follow a pulled lockfile | `:restart`, then `:packupdate ++lockfile` |
| remove a plugin | delete its spec, `:restart`, then `:packdel ++all` |
| reinstall a plugin | `:packdel! {name}`, then `:restart` |

For Azure DevOps reviews in Atlas, set `AZURE_DEVOPS_ORG_URL` to
`https://dev.azure.com/<organization>` and sign in with `az login` before
starting Neovim.

## Daily use

- [`rpo`](https://github.com/halkn/rpo) finds, clones and creates
  repositories under `~/repos`.
- [`hw`](https://github.com/halkn/hw) opens herdr workspaces on clones, branches and pull requests
  (a worktree under `<clone>/.wt` for the latter two) and removes them again.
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
