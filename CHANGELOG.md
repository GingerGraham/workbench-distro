# Changelog

All notable changes to `workbench-distro` are documented here.

## [Unreleased]

## [0.5.1] - 2026-12-16

### Fixed

- **`debian-release-upgrade` could wrongly say the release isn't stable.** The
  check that the new release's `Suite:` is `stable` could occasionally fail on a
  line that was there, so the upgrade was refused when it should have gone ahead.

## [0.5.0] - 2026-12-14

### Added

- **`distro-update` updates Gear Lever AppImages.** After Flatpak, it runs
  `gearlever-update` from workbench-desktop, which updates every AppImage
  Gear Lever manages, including ones you integrated yourself. Nothing is
  printed when workbench-desktop or Gear Lever isn't installed, and a failure
  warns without changing the exit status. `--no-appimages` skips it.

### Changed

- **On Omarchy, `pacman-update`, `yay-update`, `paru-update` and so
  `distro-update` run `omarchy update -y`.** They ran Omarchy's updater
  without `-y`, so it stopped to ask for confirmation. `--ask` still leaves
  the `-y` off. The `omarchy` command is preferred, `omarchy-update` is used
  when only that is installed, and Arch without either uses `pacman`.

### Fixed

- **`distro-upgrade` on Omarchy says it is a rolling release.** With the ID
  `omarchy` it refused with "release upgrades aren't supported".

## [0.4.1] - 2026-12-08

### Changed

- Updating documentation

## [0.4.0] - 2026-11-29

### Added

- **`wb tools install brew-auto-updates` and `brew-auto-updates`.** Runs
  `brew update` and `brew upgrade` once a day as your user: a systemd user
  timer on Linux, a launchd agent on macOS. `BREW_AUTO_UPDATES_SCOPE`
  (`all`, `update-only`), `BREW_AUTO_UPDATES_GREEDY` and
  `BREW_AUTO_UPDATES_CLEANUP` set what it does, and a rerun keeps what was
  recorded. `brew-auto-updates status` shows the settings and the next and last
  run; `brew-auto-updates off` removes only what workbench wrote. On Linux it
  runs while you're logged in; `loginctl enable-linger` is left to you.

## [0.3.1] - 2026-11-29

### Fixed

- **`wb add distro` and `wb update distro` no longer hold the module with
  "unrecognised clause".** The manifest had a comment after `core_api` on the
  same line. `workbench-core` read the comment as part of the version range,
  so the range never matched and the module stayed held, at any core version.
  The comment is now on its own line.

## [0.3.0] - 2026-11-27

### Added

- **`wb tools install brew`.** Installs Homebrew on macOS and on Linux (x86_64
  and aarch64). Apple Silicon on macOS 15 or later uses Homebrew's signed
  `.pkg`, checked against GitHub's SHA-256 and a pinned Developer ID Team ID.
  Apple Silicon on macOS 11-14 uses Homebrew's `install.sh` with a warning,
  and Intel Macs are refused with Homebrew's reason (its installer stops
  there). On Linux it reports Homebrew's prerequisites, asks once, then runs `install.sh`
  on your terminal. With Homebrew already installed it runs `brew update`, so
  `wb tools upgrade brew` works on a Homebrew you installed yourself.
- **`brew-update [--greedy] [--cleanup]`.** `brew update` then `brew upgrade`,
  as your user, never as root.
- **`distro-update` covers Homebrew.** On Linux it runs `brew-update` after
  Flatpak when Homebrew is installed (`--no-brew` skips it, and a failure
  warns, as Flatpak's does). On macOS it updates Homebrew.

### Changed

- **Needs `workbench-core` 1.14 or later**, which puts Homebrew on `PATH`
  before any module loads.

## [0.2.0] - 2026-11-27

### Added

- **`wb tools install auto-updates` and `distro-auto-updates`.** Turns on the
  distribution's own unattended updates (dnf5 automatic, dnf-automatic,
  unattended-upgrades, os-update) for security updates only or all updates,
  with an optional reboot when needed. Settings go in files workbench creates
  and marks, a rerun keeps the recorded settings, and
  `distro-auto-updates off` undoes only what workbench did.

## [0.1.0] - 2026-11-24

### Added

- **`distro-update`, `distro-upgrade`, `distro-reboot-required` and
  `distro-info`.** One entry point per job, whatever the distribution: the
  family's updater then Flatpak, the release-upgrade command for this ID (or
  "rolling" / "not handled"), a reboot check that never elevates, and the
  facts a bug report needs.
- **`dnf-update` and `fedora-release-upgrade`.** The dotfiles update alias as a
  function, and the Fedora release upgrade: at most two releases ahead, a
  typed `reboot` before the point of no return, a WSL route (stage, then
  follow the journal from Windows), and `--post` for config files and retired
  packages. Reboot detection uses `dnf needs-restarting`.
- **`apt-update` and `debian-release-upgrade`.** Debian's release upgrade
  rewrites only the official archive entries, after a diff and a typed
  `upgrade`, with backups in `/var/backups/workbench-distro/`. Third-party and
  `cdrom:` entries are reported and left alone; `--disable-third-party`
  disables the third-party ones that name the old release.
- **`ubuntu-release-upgrade` and `pop-release-upgrade`.** Interactive wrappers
  around `do-release-upgrade` and `pop-upgrade`.
- **`pacman-update`, `yay-update`, `paru-update`, `zypper-update` and
  `opensuse-release-upgrade`.** On Omarchy the three Arch updaters run
  Omarchy's own updater.
- **`wb tools install dnf-tuning`.** Writes a DNF 5 drop-in with
  `max_parallel_downloads=10` (`DNF_PARALLEL_DOWNLOADS`, `DNF_FASTESTMIRROR`);
  never edits `dnf.conf`.
