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

## Restore a backup

This rewinds the world, including the Nether, the End, inventories and
advancements. The allowlist, operators, plugins and `server.properties`
stay as they are now. The current world is moved aside, not deleted.

These steps, and the reset and undo below, are for Paper 26.1 and newer,
which keeps every dimension inside `world`. Older versions, and archives
made with them, also have `world_nether` and `world_the_end` next to it.
Move and extract those two in the same way, or the dimensions will not
match.

Run every step in one root shell (`sudo -i`), because later steps use the
variables set earlier.

1. Choose an archive. `ls` shows local time, but the time in the file
   name is UTC (Japan time minus nine hours).

   ```sh
   ls -lt /var/lib/ohi/backups
   ```

2. Copy it aside, because each backup deletes archives older than seven
   days. Then check that it is readable. The last command must print
   `./world/level.dat` without an error.

   ```sh
   name=world-REPLACE_ME.tar.gz
   archive="/var/lib/ohi/$name"
   cp -a "/var/lib/ohi/backups/$name" "$archive"
   tar -tzf "$archive" ./world/level.dat
   ```

3. Back up the current state. Skip this if the game no longer starts.
   Continue once the new archive is listed.

   ```sh
   podman exec ohi-backup backup now
   ls -lt /var/lib/ohi/backups | head -n 3
   ```

4. Stop the game and the backups. Neither line may say `active`.

   ```sh
   systemctl stop ohi-backup.service ohi-minecraft.service
   systemctl is-active ohi-backup.service ohi-minecraft.service
   ```

5. Move the current world aside and extract the old one.

   ```sh
   old="/var/lib/ohi/old-worlds/$(date +%Y%m%d-%H%M%S)"
   install -d -m 0700 "$old"
   mv /var/lib/ohi/game/world "$old/"
   tar --numeric-owner -xpf "$archive" -C /var/lib/ohi/game ./world
   ```

6. Start the game, wait for `Done` in the log, then join and check. The
   backups start again by themselves.

   ```sh
   systemctl start ohi-minecraft.service
   journalctl -fu ohi-minecraft.service
   ```

VERSION must be the same as when the archive was made, or newer. A newer
version converts the world, and it cannot go back.

## Reset the world

This starts a new world. It removes everything built or collected,
including inventories, advancements and game rules. The allowlist,
operators, bans, plugins and settings stay. Plugins may keep their own
data about the old world under `/var/lib/ohi/game/plugins`.

1. Follow steps 3 and 4 of [Restore a backup](#restore-a-backup). To keep
   the old world for longer than seven days, also copy its archive out of
   `/var/lib/ohi/backups`.
2. To choose the seed, add a line such as `SEED=12345` to
   `/etc/ohi/game.env`. For a random seed after using a fixed one, leave
   the value empty (`SEED=`). Deleting the line keeps the last seed.
3. Move the world aside and start the game, which creates a new one.

   ```sh
   old="/var/lib/ohi/old-worlds/$(date +%Y%m%d-%H%M%S)"
   install -d -m 0700 "$old"
   mv /var/lib/ohi/game/world "$old/"
   systemctl start ohi-minecraft.service
   journalctl -fu ohi-minecraft.service
   ```

## Undo a restore or reset

Set `old` to the directory that holds the world you want back.

```sh
ls /var/lib/ohi/old-worlds
old=/var/lib/ohi/old-worlds/REPLACE_ME
systemctl stop ohi-backup.service ohi-minecraft.service
mv /var/lib/ohi/game/world "$old/world.undone"
mv "$old/world" /var/lib/ohi/game/
systemctl start ohi-minecraft.service
```

After a few days without problems, free the space by deleting that
directory under `old-worlds` and the copied archive.

## Recover on a new host

Archives also hold the server settings and plugin data, but not:

- **`/etc/ohi/game.env`**, which sets VERSION, WHITELIST and SEED. Copy
  it off the host whenever you change it. A new host starts with the copy
  from its ISO, which may name an older version.
- **`*.jar` files**, so plugins must be downloaded again.

1. Install the host, let the first boot finish and stop both services.
2. Copy the archive to the host and check it as described above.
3. Move the new world aside, then extract the whole archive by running
   the `tar` command from the restore steps without `./world`.
4. Put your saved `game.env` back at `/etc/ohi/game.env`. Without a saved
   copy, edit VERSION there to the version of the archived world or newer.
   An older server cannot open the world and may damage it.
5. Put the plugin files back into `/var/lib/ohi/game/plugins` and start
   the game.

Try this once in a separate VM before you need it.
