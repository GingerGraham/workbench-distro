# workbench-distro

One set of commands to keep a machine current, whichever Linux distribution or Mac it is. It updates the system, Flatpak, Gear Lever AppImages and Homebrew together, moves you to the next release of Fedora, Debian, Ubuntu, Pop!_OS or openSUSE Leap, turns on your distribution's unattended updates, and installs Homebrew.

## Why use it

- You run more than one distribution and do not want to remember `dnf`, `apt-get`, `pacman` and `zypper`. `distro-update` runs the right one, then Flatpak, Gear Lever AppImages and Homebrew.
- You want to know whether to reboot after an update. `distro-reboot-required` answers the same way on every family.
- You want a release upgrade to be careful. Each command brings the old release up to date first, shows what it will change, backs up what it rewrites and asks you to type a word before the step that cannot be undone.
- You want a server or a laptop to keep itself patched, with security fixes only if you prefer, without reading four different distributions' documentation.
- You want Homebrew on a Mac, or alongside your distribution's packages on Linux, installed with the installer's signature and checksum checked where it can be.

## Install

Needs [workbench-core](https://github.com/GingerGraham/workbench-core) only. The `workstation`, `server` and `full` bundles include it, so you may already have it. Otherwise:

```sh
wb add distro
```

New to workbench? Start with [Getting started](https://github.com/GingerGraham/workbench-core/blob/main/docs/guide/getting-started.md).

## Quick start

```sh
distro-update                  # the system, Flatpak, Gear Lever AppImages, then Homebrew
distro-reboot-required         # exit 0 if a reboot is recommended
distro-info                    # what workbench detected, for a bug report
wb tools install auto-updates  # the distribution's own unattended security updates
distro-auto-updates            # what is running, and when
wb functions                   # everything this module defines on this host
```

## What it does

A command that cannot work on this host is listed by `wb functions` as waiting, with the reason.

| Command | Does |
|---|---|
| `distro-update [--no-flatpak] [--no-appimages] [--no-brew]` | This family's updater, then Flatpak, then Gear Lever AppImages, then Homebrew. On macOS, Homebrew. |
| `distro-reboot-required` | Exit 0 when a reboot is recommended, 1 when not, 2 when it cannot tell. |
| `distro-info` | Family, ID, version, WSL, container, rpm-ostree and DNF generation. |
| `dnf-update`, `apt-update`, `pacman-update`, `yay-update`, `paru-update`, `zypper-update` | The updater for each family. All take `--ask` to confirm each step. |
| `distro-upgrade [<target>]` | This distribution's release-upgrade command. |
| `fedora-release-upgrade`, `debian-release-upgrade`, `ubuntu-release-upgrade`, `pop-release-upgrade`, `opensuse-release-upgrade` | The release upgrades. |
| `distro-auto-updates [status\|off]` | Shows, or turns off, what runs unattended updates. |
| `brew-update`, `brew-auto-updates [status\|off]` | Updates Homebrew now, or shows or turns off the daily update. |
| `wb tools install dnf-tuning`, `auto-updates`, `brew`, `brew-auto-updates` | The four installers. |

### Updates

Each family has its own updater, and `distro-update` chooses it. The routine updaters run without asking. Add `--ask` to confirm each step. See [Updating your system](docs/updates.md).

### Release upgrades

Moving to the next release is a bigger step than an update. Each distribution's command prepares the upgrade, shows what it will do and asks you to type a word first. Rolling releases have no next release, and RHEL-family major versions are left to the vendor's own tools. See [Release upgrades](docs/release-upgrades.md).

### Automatic updates

`wb tools install auto-updates` turns on the unattended-update service your distribution already ships, with security updates only unless you choose otherwise, and an optional reboot. It writes one file that it marks as its own, and never edits a file it did not write. See [Automatic updates](docs/auto-updates.md).

### Homebrew

`wb tools install brew` installs Homebrew. On macOS it checks the signed package before it runs it. `brew-update` and `distro-update` keep it current, and `brew-auto-updates` does it daily. See [Homebrew](docs/homebrew.md).

### DNF tuning

On Fedora and the rhel family with DNF 5, `wb tools install dnf-tuning` raises the number of parallel downloads. It never edits your `dnf.conf`. See [DNF tuning](docs/dnf-tuning.md).

## Guides

| Page | Read it when | In the shell |
|---|---|---|
| [Updating your system](docs/updates.md) | You want to bring a machine up to date, or to know if it needs a reboot. | `wb module docs distro updates` |
| [Release upgrades](docs/release-upgrades.md) | You are moving to the next release of your distribution. | `wb module docs distro release-upgrades` |
| [Automatic updates](docs/auto-updates.md) | You want the machine to patch itself. | `wb module docs distro auto-updates` |
| [Homebrew](docs/homebrew.md) | You are on a Mac, or want Homebrew on Linux. | `wb module docs distro homebrew` |
| [DNF tuning](docs/dnf-tuning.md) | Fedora downloads feel slow. | `wb module docs distro dnf-tuning` |
| [Reference](docs/reference.md) | You want every function, installer, setting and file. | `wb module docs distro reference` |

## Works with

- [workbench-shell](https://github.com/GingerGraham/workbench-shell): its installers use Homebrew on macOS. See [Tools](https://github.com/GingerGraham/workbench-shell/blob/main/docs/tools.md).
- [workbench-containers](https://github.com/GingerGraham/workbench-containers): `wb tools install docker` adds Docker's package repository. See [Docker and Podman](https://github.com/GingerGraham/workbench-containers/blob/main/docs/engines.md) for how updates treat it.
- [workbench-desktop](https://github.com/GingerGraham/workbench-desktop): installs Flatpak and Gear Lever, which `distro-update` updates. `distro-update` runs its `gearlever-update`.
- [workbench-security](https://github.com/GingerGraham/workbench-security): `yay-update` and `paru-update` update AUR packages you installed. Its installers add AUR packages only when you opt in. See [Password managers](https://github.com/GingerGraham/workbench-security/blob/main/docs/password-managers.md#aur-packages-on-arch).

## Requirements

- Linux (Fedora and the rhel family, Debian and its derivatives, Arch and its derivatives, SUSE) or macOS. Updates run in containers. Release upgrades do not.
- `curl`, for `debian-release-upgrade`.
- systemd, for `wb tools install auto-updates`. Every backend is a timer.
- `dnf5-plugins` (DNF 5) or `dnf-plugins-core` (DNF 4), for `distro-reboot-required` on Fedora and the rhel family.

## Working on this module

See [CONTRIBUTING.md](CONTRIBUTING.md), [CHANGELOG.md](CHANGELOG.md) and [SECURITY.md](SECURITY.md).
