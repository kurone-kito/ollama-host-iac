# OpenClaw lab

Run as root on the upgraded host. Check the image user is UID/GID 1000
before starting. The lab has no published ports or host control socket.
Use the CLI inside the running container. Protect the state and token.

```sh
install -d -m 0700 /etc/ohi /var/lib/ohi
install -d -o 1000 -g 1000 -m 0700 /var/lib/ohi/{openclaw,auth}
(umask 077; set -C; echo "OPENCLAW_GATEWAY_TOKEN=$(openssl rand -hex 32)" > /etc/ohi/openclaw.env)
printf '%s\n' normal research > /etc/ohi/ohi-openclaw.enabled
server-mode research
podman logs ohi-openclaw
podman exec -it ohi-openclaw node dist/index.js configure
```

Use Ollama at `http://host.containers.internal:11434` for generation and
memory embeddings. Allow the AI bridge to reach that host port. Confirm
the game bridge cannot reach it using host firewall rules. Do not enter
personal data until isolation is verified. Start with a small model and
pull bge-m3 on the host for memory search. Check the model list with:

```sh
podman exec ohi-openclaw node -e "fetch('http://host.containers.internal:11434/api/tags').then(r=>r.json()).then(console.log)"
```

Restart the service after configuration. Test retrieval with a synthetic
note, recreate the container and repeat. Monitor memory during indexing.
Pin tested image digests in the Quadlets before production use.
