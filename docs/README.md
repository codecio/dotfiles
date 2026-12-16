# Docs

How this repo is laid out, and where each topic lives. `make help` is the command list.

## Repo map

```
dotfiles/                  git clone target; chezmoi sourceDir after init
├── AGENTS.md              Cursor agent baseline + session resume pointers
├── .cursor/skills/        project skills (e.g. resume-dotfiles)
├── home/                  chezmoi source (.chezmoiroot = home)
│   ├── dot_*              → ~/.foo
│   ├── dot_config/        → ~/.config/
│   ├── private_dot_ssh/   → ~/.ssh/ (dir 700; private_ files 600)
│   └── .chezmoi.toml.tmpl → ~/.config/chezmoi/chezmoi.toml on init
├── Brewfile*              Homebrew splits — see brew.md
├── Extfile*               editor extensions — see editors.md
├── Macosfile              macOS `defaults` rows — see macos.md
├── Makefile               bootstrap + daily ops
├── Skillfile              personal Cursor skills and their upstreams — see cursor-plugins.md
├── Skillfile.lock         upstream commit each skill was last pulled at (generated)
├── vendor/                pristine upstream copies, the merge base for pulls
├── scripts/               helpers invoked by Make
└── docs/                  this folder
```

Edit `home/`, then `make apply`. Do not edit live `~/.zshrc` / `~/.gitconfig`.

## Index

| Doc | Topic |
|-----|-------|
| [bootstrap.md](bootstrap.md) | `make bootstrap`, fresh vs existing Mac |
| [chezmoi.md](chezmoi.md) | source tree, init, git identity, apply |
| [shell.md](shell.md) | zsh, Starship, fzf, tmux, Ghostty, local overrides |
| [brew.md](brew.md) | Core vs cli vs apps vs archive |
| [editors.md](editors.md) | VS Code + Cursor Extfile sync and tracked settings |
| [macos.md](macos.md) | `make macos`, plus the settings only a click sets |
| [python.md](python.md) | Interpreters, uv, pip guard |
| [cursor-plugins.md](cursor-plugins.md) | Cursor plugins, personal skills, upstream sync, what the CLI loads |
| [workflow/long-running-cursor-tasks.md](workflow/long-running-cursor-tasks.md) | Run a long Cursor task across sessions with handoff, loop, and resume |
`docs/research/` is gitignored local notes. Durable conclusions belong in the pages above.
