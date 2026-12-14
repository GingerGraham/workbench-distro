# Updating your system

This page covers `distro-update`, the update command for each distribution family, how a reboot is detected, and `distro-info`. Read it when you want one command that brings a machine up to date, whichever distribution it runs.

## The problem

You use more than one distribution, or you move between them. A Fedora laptop updates with `dnf`, a Debian server with `apt-get`, an Arch desktop with `pacman`, and a Mac with Homebrew. Each needs a different command, different follow-up steps, and a different way of asking whether you now have to reboot. You also have Flatpak apps, AppImages and perhaps Homebrew on the same machine, and they update separately.

`distro-update` is one command that runs the right updater for this machine, then Flatpak, then Gear Lever AppImages, then Homebrew, and tells you if a reboot is due.

## How it works

Workbench sorts each Linux distribution into a **family**, and each family has its own updater:

| Family | Includes | Updater |
|---|---|---|
| rhel | Fedora, RHEL, Rocky, AlmaLinux, CentOS Stream | `dnf-update` |
| debian | Debian, Ubuntu, Pop!_OS, Linux Mint | `apt-update` |
| arch | Arch, Manjaro, EndeavourOS, Garuda, Omarchy | `pacman-update` |
| suse | openSUSE Leap, Tumbleweed and Slowroll, SLES | `zypper-update` |

`distro-update` picks the updater for your family and runs it. If the updater fails, it stops with that exit status, and does not run Flatpak, Gear Lever or Homebrew. Then, in order:

1. `flatpak update -y --noninteractive`, if Flatpak is installed. A failure here warns, and the exit status stays 0, because the system packages did update.
2. `gearlever-update`, when [workbench-desktop](https://github.com/GingerGraham/workbench-desktop) is installed and Gear Lever is installed. It updates every AppImage Gear Lever manages that has an update waiting, including ones you integrated yourself. A failure, or an app that is running and was skipped, warns and leaves the exit status at 0. See [AppImages through Gear Lever](https://github.com/GingerGraham/workbench-desktop/blob/main/docs/appimages.md#updating). Without Gear Lever it prints nothing.
3. [Homebrew](homebrew.md), if it is installed. A failure here also warns and leaves the exit status at 0.
4. If a reboot is recommended, a warning saying so. When none is due, it prints nothing.

The updaters run as you and ask `sudo` for root at each step. Where `sudo` is not available to you they use `run0`, and warn you that `run0` does not remember your password, so it may ask at every step. When you are already root they add nothing.

The routine updaters run without asking you anything. `--ask` turns that off, so each step asks for confirmation. Release upgrades are different. They always need a terminal and a typed word before the step that cannot be undone. See [Release upgrades](release-upgrades.md).

## Commands

### `distro-update`

```text
distro-update [--no-flatpak] [--no-appimages] [--no-brew]
```

```sh
distro-update                 # the system, Flatpak, Gear Lever AppImages, then Homebrew
distro-update --no-flatpak
distro-update --no-appimages  # leave Gear Lever AppImages out
distro-update --no-brew       # leave Homebrew out
```

On macOS it updates Homebrew and nothing else, because macOS updates itself elsewhere. It then prints where: System Settings, General, Software Update, or `softwareupdate --list`. `--no-flatpak` and `--no-appimages` have no effect on macOS. With `--no-brew` there is nothing to do, and it says so. Without Homebrew, it stops and tells you to run `wb tools install brew`.

On a Linux family with no updater, or when the updater command is missing, it stops with `no updater for this system`.

### `dnf-update`

```text
dnf-update [--ask] [--clean]
```

Fedora and the rest of the rhel family. It runs `dnf upgrade --refresh`, then `dnf autoremove`. `--clean` adds `dnf clean packages`. If the upgrade fails, autoremove is skipped.

On an rpm-ostree host, such as Fedora Atomic, it refuses and tells you to use `rpm-ostree upgrade`. `yum`-only hosts are not handled.

### `apt-update`

```text
apt-update [--ask] [--full]
```

The debian family. It runs `apt-get update`, then `apt-get upgrade`, then `apt-get autoremove` and `apt-get autoclean`. `--full` uses `full-upgrade` instead of `upgrade`, which may install or remove packages to resolve dependencies. If `update` fails, nothing is upgraded. If the upgrade fails, autoremove is skipped.

### `pacman-update`, `yay-update`, `paru-update`

```text
pacman-update [--ask]
yay-update [--ask]
paru-update [--ask]
```

The arch family.

- `pacman-update` runs `pacman -Syu`. If `paccache` is installed, it then trims the package cache, keeping three versions of each package. A `paccache` failure only warns.
- `yay-update` and `paru-update` run `yay -Syu` and `paru -Syu`, which update repository packages and the AUR packages you installed yourself. They ask for root themselves.
- Without `--ask` they answer yes to the transaction.

`yay-update` and `paru-update` do not check `WORKBENCH_ALLOW_AUR`. That setting only governs whether workbench's own installers may add AUR packages. See [Password managers](https://github.com/GingerGraham/workbench-security/blob/main/docs/password-managers.md#aur-packages-on-arch) in workbench-security.

**Omarchy.** A plain `pacman -Syu` can skip the configuration migrations that Omarchy runs. On an Omarchy host, all three commands say they are handing over, and run Omarchy's own updater instead: `omarchy update -y`. If only the `omarchy-update` command it is built on is installed, they run `omarchy-update -y`. On an Arch system with neither command, they run `pacman`, `yay` or `paru` as usual. With `--ask` the `-y` is left off, and Omarchy asks for its own confirmation. Omarchy's updater covers its system packages, AUR packages, firmware, and its mise-managed tools, so workbench does not run `mise` separately.

`distro-update` then carries on as on any other family: Flatpak, Gear Lever AppImages, Homebrew, and the reboot advice. Omarchy's updater may itself ask to restart services or reboot when it finishes. That is Omarchy's own prompt, and it comes before the Flatpak and Gear Lever steps.

### `zypper-update`

```text
zypper-update [--ask] [--clean]
```

The suse family. It runs `zypper refresh`, then `zypper dup` on Tumbleweed and Slowroll, or `zypper update` on Leap. `--clean` adds `zypper clean -a`. `--ask` removes `--non-interactive`.

The openSUSE update path has been tested in a container only. `opensuse-release-upgrade` has not been tested on a real host.

### `distro-reboot-required`

```text
distro-reboot-required
```

Tells you whether a reboot is recommended. It prints `yes` with the reason, `no`, or `unknown` with why it cannot tell. It also sets the exit status, so you can use it in a script:

| Exit status | Meaning |
|---|---|
| 0 | A reboot is recommended. |
| 1 | No reboot is needed. |
| 2 | It cannot tell. |

```sh
distro-reboot-required && echo "reboot"
```

It never asks for root. How it decides depends on the family:

| Family | It looks at |
|---|---|
| rhel | `dnf needs-restarting` on DNF 5, or `dnf needs-restarting -r` on DNF 4. It runs as you, because running it under `sudo` is unreliable on DNF 5. Fedora does not create `/var/run/reboot-required`, which is a Debian and Ubuntu convention. |
| debian | Whether `/var/run/reboot-required` exists. It lists the packages that asked for it, when the system records them. |
| arch | Whether the running kernel's module folder under `/usr/lib/modules` is gone, which means the kernel was replaced. On WSL it always answers no. |
| suse | `zypper needs-rebooting`. |

If `dnf needs-restarting` is missing, the command exits 2 and names the package to install: `dnf5-plugins` on DNF 5, `dnf-plugins-core` on DNF 4. On rpm-ostree it exits 2, and says `rpm-ostree status` shows a pending deployment.

### `distro-info`

```text
distro-info
```

Prints what workbench detected about this system, for a bug report. It needs no root and makes no network request.

```text
family: rhel
id: fedora
version_id: 45
wsl: no
container: no
rpm-ostree: no
systemd running: yes
dnf: 5
```

`version_codename` and `variant_id` appear when your distribution defines them. `wsl_distro_name` appears on WSL. `dnf` appears on the rhel family only, and reads `5`, `4` or `not installed`.

## What it does not do

- It does not update macOS itself.
- It does not handle `yum`-only hosts.
- It does not run release upgrades. See [Release upgrades](release-upgrades.md).
- It does not run in the background. For that, see [Automatic updates](auto-updates.md).

## Related

- [Release upgrades](release-upgrades.md): moving to the next version of your distribution.
- [Automatic updates](auto-updates.md): letting the machine update itself.
- [Homebrew](homebrew.md): `brew-update`, and what `distro-update` does with Homebrew.
- [Reference](reference.md): every command and setting in this module.
- [workbench-desktop](https://github.com/GingerGraham/workbench-desktop): installs Flatpak and Gear Lever, which `distro-update` updates.
