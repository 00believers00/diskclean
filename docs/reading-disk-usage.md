# Reading disk usage correctly

[ไทย](reading-disk-usage.th.md) | **English**

Before you delete anything, make sure the numbers you are looking at mean what you think they mean. macOS has several places where the obvious tool lies to you. Everything below is verified on an Apple Silicon Mac running APFS.

## 1. `df -h /` lies

On modern macOS the system lives on a sealed, read-only volume, and your data lives on a separate one.

```bash
df -h /                      # ~13Gi used - just the sealed system volume
df -h /System/Volumes/Data   # ~250Gi used <- this is the real number
```

Always measure free space on `/System/Volumes/Data`.

## 2. Sparse files: `ls` and `du` disagree - trust `du`

Some files (Docker's disk image is the classic one) claim a huge size but only occupy the blocks that were actually written.

```bash
ls -lh ~/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw   # 60G (apparent)
du -sh ~/Library/Containers/com.docker.docker/Data/vms/0/data/Docker.raw   # 9.3G <- real
```

## 3. `du` can overcount (hardlinks)

`npm` and `pnpm` use hardlinks heavily, so the `du` totals of several folders can add up to more than what is really on disk. To know how much a cleanup really gave back, diff `df` instead:

```bash
df -g /System/Volumes/Data            # note the number before
# ... delete things ...
df -g /System/Volumes/Data            # subtract: that is the real gain
```

In one run, `du` reported ~16 GB for a Flutter + Node cleanup but `df` moved only ~12 GB. The difference was hardlinked files `du` had counted several times (the npm cache had been cleared first, so files linked to each other were counted more than once).

## 4. Space you cannot see without root

Some folders are invisible to a normal `du`. Give your terminal **Full Disk Access** first (System Settings -> Privacy & Security -> Full Disk Access), then:

```bash
sudo du -sh -x /System/Volumes/Data/* 2>/dev/null | sort -rh | head -20
du -sh ~/.Trash ~/Library/Mail ~/Library/Messages ~/Pictures/*.photoslibrary 2>/dev/null
```

## 5. APFS snapshots hold the blocks of "deleted" files

If you deleted a lot and free space did not move, a local snapshot (usually Time Machine) is probably still referencing those blocks.

```bash
tmutil listlocalsnapshots /          # only the header line "Snapshots for disk /:" means none exist
sudo tmutil deletelocalsnapshots /
```

## 6. Separate APFS containers

The iOS Simulator runtime image (16 GB of a 19 GB `CoreSimulator` folder in one measurement) is mounted from a different APFS container, so `du` inside your home folder never sees it:

```bash
diskutil list
du -sh /Library/Developer/CoreSimulator
```

Look at `/Library/Developer`, not only `~/Library/Developer`.
