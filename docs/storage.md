# Second disk

A single disk works without any of these steps. With a second disk, the
host can keep Ollama model loading away from the Minecraft world, and
keep the backups on a different disk from the world they protect.

| Disk               | Contents                                      |
| ------------------ | --------------------------------------------- |
| System (256 GB)    | OS, containers, Minecraft world               |
| Secondary (128 GB) | Swap (8 GiB), backups (40 GiB), models (rest) |

If the secondary disk fails, the host still boots and Minecraft still
runs. Ollama and the backups do not start until the disk is replaced or
its fstab lines are removed. Models can be downloaded again.

`/tmp` is not part of this layout. Fedora keeps it in memory, so moving
it to a disk would add disk writes instead of spreading them.

## Setup

Select only the system disk in the installer. Then run these commands in
a root shell on the installed host. **They erase the secondary disk**, so
copy anything you need from it first. Compare the size and serial number
before setting `disk`.

```sh
lsblk -o NAME,SIZE,MODEL,SERIAL,MOUNTPOINTS
ls -l /dev/disk/by-id/
disk=/dev/disk/by-id/REPLACE_ME
```

```sh
sfdisk --wipe always --wipe-partitions always "$disk" <<'EOF'
label: gpt
size=8GiB, type=swap, name=ohi-swap
size=40GiB, type=linux, name=ohi-backups
type=linux, name=ohi-models
EOF
udevadm settle
mkswap -L ohi-swap "${disk}-part1"
mkfs.ext4 -L ohi-backups "${disk}-part2"
mkfs.ext4 -L ohi-models "${disk}-part3"
```

Set the existing data aside, then mount the new partitions.

```sh
systemctl stop ohi-backup.service ollama.service
for dir in /var/lib/ohi/backups /var/lib/ollama/models
do
  if [ -d "$dir" ]
  then
    mv "$dir" "$dir.old"
  fi
  mkdir -p "$dir"
done
cat >> /etc/fstab <<'EOF'
LABEL=ohi-swap    none                   swap nofail,x-systemd.device-timeout=10s 0 0
LABEL=ohi-backups /var/lib/ohi/backups   ext4 nofail,x-systemd.device-timeout=10s 0 2
LABEL=ohi-models  /var/lib/ollama/models ext4 nofail,x-systemd.device-timeout=10s 0 2
EOF
systemctl daemon-reload
mount -a
swapon -a
findmnt /var/lib/ohi/backups && findmnt /var/lib/ollama/models
swapon --show
```

Continue only when both mounts and the swap partition are listed. Copy
the old data back, fix the ownership and restart the services.

```sh
for dir in /var/lib/ohi/backups /var/lib/ollama/models
do
  if [ -d "$dir.old" ]
  then
    cp -a "$dir.old/." "$dir/"
  fi
done
chmod 0700 /var/lib/ohi/backups
chown ollama:ollama /var/lib/ollama/models
restorecon -RF /var/lib/ohi/backups /var/lib/ollama/models
systemctl start ollama.service ohi-backup.service
ollama list
```

Delete the two `.old` directories after checking the models and archives.

## Backup space

The sidecar keeps seven days of two-hourly archives, about 84 files. The
40 GiB partition therefore fits archives of up to roughly 450 MiB each.
Check with `df -h /var/lib/ohi/backups` as the world grows.
