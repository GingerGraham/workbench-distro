# Homebrew

This page covers installing Homebrew with `wb tools install brew`, keeping it current with `brew-update` and `distro-update`, and updating it on a schedule with `wb tools install brew-auto-updates`. Read it on a Mac, or on Linux when you want a second source of command-line tools.

## The problem

On macOS, Homebrew is how you install most command-line tools, and every other workbench installer that needs a package uses it. Installing it by hand means running a script from the internet, and then remembering to update it. On Linux, you may want newer versions of some tools than your distribution ships, without replacing the distribution's own packages.

This module installs Homebrew in a checked way, finds a Homebrew you installed yourself, puts it on `PATH`, and keeps it updated.

## Installing

`wb tools install brew` installs Homebrew. Nothing installs it as a side effect: on Linux it is opt-in, through this command, the question about Homebrew's prerequisites, and Homebrew's own installer asking before it starts.

| Host | Route |
|---|---|
| macOS, Apple Silicon, macOS 15 or later | Homebrew's signed `.pkg` from the latest Homebrew/brew release. workbench checks GitHub's published SHA-256, then the Developer ID signature and its Team ID, then Gatekeeper, and only then runs `sudo installer`. |
| macOS, Apple Silicon, macOS 11 to 14 | Homebrew's `install.sh`, with a warning: Homebrew supports these releases at Tier 3 only and does not offer the `.pkg` for them. |
| macOS, Intel | Refused, with Homebrew's reason. Homebrew's installer stops on Intel Macs ("only supported on Apple Silicon processors"). A Homebrew that is already installed is still found and updated. |
| macOS 10.15 or earlier | Refused. Homebrew 7.0 no longer runs there. |
| Linux, x86_64 or aarch64 | Reports the prerequisites that are missing, asks once, installs them with your package manager, then runs `install.sh` on your terminal. |
| Linux, anything else | Refused. 32-bit has no bottles and no support. |

Root is refused: Homebrew does not run as root. Run the command as your own user. Homebrew's own installer needs a terminal, because it asks for your password and a confirmation. WSL 1 gets a warning, because Homebrew is Tier 3 there and some packages break. WSL 2 is supported.

With Homebrew already installed, `wb tools install brew`, and `wb tools upgrade brew`, run `brew update` on it.

### What is downloaded and run

On Linux, and on macOS 11 to 14, `install.sh` is fetched from `Homebrew/install` at `HEAD` and run as it is. **Nothing checks that script's contents.** It is Homebrew's, and workbench does not pin it.

On macOS 15 and later, the `.pkg` is checked before it is installed: the SHA-256 GitHub publishes, then the Developer ID signature, then the Team ID, then Gatekeeper. With no published SHA-256, nothing is installed. The pinned Team ID belongs to an individual Homebrew maintainer. If Homebrew changes who signs the package, the install stops with a message rather than loosening the check.

### Linux prerequisites

Homebrew's installer needs `gcc`, `make`, `curl`, `file`, `git` and `ps`. If any is missing, workbench prints what it would run and asks before running it:

| Family | Runs |
|---|---|
| Debian, Ubuntu, Pop!_OS | `apt-get install -y build-essential procps curl file git` |
| Fedora | `dnf group install -y development-tools`, then `dnf install -y procps-ng curl file git-core` |
| RHEL, Rocky, AlmaLinux, CentOS Stream | `dnf group install -y development`, then the same `dnf install` |
| Arch | `pacman -S --needed --noconfirm base-devel procps-ng curl file git` |
| SUSE | `zypper install -t pattern devel_basis`, then `zypper install procps curl file git` |

Each line runs with `sudo` or `run0`. Fedora's `development-tools` group is large. Without a terminal, nothing is changed and the command stops.

### Where it goes on `PATH`

An installed Homebrew is put on `PATH` before any module loads, so tools it installed are found by every module. On macOS that is the front of `PATH`, as Homebrew does it. On Linux it is the end, so your distribution's packages still win where both provide a command.

`WORKBENCH_BREW_PATH=front`, `end` or `off` in `~/.config/workbench/local/settings.sh` changes that, and a directory already on `PATH` is never moved. See [Your own settings](https://github.com/GingerGraham/workbench-core/blob/main/docs/guide/getting-started.md#your-own-settings-functions-and-aliases).

### A Homebrew you installed yourself

workbench finds it in `/opt/homebrew`, `/usr/local`, `/home/linuxbrew/.linuxbrew` or `~/.linuxbrew`, or through `HOMEBREW_PREFIX`. `wb tools upgrade brew` runs `brew update` on it, and `brew-update` and `distro-update` upgrade its packages.

## Keeping it current

### `brew-update`

```text
brew-update [--greedy] [--cleanup]
```

Runs `brew update`, then `brew upgrade`. `--greedy` also upgrades casks that update themselves, and `--cleanup` finishes with `brew cleanup`. A `brew cleanup` failure only warns. It refuses to run as root.

```sh
brew-update
brew-update --greedy --cleanup
```

### With `distro-update`

On Linux, `distro-update` runs `brew-update` last, after Flatpak and Gear Lever AppImages. A Homebrew failure warns and the exit status stays 0, as Flatpak's does, because the system packages did update. `--no-brew` skips it.

On macOS, Homebrew is the whole job, so a failure is the exit status, and `distro-update` says where macOS itself updates (System Settings, General, Software Update, or `softwareupdate --list`). See [Updating your system](updates.md).

## Scheduled updates

```sh
wb tools install brew-auto-updates
```

Runs `brew update` and then `brew upgrade` once a day, as your user, with no root. It does not use cron. Each platform gets its own scheduler.

| Host | What it writes | Schedule |
|---|---|---|
| Linux | `~/.config/systemd/user/workbench-brew-update.service` and `.timer` | `OnCalendar=daily`, up to an hour's random delay, `Persistent=true` |
| macOS | `~/Library/LaunchAgents/com.workbench.brew-update.plist` | Daily at 04:MM, where MM is fixed from this machine's name and recorded |

The files carry a marker line saying workbench wrote them. A file of the same name that workbench did not write is never changed. The installer stops and says so. Homebrew has to be installed first (`wb tools install brew`), and the command refuses to run as root, as Homebrew does. It needs a systemd user session on Linux.

| Variable | Values | Default |
|---|---|---|
| `BREW_AUTO_UPDATES_SCOPE` | `all` (update, then upgrade), `update-only` | `all` on first install, afterwards what was recorded |
| `BREW_AUTO_UPDATES_GREEDY` | `true` also upgrades casks that update themselves, `false` | `false` |
| `BREW_AUTO_UPDATES_CLEANUP` | `true` finishes with `brew cleanup`, `false` | `false` |

A rerun keeps the recorded values unless you set a variable. `update-only` with `GREEDY=true` is refused, because nothing would be upgraded.

```sh
wb tools install brew-auto-updates                              # daily update and upgrade
BREW_AUTO_UPDATES_CLEANUP=true wb tools upgrade brew-auto-updates
brew-auto-updates                                               # same as: brew-auto-updates status
brew-auto-updates off
```

### `brew-auto-updates`

```text
brew-auto-updates [status|off]
```

`status` shows whether it is on, with what settings, and when it runs next. `off` disables the timer or unloads the agent, and removes the files workbench wrote. Homebrew and what it installed are not touched.

| Exit status | Meaning |
|---|---|
| 0 | On. |
| 1 | Off. |
| 2 | Not available on this host. |

### Things to know

- **Logged out (Linux).** A systemd user timer runs while you are logged in. A run missed while you were logged out happens at your next login. To run when logged out too, run `loginctl enable-linger $USER` yourself. It is a system-wide setting, so workbench does not change it.
- **Casks that need a password.** The scheduled run never gains privileges (the unit has `NoNewPrivileges=yes`), so a cask whose upgrade needs an administrator password fails and is reported in the journal (`journalctl --user -u workbench-brew-update.service`) or, on macOS, in `~/Library/Logs/workbench-brew-update.log`. `brew-update` upgrades it when you run it.
- **Changing the time.** On Linux, run `systemctl --user edit workbench-brew-update.timer` and add an `OnCalendar=` line, with an empty `OnCalendar=` first to clear the daily one. That drop-in survives a rerun of the installer. On macOS the time is not a setting. Editing the plist works until the next `wb tools install brew-auto-updates` or `wb tools upgrade brew-auto-updates`, which writes the file again from what it recorded.
- **With `distro-update`.** Both can run. `distro-update` updates your system packages, Flatpak, Gear Lever AppImages and Homebrew when you run it. The timer only does Homebrew.

## What this module does not do

- Read a Brewfile.
- Uninstall Homebrew.
- Update macOS itself. `distro-update` prints where that happens.

## Uninstalling

Use Homebrew's own [uninstall script](https://github.com/Homebrew/install#uninstall-homebrew). `wb uninstall` leaves Homebrew installed, and its notes give the line that keeps it on `PATH`.

## Files and undoing it

| What | Where | Removed by |
|---|---|---|
| Homebrew | Its own prefix, such as `/opt/homebrew` or `/home/linuxbrew/.linuxbrew` | Homebrew's uninstall script |
| The scheduled update | The files in the table above | `brew-auto-updates off` |

## Related

- [Updating your system](updates.md): `distro-update`, which runs Homebrew too.
- [Automatic updates](auto-updates.md): unattended updates for the system packages.
- [Tools](https://github.com/GingerGraham/workbench-shell/blob/main/docs/tools.md) in workbench-shell: its macOS installers use Homebrew.
- [Reference](reference.md): every command and setting in this module.
