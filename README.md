# My Dotfiles

This repository contains my personal collection of configuration files,
also known as dotfiles. It's tailored for my development environment,
primarily using NixOS, but with support for other systems as well.

## Structure

The repository is organized as follows:

- `homes/`: Contains Home Manager configurations for different user environments.
 - `hosts/`: Contains NixOS configurations for different machines, including minf, spi, usb, x360, and t440p.
- `k8s/`: Kubernetes configurations and related tools.
- `vim/nvim/`: Neovim configuration.
- `zsh/`: Zsh shell configuration.
- `x/`: X11 and Wayland configurations.
- `flake.nix`: The entry point for the Nix configurations,
  managing dependencies and outputs.
- `Makefile`: Provides convenience targets for setting up and managing the dotfiles.

## Installation

These dotfiles are managed using Nix and Home Manager.
For a complete manual installation from the repository's x86_64 installer ISO, see [`docs/nixos-install-iso.md`](docs/nixos-install-iso.md).

- For NixOS:

  ```bash
  make all
  ```

- For other systems (with Nix installed):

  ```bash
  make home-manager
  ```

After Home Manager activation (`switch`, not just `build`), every home configuration
manages `~/.config/home-manager/flake.nix` as a symlink to
`~/.dotfiles/flake.nix`. Plain `home-manager news`, `build`, and `switch` then
discover this repository and select the configuration by username and hostname;
`--flake` still overrides that default. Keep the checkout at `~/.dotfiles`.

### Herdr tab switcher and subscription limits

Start Herdr once to create its default keys, then run `make` on Linux desktops
using `homes/modules/gui.nix`, or `make herdr-app` in WSL for the Windows app.
Repeat the same command after pulling updates.

`herdr-app/mods.json` pins the mod sources. The first install needs GitHub
access; verified ZIPs are cached in `$XDG_CACHE_HOME/herdr-app/mods` (default
`~/.cache/herdr-app/mods`) for offline use. The installer reads `tab-history`,
`space-switcher` and `subscription-limits` from the pinned Git commit in
`~/herdr-mods` alongside `~/.dotfiles`, not from uncommitted edits. If the
checkout or commit is missing, it downloads the same revision from
[tshm/herdr-mods](https://github.com/tshm/herdr-mods). Run `make herdr-mods-update`
to refresh all seven mods, including third-party mods, without changing your
checkout. The updater pins each repository's latest default-branch commit
and ZIP hash. Before updating pins or installing, both commands check each
new archive's mod manifests, entry points, required notices and asset paths
before applying personal overrides. A failed check leaves all pins unchanged.
Run `make` (or `make herdr-app` in WSL) to install.
Personal placement for Files Plus lives in `herdr-app/overrides/files-plus/mod.json`.
The pane search override lives in `herdr-app/overrides/space-switcher/`.

On all Linux desktops using
`homes/modules/gui.nix`, each Home Manager switch selects `main-navigation`
in the running window or saves it for the next launch. Its Linux terminal font,
Herdr Mono JP, combines FiraCode Nerd Font for Latin text with UDEV Gothic NF
for Japanese. On Windows, if Herdr
wasn't running during installation, select `main-navigation` with Ctrl+Shift+L.
Hold Ctrl and press Tab or Shift+Tab to cycle across spaces, then release Ctrl
to switch. Type before releasing Ctrl to search panes instead. Arrow keys
and Backspace also enter pane search. Search matches hostname, pane title or
folder name without regard to case, including split panes. Release Ctrl to
keep typing, use Backspace to edit,
Tab/Shift+Tab or arrows to navigate, Enter to select and Esc to cancel.

The sidebar above the footer shows Codex subscription usage and time until
reset. Below 160 px, the Codex icon sits above one pie per limit, in the
same order. Fill shows **remaining** quota rounded to the nearest quarter.
Hover over a bar or pie to see the period, percentages remaining and used,
and the reset countdown and local time. Hover over the Codex icon for all limits.
Every five minutes the sidebar queries ChatGPT directly using Python 3 and
the current Codex login in `$CODEX_HOME/auth.json` (default `~/.codex/auth.json`).
On Windows, both must be available in the default WSL distribution.
If the token expires, sign in to Codex again.

Existing shortcuts win on conflicts. Changed files are backed up under
`backup-*` in the app's configuration folder. Space colors and history stay local.

The `Makefile` provides other useful targets:

- `make installer-iso`: Build the shared x86_64 installation ISO in `result-installer/iso/`.
- `make check-config`: Compare the current flake's evaluated store paths with
  the running, booted, and next-boot NixOS generations, plus the Home Manager
  profile and activated generation. Reports `[OK]`, `[DIFF]` (including missing
  paths), or `[ERROR]`; exits nonzero for differences or evaluation failures.
  Skips NixOS on other systems. Uses the same private flake and local dotfiles
  override as `make os`, when present. Does not build or activate configurations
  or rewrite lock files; evaluation may download dependencies.
  Matching paths establish equivalent build outputs, not historical Git provenance.
  Regression check: `sh scripts/test-check-config.sh`.

- `make update`: Update all flake inputs.
- `make clean`: Clean up old Nix generations.

## Home backup (`tp`)

`hosts/t440p/default.nix` backs up `/home/tshm` and the root-only USB
key/header directory `/var/lib/usb-cold` to
`sftp:dmz:/tank/bkup` daily at 03:00, with up to 30 minutes of jitter
and catch-up after downtime. No snapshots are automatically deleted.
The root service uses `tshm`'s existing SSH configuration and keys.
Live databases and containers are not quiesced; this is a file-level backup.

The repository password is stored outside Nix at
`/var/lib/restic/home-password` (root-only). Keep a separate secure copy:
losing this file makes the encrypted backups unrecoverable.

```bash
sudo systemctl start restic-backups-home.service
sudo journalctl -u restic-backups-home.service
sudo restic-home snapshots
sudo restic-home check
sudo restic-home restore latest --path /home/tshm --target /tmp/home-restore
```

## Cold USB storage (`tp`)

The USB partition with LUKS UUID `ff5c12c7-d770-4f2d-8a39-0799bd4d0499`
unlocks with `/var/lib/usb-cold/key` and mounts ext4 at `/mnt/cold` on access.
The automount does not require the USB at boot. Its underlying mountpoint
has mode `0000` to prevent user writes to the SSD when unmounted.

Cold data under `/mnt/cold/tshm` retains its original directory paths through
symlinks:

- Hermes snapshot `20260716-215739-pre-update` and Multica backup
  `omp-rollback-dV07cK`: restic snapshot `7b4406d7`, including the LUKS key/header.
- OpenCode's legacy JSON `storage` directory at `opencode-legacy-storage`,
  and Hermes checkpoint `legacy-20260508-192942` under `hermes-checkpoints`:
  restic snapshot `01aebb61`, retaining the original SSD paths.
- `/home/tshm/work/emplus` and `/home/tshm/work/platform` now point to
  `work/emplus` and `work/platform` on USB. Snapshot `0c598ebe` preserves both
  pre-migration trees, including uncommitted and untracked files. After editing
  these projects, explicitly back up their USB paths; the home backup does not
  follow the symlinks.

Keep active work, databases, and application runtimes on SSD. In particular,
OpenCode's current SQLite database remains local. Ordinary home backups do not
follow archive symlinks; these cold archives must remain immutable or receive
an explicit new backup. The regular home job continues backing up the key/header.
Keep the restic repository password separately; losing both the local key
and access to its backup makes the USB unreadable.

Unused SQL Server, Azurite, Memcached, and Alpine image tags are saved in
`container-images/registry-runtimes-20261106.tar`, with every layer digest
verified and a second copy in restic snapshot `366e068d`. No container volumes
were removed. Restore the image tags when needed:
```bash
podman load -i /mnt/cold/tshm/container-images/registry-runtimes-20261106.tar
```

Before unplugging:
```bash
sudo systemctl stop mnt-cold.automount mnt-cold.mount systemd-cryptsetup@cold.service
```
After reconnecting, re-enable on-access mounting:
```bash
sudo systemctl start mnt-cold.automount
```


## Dependencies

This project uses [Nix Flakes](https://nixos.wiki/wiki/Flakes) to manage dependencies.
The main dependencies are:

- [nixpkgs](https://github.com/Nixos/nixpkgs)
- [home-manager](https://github.com/nix-community/home-manager)
- [catppuccin](https://github.com/catppuccin/nix)

The shared Home Manager module patches SpeechRecognition's OpenAI tests to use
the `httpx` client intercepted by `respx`; the SDK now defaults to `httpx2`.
The upstream test selection is unchanged. Remove the override once upstream fixes the tests.
The shared module also supplies `viddy`'s missing SQLite build dependency.

Development dependencies are managed by [pre-commit](https://pre-commit.com/):

- [pre-commit-hooks](https://github.com/pre-commit/pre-commit-hooks)
- local Nix syntax checking via `nix-instantiate --parse`
- [commitizen](https://github.com/commitizen-tools/commitizen)

`make update` refreshes the Nix and Devbox locks. `make up` also refreshes app
releases, all Herdr mods, pre-commit hooks, and the Vicinae extension's npm lock within its
declared ranges (requires `npm`). Devbox follows the latest releases within the
ranges in `k8s/devbox.json`; keep the kubectl minor compatible with the cluster.

For GitHub API requests, the flake, app, and Herdr updates use `GH_TOKEN`,
then `GITHUB_TOKEN`, then the `gh auth login` session for github.com.
Without credentials, updates use GitHub's lower anonymous rate limit.

[Renovate](https://www.mend.io/free-developer-tools/renovate/) proposes updates
to Kubernetes images, Helm charts, Terraform, and npm for review. Kubernetes
and Terraform versions, and changes to npm version ranges, do not go through
`make up`.
