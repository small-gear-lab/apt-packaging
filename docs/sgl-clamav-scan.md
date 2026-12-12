# sgl-clamav-scan: the ClamAV scans of this machine

The scan scripts and the two systemd timers that used to live in `/usr/local` (hand-written, root-owned), as a package.

| Suite | Version | What |
|---|---|---|
| `stable` | `1.0~smallgearlab1` | `Architecture: all`; shell scripts and units; `Depends: clamav, clamav-daemon, clamav-freshclam, ...`, `Recommends: chatwork-cli` |

| Command / unit | When | What |
|---|---|---|
| `clamav-weekly-scan` (`clamav-weekly-scan.timer`) | Saturday 03:00 | `/home` and `/tmp`, minus the exclude lists |
| `clamav-monthly-deps-scan` (`clamav-monthly-deps-scan.timer`) | Monday to Friday 12:30 | the dependency caches of the user (npm, cargo, gradle, ...); only files whose ctime is newer than the last run, a full pass every 85 days (`FORCE_FULL=1` forces one). The name says "monthly" for historical reasons |
| `clamav-full-scan` | by hand | `clamscan` over `/` |
| `clamav-notify-chatwork` | called by the three | `cw send clamav-report ...`; without `cw` it only logs |

The lists of files go to clamd (`clamdscan --fdpass`, several jobs in parallel; files over clamd's 25 MB to `clamscan`; files over 1 GB are listed
as skipped). Logs: `/var/log/clamav/*-scan*.log`; state of the dependency scan: `/var/lib/clamav-scan/`.

## Per-machine settings (not in the package)

- `/etc/sgl-clamav-scan/scan.conf` (optional, plain sh): `SCAN_USER` (default: the user with uid 1000), `SCAN_ROOTS`, `SCAN_JOBS`, `NOTIFY`.
- What is not scanned: the shipped `/usr/share/sgl-clamav-scan/exclude-{dir,file}.re` (tool caches, `.git`, `node_modules`, ...) plus every `*.re` in
  `/etc/sgl-clamav-scan/exclude-dir.d/` and `exclude-file.d/` (regular expressions on the whole path, one per line). The machine's own entries
  (NAS mounts, photo folders, big archives) are there, which is why they are not in this repository.
- `clamd` itself is configured outside the package: `/etc/clamav/clamd.conf` (`MaxFileSize 25M`, `LocalSocketMode 666`, ...) and the drop-in
  `/etc/systemd/system/clamav-daemon.service.d/extend.conf` (creates `/run/clamav` before start).

The timers are switched on at the first install (`systemctl enable --now`). The services have no `HOME`: `lib/config.sh` takes it from `SCAN_USER`.
