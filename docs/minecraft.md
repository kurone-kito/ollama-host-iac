# Private Minecraft Java server

After upgrading memory, run these commands in a root shell. Review the
Minecraft EULA yourself. Only set EULA to TRUE if you agree. Create
a root-owned game.env with mode 0600. Set EULA, VERSION, PAPER_BUILD
and WHITELIST (comma-separated player names) on separate lines.
Select a Paper release compatible with Java 21. Keep the exact build
and image digest with your recovery records.

```sh
install -d -m 0700 /etc/ohi /var/lib/ohi /var/lib/ohi/game
openssl rand -hex 32 | tr -d '\n' | podman secret create ohi-rcon -
printf '%s\n' normal streaming > /etc/ohi/ohi-minecraft.enabled
server-mode normal
podman logs ohi-minecraft
```

Generate the secret once. The game container initializes its own data
directory. Only loopback TCP 25565 is published. For a private tailnet
with access policies already tested, use Tailscale Serve in TCP mode
to forward to 127.0.0.1:25565. Never forward RCON. Confirm an invited
player can connect and cannot reach Ollama. Check the allowlist before
inviting players. Stop the game before changing versions or data.

## Scheduled backups

As root, prepare storage and opt in. Start the sidecar manually if the
game is already running. Future game starts pull it in automatically.

```sh
install -d -m 0700 /var/lib/ohi/backups
touch /etc/ohi/backup.on
systemctl start ohi-backup.service
podman logs ohi-backup
```

Wait until the game is ready. Before a stream run
`podman exec ohi-backup backup now`. Verify the archive and check the
logs for successful save resumption before stopping either service.
The sidecar uses its own two-hour schedule with seven days of retention.
Monitor free space, restrict access to archives containing credentials
and replicate them off-host. Removing backup.on only affects future starts.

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
