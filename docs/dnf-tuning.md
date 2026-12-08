# DNF tuning

This page covers `wb tools install dnf-tuning`, which makes DNF download packages in parallel. Read it on Fedora or another DNF 5 host when updates feel slow.

## The problem

DNF 5 downloads three packages at a time by default. On a fast connection, a large update spends most of its time waiting on single downloads. Raising the number is a one-line change in a DNF configuration file, but the usual place for it, `/etc/dnf/dnf.conf`, is a file you may already have edited, and one that package updates may touch.

`wb tools install dnf-tuning` writes the setting into its own file, and leaves yours alone.

## How it works

DNF 5 reads every file in `/etc/dnf/libdnf5.conf.d/`, and then reads `/etc/dnf/dnf.conf`. A value in `dnf.conf` wins over the same value in the folder. The installer writes one file there, `50-workbench.conf`:

```ini
[main]
max_parallel_downloads=10
```

The file starts with comments saying workbench wrote it, and how to remove it.

| Variable | Default | Meaning |
|---|---|---|
| `DNF_PARALLEL_DOWNLOADS` | `10` | Whole number from 1 to 20. DNF 5 defaults to 3. |
| `DNF_FASTESTMIRROR` | `false` | `true` adds `fastestmirror=True`. |

```sh
wb tools install dnf-tuning
DNF_PARALLEL_DOWNLOADS=6 wb tools install dnf-tuning
DNF_PARALLEL_DOWNLOADS=6 wb tools upgrade dnf-tuning
```

`fastestmirror` stays off unless you ask. It picks the lowest-latency mirror, not the fastest, and Fedora's metalink already orders mirrors by location. `deltarpm` is left out because Fedora stopped producing delta RPMs.

## What it does and does not do

- It runs as root, through `sudo` or `run0`, and only to create the folder and write that one file.
- It never edits `/etc/dnf/dnf.conf`. A value you set there wins, and the installer warns when it sees `max_parallel_downloads` or `fastestmirror` set there.
- Running it again rewrites the file only when the values changed. Otherwise it says `already applied`.
- On DNF 4, which has no such folder, it changes nothing and prints the line to run yourself: `sudo dnf config-manager --save --setopt=max_parallel_downloads=<n>`.
- It refuses on rpm-ostree hosts, and on anything that is not in the Fedora and RHEL family.
- A value outside 1 to 20, or one that is not a whole number, is refused before anything is written.

## Files and undoing it

| What | Where | Removed by |
|---|---|---|
| The setting | `/etc/dnf/libdnf5.conf.d/50-workbench.conf` | The command below |

```sh
sudo rm /etc/dnf/libdnf5.conf.d/50-workbench.conf
```

## Related

- [Updating your system](updates.md): `dnf-update` and `distro-update`.
- [Reference](reference.md): every installer and setting in this module.
