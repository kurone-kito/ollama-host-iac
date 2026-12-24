# Private Minecraft Java server

The server and its backups start on the first boot and stay up in both
server modes. Nothing needs to be enabled on the host.

## Settings

Create `game.env` on the builder, in the root of this repository, by
copying [game.env.example](../game.env.example). `build.sh` puts it into
the image as `/etc/ohi/game.env`. The example file itself is not
installed on the host. The build stops if EULA is not TRUE or VERSION is
missing.

To change a setting on an installed host, edit `/etc/ohi/game.env` as
root and run `systemctl restart ohi-minecraft.service`. Set PAPER_BUILD
there too if you want to pin one exact Paper build.

The image tag decides the Java version. This host uses `java25`, which
Paper 26.1 and newer needs. Paper 1.20 to 1.21.11 recommends Java 21, so
change the tag to `java21` if you stay on those. Back up the world before
moving to a newer version, because it cannot go back.

## First boot

The container images and the Paper server are not part of the ISO. The
host downloads them on the first boot, so it needs an internet connection
and a few minutes. If the network is not ready, it keeps retrying.

Follow the progress in a root shell. The containers belong to root, so
plain `podman images` without `sudo` shows an empty list.

```sh
systemctl status ohi-minecraft.service
journalctl -fu ohi-minecraft.service
podman images
```

The game is ready when the log shows `Done`. The first start also creates
the data directories and a random RCON password.

## Connecting

Players connect to port 25565 on the host's LAN address or its Tailscale
address. Only players in WHITELIST can join. Do not forward this port on
your router. Never publish RCON.

Hosts set up with an older version of this guide can remove the
forwarding with `tailscale serve --tcp=25565 off`.

## Stopping

Stop the game with `systemctl stop ohi-minecraft.service` before changing
data. An in-game `/stop` only restarts it. To keep it off across reboots,
run `systemctl mask --now ohi-minecraft.service`.

## Scheduled backups

The sidecar starts and stops with the game. The game stays online during
a backup, because the sidecar only pauses world saves. Archives are in
`/var/lib/ohi/backups`. See [storage.md](storage.md) to keep them on
another disk.

Wait until the game is ready. Before a stream run
`podman exec ohi-backup backup now`. Verify the archive and check the
logs for successful save resumption before stopping either service.
The sidecar uses its own two-hour schedule with seven days of retention.
Monitor free space, restrict access to archives containing credentials
and replicate them off-host. To turn backups off, run
`systemctl mask --now ohi-backup.service`.

## Restore drill

1. Check the archive with `tar -tf PATH`. Extract a trusted copy to
   an empty staging directory. Check level.dat and player data.
2. Use a separate VM with the matching server build and plugins.
   Confirm the directory layout and test a login before live recovery.
3. Stop ohi-minecraft.service and confirm both units have stopped.
   Rename the old game directory to an unused recovery path.
4. Put the staged data at /var/lib/ohi/game with the original ownership.
   Start the game, verify the world and check the sidecar logs.
   If validation fails, stop both and swap the original directory back.
