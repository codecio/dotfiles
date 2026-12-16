# Bootstrap

`make bootstrap` is idempotent: each step detects what's already installed and logs `✓ already …` instead of redoing work.

After bootstrap, use `make <target>` from the repo root for daily ops (`make help` lists all targets).

## Fresh Mac

<details>
<summary>Typical order on a new machine</summary>

1. Install Xcode CLT: `xcode-select --install`
2. Clone repo to `~/dotfiles`
3. `cd ~/dotfiles && make bootstrap` — Homebrew, core Brewfile, chezmoi init/apply, TPM, pre-commit hooks
4. Open a new terminal, so the login shell picks up Homebrew's `PATH` and the applied dotfiles
5. `gh auth login` once for the personal account and once for the work account
6. `make macos` to preview, `make macos FORCE=1` to apply, then the click-only settings in [macos.md](macos.md)
7. `make lint`

Daily extras are **not** in bootstrap — install when you want them: `make cli`, `make apps`, then `make ext` (see [editors.md](editors.md): apps before ext).

</details>

## Existing machine

<details>
<summary>Already have brew, git, fzf, etc.</summary>

Many core Brewfile tools may already be installed. Individual targets skip when done:

| Target | Skip when |
|--------|-----------|
| `make xcode-clt` | `xcode-select -p` succeeds |
| `make brew` | `brew` in PATH or `/opt/homebrew/bin/brew` is executable |
| `make brew-bundle` | per-formula (Homebrew skips installed) |
| `make chezmoi-init` | `~/.config/chezmoi/chezmoi.toml` exists |
| `make tpm-install` | `~/.tmux/plugins/tpm` exists |

Run only what you need:

```bash
make brew-bundle      # re-sync Brewfile packages
make apply            # apply dotfile changes without full bootstrap
make cli              # optional: Brewfile.cli daily CLI toolkit
make apps             # optional: Brewfile.apps GUI casks
make ext              # optional: editor extensions from Extfile (after apps if you use those editors)
```

</details>

## Bootstrap targets

<details>
<summary>What `make bootstrap` runs (in order)</summary>

| Target | What it does |
|--------|----------------|
| `xcode-clt` | Verify Xcode CLT; prompt install if missing |
| `brew` | Install Homebrew if missing |
| `brew-bundle` | `brew bundle --file=~/dotfiles/Brewfile` |
| `chezmoi-init` | `chezmoi init --source=~/dotfiles/home` |
| `apply` | `chezmoi diff` + `chezmoi apply` |
| `tpm-install` | Clone TPM to `~/.tmux/plugins/tpm` |
| `hooks-install` | `pre-commit install` |

`brew-bundle` and everything after it run in a second `make` with `/opt/homebrew/bin` first on `PATH`, because a fresh Mac's first terminal does not have it yet.

</details>

## Reminders (not automated)

<details>
<summary>Manual steps after bootstrap</summary>

- `make lint` (hooks installed during bootstrap)
- `make cli` — daily CLI formulae from `Brewfile.cli`
- `make apps` — GUI casks from `Brewfile.apps`
- `make ext` — VS Code and Cursor extensions from `Extfile` (+ per-editor deltas)
- In tmux: `prefix + I` to install TPM plugins

</details>

## Tools installed by hand

<details>
<summary>Not in any Brewfile</summary>

- Cursor CLI: `curl https://cursor.com/install -fsS | bash`. It has its own installer and updates itself.
- `centralcli`: `uv tool install centralcli`
- Perforce command line client (`p4`): download it from the vendor.

</details>
