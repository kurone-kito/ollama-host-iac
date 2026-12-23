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
