# Reference

Every function, installer, setting and file this module provides. Functions link to the page that explains them. Installers are explained in the page for their topic.

## Functions

A command is defined only where it can work. `wb functions` lists the rest as waiting for a tool or a supported system, with the reason.

### Updates

| Function | What it does | Explained in |
|---|---|---|
| `distro-update [--no-flatpak] [--no-appimages] [--no-brew]` | Updates the system with its own package manager, then Flatpak, then Gear Lever AppImages, then Homebrew. On macOS, Homebrew. | [Updating your system](updates.md#distro-update) |
| `dnf-update [--ask] [--clean]` | `dnf upgrade --refresh`, then `dnf autoremove`. Fedora and the rhel family. | [Updating your system](updates.md#dnf-update) |
| `apt-update [--ask] [--full]` | `apt-get update`, `upgrade` or `full-upgrade`, `autoremove`, `autoclean`. The debian family. | [Updating your system](updates.md#apt-update) |
| `pacman-update [--ask]` | `pacman -Syu`, then trims the package cache. On Omarchy, `omarchy-update -y`. | [Updating your system](updates.md#pacman-update-yay-update-paru-update) |
| `yay-update [--ask]` | `yay -Syu`. On Omarchy, `omarchy-update -y`. | [Updating your system](updates.md#pacman-update-yay-update-paru-update) |
| `paru-update [--ask]` | `paru -Syu`. On Omarchy, `omarchy-update -y`. | [Updating your system](updates.md#pacman-update-yay-update-paru-update) |
| `zypper-update [--ask] [--clean]` | `zypper refresh`, then `dup` or `update`. The suse family. | [Updating your system](updates.md#zypper-update) |
| `brew-update [--greedy] [--cleanup]` | `brew update`, `brew upgrade`, optionally `brew cleanup`. Never as root. | [Homebrew](homebrew.md#brew-update) |
| `distro-reboot-required` | Exit 0 when a reboot is recommended, 1 when not, 2 when it cannot tell. | [Updating your system](updates.md#distro-reboot-required) |
| `distro-info` | Prints what workbench detected about this system. | [Updating your system](updates.md#distro-info) |

### Release upgrades

| Function | What it does | Explained in |
|---|---|---|
| `distro-upgrade [<target>]` | Runs this distribution's release-upgrade command. | [Release upgrades](release-upgrades.md#how-it-works) |
| `fedora-release-upgrade <release>` | Upgrades Fedora by one or two releases. | [Release upgrades](release-upgrades.md#fedora) |
| `fedora-release-upgrade --post [--from <release>]` | Post-upgrade clean-up. | [Release upgrades](release-upgrades.md#after-the-upgrade---post) |
| `debian-release-upgrade <codename\|number> [--disable-third-party]` | Rewrites the official apt sources, then upgrades. Debian only. | [Release upgrades](release-upgrades.md#debian) |
| `ubuntu-release-upgrade [<version>]` | Wraps `do-release-upgrade`. Ubuntu only. | [Release upgrades](release-upgrades.md#ubuntu) |
| `pop-release-upgrade` | Wraps `pop-upgrade`. Pop!_OS only. | [Release upgrades](release-upgrades.md#pop_os) |
| `opensuse-release-upgrade [--dry-run]` | Wraps `opensuse-migration-tool`. openSUSE Leap only. | [Release upgrades](release-upgrades.md#opensuse-leap) |

### Scheduled updates

| Function | What it does | Explained in |
|---|---|---|
| `distro-auto-updates [status\|off]` | Shows what runs unattended updates, or turns off what workbench set up. | [Automatic updates](auto-updates.md#distro-auto-updates) |
| `brew-auto-updates [status\|off]` | Shows the daily Homebrew update, or turns it off. | [Homebrew](homebrew.md#brew-auto-updates) |
| `get-distro-functions` | Lists the functions this module defines. | |

This module defines no aliases.

## Installers

Run installers with `wb tools install <name>`. Running the command again upgrades, and `wb tools upgrade <name>` does the same. `wb tools list --status` shows which are installed. [Commands](https://github.com/GingerGraham/workbench-core/blob/main/docs/guide/commands.md#wb-tools) in the core guide explains `wb tools`.

| Installer | Does | Where | Verification | Explained in |
|---|---|---|---|---|
| `dnf-tuning` | Writes `/etc/dnf/libdnf5.conf.d/50-workbench.conf` | Fedora and the rhel family, DNF 5 | Nothing is downloaded. | [DNF tuning](dnf-tuning.md) |
| `auto-updates` | Turns on the distribution's unattended updates | Fedora, RHEL family, Debian, Ubuntu, Pop!_OS, SUSE family, with systemd | Packages from your distribution. | [Automatic updates](auto-updates.md) |
| `brew` | Installs Homebrew, or runs `brew update` on an existing one | macOS, Linux x86_64 and aarch64 | The macOS `.pkg` is **checked**: SHA-256, signature, Team ID and Gatekeeper. Homebrew's `install.sh` is **unverified**. | [Homebrew](homebrew.md#installing) |
| `brew-auto-updates` | A daily Homebrew update, as you | macOS, Linux with a systemd user session | Nothing is downloaded. | [Homebrew](homebrew.md#scheduled-updates) |

"Checked" means the file is compared with a SHA-256 digest published by its project or by GitHub, and the installer stops if there is none to compare with. That proves the file arrived intact. It does not prove the project's release is trustworthy. "Unverified" means that nothing checks the content you download.

`auto-updates` and `dnf-tuning` run as root, through `sudo` or `run0`, to write system files. The package installs `brew` asks for run as root too, after asking you. Homebrew itself is never run as root.

## Settings

Settings for this module go in `settings.sh` (`wb settings edit`). A variable that only one command reads can instead be put in front of that command.

| Name | Default | Effect | Where to set it |
|---|---|---|---|
| `DNF_PARALLEL_DOWNLOADS` | `10` | Parallel downloads, 1 to 20. See [DNF tuning](dnf-tuning.md). | Before the command |
| `DNF_FASTESTMIRROR` | `false` | `true` adds `fastestmirror=True`. | Before the command |
| `AUTO_UPDATES_SCOPE` | `security`, then what was recorded | `security` or `all`. See [Automatic updates](auto-updates.md#choosing-what-and-when). | Before the command |
| `AUTO_UPDATES_REBOOT` | `never`, then what was recorded | `never` or `when-needed`. | Before the command |
| `BREW_AUTO_UPDATES_SCOPE` | `all`, then what was recorded | `all` or `update-only`. See [Homebrew](homebrew.md#scheduled-updates). | Before the command |
| `BREW_AUTO_UPDATES_GREEDY` | `false` | `true` also upgrades casks that update themselves. | Before the command |
| `BREW_AUTO_UPDATES_CLEANUP` | `false` | `true` finishes with `brew cleanup`. | Before the command |
| `WORKBENCH_BREW_PATH` | `front` on macOS, `end` on Linux | Where an installed Homebrew goes on `PATH`: `front`, `end` or `off`. | `settings.sh` |
| `HOMEBREW_PREFIX` | unset | Tells workbench where your Homebrew is, when it is not in a usual place. | Your environment |
| `XDG_STATE_HOME` | `~/.local/state` | Where `fedora-release-upgrade` records the releases for `--post`. | Your environment |

## Files

| File or folder | Who owns it | Does an update touch it? |
|---|---|---|
| The module's shell files | workbench, loaded at shell start | Yes. Do not edit them. |
| `~/.config/workbench/local/settings.sh` | You | No |
| `/etc/dnf/libdnf5.conf.d/50-workbench.conf` | `dnf-tuning` | Only by running the installer again |
| `/etc/dnf/automatic.conf` (DNF 5), `/etc/dnf/automatic-workbench.conf` and `/etc/systemd/system/dnf-automatic.service.d/50-workbench.conf` (DNF 4), `/etc/apt/apt.conf.d/52workbench-auto-updates`, `/etc/os-update.conf` | `auto-updates`, and only while they carry its marker line | Only by running the installer again, or `distro-auto-updates off` |
| `~/.config/systemd/user/workbench-brew-update.service` and `.timer` (Linux), `~/Library/LaunchAgents/com.workbench.brew-update.plist` (macOS) | `brew-auto-updates` | Only by running the installer again, or `brew-auto-updates off` |
| `~/Library/Logs/workbench-brew-update.log` | The macOS scheduled update | No |
| `/var/backups/workbench-distro/apt-sources-<old>-to-<new>-<time>/` | `debian-release-upgrade`. Yours to keep or delete. | No |
| `~/.local/state/workbench-distro/fedora-upgrade` | `fedora-release-upgrade`, deleted by `--post` | No |
| Homebrew, in its own prefix | Homebrew | Only by `brew` itself |

Removing the module (`wb remove distro`) does not undo anything the installers did. It does not turn off unattended updates, remove Homebrew, or touch your `settings.sh`.

## Related

- [Updating your system](updates.md), [Release upgrades](release-upgrades.md), [Automatic updates](auto-updates.md), [Homebrew](homebrew.md) and [DNF tuning](dnf-tuning.md): the concepts behind these entries.
