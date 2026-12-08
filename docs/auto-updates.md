# Automatic updates

This page covers `wb tools install auto-updates`, which turns on your distribution's own unattended updates, and `distro-auto-updates`, which shows what is running and turns it off. Read it when you want a machine to keep itself patched without you running `distro-update`.

## The problem

A server or a laptop you do not touch for weeks falls behind on security fixes. Every distribution ships a service for unattended updates, but each is a different package, with a different settings file, a different timer and a different idea of what "security only" means. Set up by hand, you have to know all of that for each distribution you run.

`wb tools install auto-updates` turns on the service your distribution already ships, writes its settings in one file that workbench creates and marks, and enables the timers. `distro-auto-updates` tells you the result in one place.

## How it works

It uses the distribution's own tool. Workbench adds no service of its own. The installer sets each one up like this:

| Host | Service | File workbench writes | Timer |
|---|---|---|---|
| Fedora 41+ (DNF 5) | `dnf5 automatic` (`dnf5-plugin-automatic`) | `/etc/dnf/automatic.conf` | `dnf5-automatic.timer` |
| RHEL, Rocky, AlmaLinux, CentOS Stream (DNF 4) | `dnf-automatic` | `/etc/dnf/automatic-workbench.conf`, and a drop-in `/etc/systemd/system/dnf-automatic.service.d/50-workbench.conf` | `dnf-automatic.timer` |
| Debian, Ubuntu, Pop!_OS | `unattended-upgrades` | `/etc/apt/apt.conf.d/52workbench-auto-updates` | `apt-daily.timer`, `apt-daily-upgrade.timer` |
| openSUSE Leap, Tumbleweed, Slowroll | `os-update` | `/etc/os-update.conf` | `os-update.timer` |

Each file starts with a line `Written by workbench-distro (wb tools install auto-updates).`, so workbench can tell its own file from yours.

The installer installs the package if it is missing, writes the file, and enables the timers that were off. It runs as root, through `sudo` or `run0`. It never edits a file it did not write. If a file of the same name exists without the marker, it stops, changes nothing, and prints the settings to set by hand.

## Choosing what and when

```sh
wb tools install auto-updates                                   # security only, never reboot
AUTO_UPDATES_SCOPE=all wb tools upgrade auto-updates            # switch to all updates
AUTO_UPDATES_REBOOT=when-needed wb tools upgrade auto-updates   # scope unchanged
```

| Variable | Values | Default |
|---|---|---|
| `AUTO_UPDATES_SCOPE` | `security`, `all` | `security` on first install, afterwards what was recorded |
| `AUTO_UPDATES_REBOOT` | `never`, `when-needed` | `never` on first install, afterwards what was recorded |

Each file carries a state line, so a rerun keeps the recorded values unless you set a variable. A bare `wb tools upgrade auto-updates` never changes the policy.

### What `security` and `all` mean

| Host | `security` | `all` |
|---|---|---|
| Fedora, RHEL family | `upgrade_type = security`: updates whose advisory is marked as a security fix | `upgrade_type = default`: every update |
| Debian | `Debian-Security` origins | Plus the release (point updates) and `-updates` |
| Ubuntu | `-security` pocket and ESM security | Plus the `-updates` pocket and ESM updates |
| Pop!_OS | Ubuntu `-security` and ESM security | Plus Ubuntu `-updates` and Pop's own release repository |
| openSUSE | `security` (`zypper patch --category security`), Leap only | `dup` on Tumbleweed and Slowroll, `up` on Leap |

- `all` means the distribution's own archives. Third-party apt repositories (Docker, vendor repositories, PPAs) are never added to the origin list. dnf has no such filter: it updates every enabled repository, the same as `dnf upgrade`.
- On Fedora, `security` installs updates whose advisory is marked as a security fix. Fixes shipped in ordinary bug-fix updates wait until you run `distro-update`.
- On Pop!_OS, `security` does not cover Pop's own repository (kernel, COSMIC, firmware), which has no security pocket. The installer warns about it.

### Reboots

`never` (the default) never reboots. `distro-reboot-required` still reports when one is due.

`when-needed` reboots after an update run that needs it: five minutes later on dnf and apt (`shutdown -r +5`). `os-update` has no delay setting: it asks `rebootmgr` when that is running, and reboots at once otherwise. `when-needed` is not available on WSL, where a reboot stops the distro and Windows owns the kernel.

### When it runs

On the distribution's own timer schedule. `dnf5-automatic.timer` runs daily around 06:00 with up to an hour's random delay. That timer is `Persistent`, so a run missed while the machine was off, or the WSL distro was stopped, happens at the next start. apt's two timers and `os-update.timer` have their own schedules. To change the time, override the timer:

```sh
sudo systemctl edit dnf5-automatic.timer   # or dnf-automatic.timer, apt-daily-upgrade.timer, os-update.timer
```

```ini
[Timer]
OnCalendar=
OnCalendar=*-*-* 03:00
```

GNOME Software and KDE Discover have their own automatic updates. They are separate. Running both is harmless but redundant.

## `distro-auto-updates`

```text
distro-auto-updates [status|off]
```

```sh
distro-auto-updates          # the same as: distro-auto-updates status
distro-auto-updates off
```

`status` shows the backend and whether its package is installed, who owns the configuration file, the scope and reboot setting (from workbench's file), the timer, its next and last run, and `on` or `off`. It never asks for root.

| Exit status | Meaning |
|---|---|
| 0 | On. |
| 1 | Off. |
| 2 | This host has no supported service, or `systemctl` cannot be read. |

On apt, `on` means `APT::Periodic::Unattended-Upgrade` is set and `apt-daily-upgrade.timer` is enabled, whoever set them. On Ubuntu, the distribution's own default shows up as `distribution default (20auto-upgrades)`.

`off` disables only the timers workbench enabled and removes only the files workbench wrote. It leaves behind:

- the package. It prints the command to remove it.
- timers that were already on before workbench. They keep running with the package's own settings.
- on Ubuntu, the distribution's own default, which still installs security updates. `off` says so and prints `sudo dpkg-reconfigure -plow unattended-upgrades`.

## Refused

| Host | Why, and what to use |
|---|---|
| Arch family, including Omarchy | Arch does not support unattended upgrades: some updates need manual steps announced on archlinux.org/news. Use `distro-update`. |
| Linux Mint | Update Manager has its own automatic updates. |
| Other Debian derivatives | Their archive origins are not known to workbench. |
| rpm-ostree (Fedora Atomic) | Set `AutomaticUpdatePolicy=stage` in `/etc/rpm-ostreed.conf` and enable `rpm-ostreed-automatic.timer`, or use the software centre. |
| Containers | Recreate the container from a newer image. |
| No systemd running, including WSL without systemd | Every backend is a systemd timer. On WSL, set `[boot]` `systemd=true` in `/etc/wsl.conf`. |
| WSL with `AUTO_UPDATES_REBOOT=when-needed` | Use `never`. |
| Tumbleweed, Slowroll with `security` | Rolling releases ship fixes as new snapshots, not security patches. Use `all`. |
| CentOS Stream with `security` | Stream publishes no security advisories, so `security` would install nothing. Use `all`. |
| DNF 4 older than 4.15 with `when-needed` | Its `dnf-automatic` cannot reboot by itself. Use `never`. |

## Trying it without waiting for the timer

```sh
sudo systemctl start dnf5-automatic.service     # then: journalctl -u dnf5-automatic.service
sudo unattended-upgrade --dry-run --debug       # apt
```

SUSE and DNF 4 have been tested with stand-in commands only, not on a real host.

## Files and undoing it

| What | Where | Removed by |
|---|---|---|
| The settings file | The "File workbench writes" column above | `distro-auto-updates off` |
| The timers workbench enabled | systemd | `distro-auto-updates off` |
| The service package | Your package manager | You. `off` prints the command. |

For updating Homebrew on a schedule, see [Homebrew](homebrew.md#scheduled-updates).

## Related

- [Updating your system](updates.md): `distro-update`, and `distro-reboot-required`.
- [Homebrew](homebrew.md): a daily Homebrew update, as you.
- [Reference](reference.md): every command and setting in this module.
