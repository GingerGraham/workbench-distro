# Release upgrades

This page covers moving a machine to the next version of its distribution: which distributions are supported, what each command does step by step, and what is refused. Read it before you upgrade Fedora, Debian, Ubuntu, Pop!_OS or openSUSE Leap.

## The problem

An update installs newer packages inside the release you already run. A **release upgrade** moves you to the next release of the distribution, for example Fedora 44 to 45 or Debian 12 to 13. It is a larger step. Each distribution has its own documented way to do it, with preparation before and clean-up after, and getting a step wrong can leave a machine that will not boot.

`distro-upgrade` calls the right command for your distribution. Each of those commands does the preparation, shows you what is about to change, and asks you to type a word before the step that cannot be undone.

## How it works

Every release-upgrade command follows the same shape:

1. It refuses on a container, because a container is recreated from a newer image and not upgraded. Updates still work in containers.
2. It needs a terminal, so there is always someone to ask.
3. It brings the current release fully up to date.
4. It stops if that needs a reboot. You reboot, then run the command again.
5. It prepares the upgrade without changing the running system, where the distribution allows that.
6. It asks you to type a word before the step that cannot be undone. Anything else stops, and says `Nothing was changed`, or what was.

`distro-upgrade` takes any arguments and passes them to the command for your distribution.

| Your distribution | `distro-upgrade` runs |
|---|---|
| Fedora | `fedora-release-upgrade` |
| Debian | `debian-release-upgrade` |
| Ubuntu | `ubuntu-release-upgrade` |
| Pop!_OS | `pop-release-upgrade` |
| openSUSE Leap | `opensuse-release-upgrade` |
| Arch, Manjaro, EndeavourOS, Garuda, Omarchy, Tumbleweed, Slowroll | Nothing. They are rolling releases with no next release. It says so and points to `distro-update`. |
| RHEL, CentOS Stream, Rocky, AlmaLinux, SLES | Nothing. It refuses, and tells you to follow the vendor's in-place upgrade documentation. |
| Anything else | It refuses. |

### What is refused

- Major-version upgrades of RHEL, Rocky, AlmaLinux and CentOS Stream (Leapp or ELevate), SLES, and Fedora Atomic rebases. `distro-upgrade` says so on those hosts.
- Any release upgrade inside a container.
- Any release upgrade on an rpm-ostree host. Fedora's command refuses and names `rpm-ostree rebase`.
- Skipping releases, and going backwards.

## Fedora

```text
fedora-release-upgrade <release>
fedora-release-upgrade --post [--from <release>]
```

```sh
fedora-release-upgrade 45
fedora-release-upgrade --post
```

`<release>` can also be given as `-v <release>` or `--version <release>`.

It upgrades by at most two releases, and never backwards. In order:

1. Brings the current release fully up to date with `dnf upgrade --refresh`. If that needs a reboot, it stops.
2. On DNF 4, installs `dnf-plugin-system-upgrade`. On DNF 5 the feature is built in.
3. Downloads the new release's packages with `dnf system-upgrade download`. The running system is not changed.
4. Records the release you came from and the one you are going to, in `~/.local/state/workbench-distro/fedora-upgrade`, so `--post` knows them.
5. Warns that the machine will reboot, install, and reboot again, often for 20 to 60 minutes, and asks you to type `reboot`.

If you type anything else, the download is kept, and it prints the commands to reboot into it later, or to delete it.

### After the upgrade: `--post`

```sh
fedora-release-upgrade --post
fedora-release-upgrade --post --from 44
```

Run it once the new release is running. It reads the release you came from from the file above. If that file is missing, give `--from`. It stops if the system is not on the release the upgrade was heading for, or if more than one version of `fedora-release-common` is installed, which is the sign of an interrupted upgrade. In that case, restore your backup or run the upgrade again.

Then it:

1. Installs `rpmconf` and `remove-retired-packages`.
2. Runs `rpmconf -a`, which asks you what to do with each changed configuration file.
3. Runs `remove-retired-packages`, for the release you came from.
4. Lists packages installed in more than one version, and packages no enabled repository provides. It never removes either list for you. On DNF 5, `dnf remove --duplicates` is not supported, and it says so instead of printing a command that fails.
5. Runs `dnf autoremove`, which asks.

### On WSL

The offline upgrade is staged as usual, but WSL does not restart. The upgrade runs as `dnf5-offline-transaction` the next time the distro starts. WSL stops an idle distro about 15 seconds after the last session closes, which interrupts the upgrade part-way. So:

1. Back up before staging. The download is kept, so you can stop, back up and run the command again. From PowerShell: `wsl --terminate <name>`, then `wsl --export <name> C:\wsl\<name>-fedora-<release>.tar`.
2. Type `stage` to stage it.
3. From PowerShell: `wsl --terminate <name>`, then `wsl -d <name> -u root -- journalctl -f -o cat -u dnf5-offline-transaction`. Keep that window open and do not let Windows sleep. It returns when the upgrade finishes.
4. Inside the distro: `fedora-release-upgrade --post`.

It needs DNF 5 and systemd (`[boot]` and `systemd=true` in `/etc/wsl.conf`). `dnf distro-sync --releasever=N` is not offered, because it is not a supported method and failed in testing.

## Debian

```text
debian-release-upgrade <codename|number> [--disable-third-party]
```

```sh
debian-release-upgrade trixie
debian-release-upgrade 13 --disable-third-party
```

It is for Debian itself. On Ubuntu or Pop!_OS it names the right command. It supports starting from Debian 12 (bookworm), and the release you name must be the next one: 13 (trixie) from 12, 14 (forky) from 13, and 15 (duke) from 14. It needs `curl`. `testing` and `sid` are not handled.

The target must already be `stable`. It fetches `dists/<name>/Release` from your official archive and refuses unless it says `Suite: stable`. Before release day the suite reads `testing`.

### Checks before anything changes

It then checks, and stops at the first problem:

1. Brings the current release to its latest point release (`apt-get update`, `apt-get upgrade`).
2. A reboot is not pending.
3. `dpkg --audit` reports no broken packages.
4. `apt-mark showhold` lists no held packages. Release them with `apt-mark unhold`.

### What it rewrites

It rewrites `/etc/apt/sources.list`, `sources.list.d/*.list` and `sources.list.d/*.sources`, but only:

- **Official entries.** Every URI is `http` or `https`, and its path is `/debian` or `/debian-security`, or the same behind a caching proxy (`http://cache:3142/deb.debian.org/debian`). `<old>`, `<old>-updates`, `<old>-security`, `<old>-backports` and `<old>-proposed-updates` move to the same name on `<new>`. A path that merely ends in `/debian`, such as `download.docker.com/linux/debian`, is a vendor, not the archive.
- **Third-party entries naming the old release are left unchanged and reported.** `--disable-third-party` disables them instead: `Enabled: no` in a deb822 stanza, or a `# disabled by workbench-distro (...)` comment prefix on a one-line entry. They are never rewritten, because a vendor may not publish the new release on release day.
- `cdrom:` entries are never changed. `stable` and `oldstable` entries follow the archive on their own and are reported.
- Comments, blank lines, spacing, options and inline key blocks are kept byte for byte.

It shows a `diff -u` of every changed file and asks you to type `upgrade`. If no official entry names the old release, it stops, because there is nothing to rewrite.

### The upgrade

Backups and a `RESTORE.txt` with the exact `cp` commands go to `/var/backups/workbench-distro/apt-sources-<old>-to-<new>-<UTC time>/`. Then it runs `apt-get update`, `apt-get upgrade` and `apt-get full-upgrade`, interactively, so `dpkg` can ask about configuration files. Then `apt-get autoremove`, and a list of packages no longer in any repository, for you to review.

If a step fails, it does **not** restore the old sources, because that makes a half-upgraded system worse. It prints the commands to resume (`apt-get -f install`, then `apt-get full-upgrade`) and where the restore commands are.

An SSH session outside `tmux` or `screen` gets a warning, because a dropped connection mid-upgrade is the commonest way to break one.

## Ubuntu

```text
ubuntu-release-upgrade [<version>]
```

```sh
ubuntu-release-upgrade
ubuntu-release-upgrade 26.04
```

Ubuntu can only upgrade to the release it offers. The `<version>` is a check: if Ubuntu offers a different release, the command refuses.

1. Runs `apt-get update` and `apt-get full-upgrade -y`. If that needs a reboot, it stops.
2. Installs `update-manager-core` if `do-release-upgrade` is missing.
3. Asks `do-release-upgrade -c` which release is offered. If none is, it says so, and shows the `Prompt` setting in `/etc/update-manager/release-upgrades`. `lts` only offers the next LTS, and only once its first point release is out. `never` offers nothing.
4. Asks you to type `upgrade`, then runs `do-release-upgrade` interactively, so `dpkg` can ask about configuration files.

On WSL, if the upgrade ends by asking to reboot, run `wsl --terminate <name>` from Windows and start the distro again.

## Pop!_OS

```text
pop-release-upgrade
```

Pop!_OS offers one next release, so there is no target. It needs `pop-upgrade`.

1. Runs `apt-get update` and `apt-get full-upgrade -y`. If that needs a reboot, it stops.
2. Refreshes the recovery partition with `pop-upgrade recovery upgrade from-release`. A host with no recovery partition fails here and can go on. A full or broken partition cannot, so read the message. If it fails, it asks you to type `continue`.
3. Asks you to type `upgrade`, then runs `pop-upgrade release upgrade`.

## openSUSE Leap

```text
opensuse-release-upgrade [--dry-run]
```

1. Runs `zypper refresh` and `zypper update`. If that needs a reboot, it stops.
2. Installs `opensuse-migration-tool`.
3. Asks you to type `upgrade`, then runs the tool. The tool lists the supported targets and you pick one.

`--dry-run` is passed to the tool, which shows what it would do without changing anything. It does not ask you to type `upgrade`.

This command has not been tested on a real host. Tumbleweed and Slowroll are rolling releases and have no release upgrade.

## Related

- [Updating your system](updates.md): routine updates, and reboot detection.
- [Automatic updates](auto-updates.md): letting the machine update itself between releases.
- [Reference](reference.md): every command in this module.
