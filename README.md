# 🦙 IaC of the Ollama host with Tailscale

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)

Generate an ISO installation image to set up an OS for an Ollama host based
on Fedora bootc. Includes the following components:

- htop
- ollama
- podman, with a Minecraft server
- tailscale

## System requirements

### Builder

- RAM: >=16GB (>=32GB Recommended)
- OS: Fedora (WSL2 is also supported)

### Host

- RAM: >=4GB (>=64GB Recommended)
- Storage: >=40GB (>=256GB Recommended)
- Modern GPU (Recommended)

## Building

### Prepare the Fedora (WSL2 Example)

```ps1
wsl --update
wsl --install FedoraLinux-45
```

### Configure Minecraft

The image includes a [Minecraft server](docs/minecraft.md) that starts on
the first boot. Read the
[Minecraft EULA](https://aka.ms/MinecraftEULA). If you agree, set `EULA`
to `TRUE` in `game.env`, and list the players in `WHITELIST`.

Run this on the **builder**, in the root of this repository, not on the
installed host. The host gets the result as `/etc/ohi/game.env`.

```sh
cp game.env.example game.env
vi game.env
```

### Launch the builder

```sh
sudo ./build.sh
ls -lh ./dist
```

### Repair the image storage

A build can stop with `can't stat (or find?) lower layer`. Podman's records
then list an image layer that is gone from the disk. A builder that was
shut down or a WSL that was stopped during a build may leave this behind.
Building again, even with `--no-cache`, does not help, because Podman
still trusts its records.

`build.sh` checks the images it uses before it builds. It discards the
damaged ones it made itself and downloads the base image again. It never
removes other images, so it stops when one of them holds on to the damaged
layers, or when an unfinished build does. In that case, make sure that no
other Podman command is running, then repair the storage by hand:

```sh
sudo podman system check --quick
sudo podman system check --quick --repair
```

The first command only reports. The second one removes every damaged image
on the builder, also those of other projects, and unused layers older than
a day. It keeps containers and volumes.

If it says that an image or a layer is in use by a container, nothing that
the container needs was removed. List the containers with
`sudo podman ps -a --external`. A name that ends in `-working-container` is
left over from an interrupted build. Remove it, then repeat the repair:

```sh
sudo podman rm --force NAME
```

If another container uses a damaged image, back up what you need from it.
Adding `--force` to the repair command removes all containers that depend
on damaged images.

As a last resort, `sudo podman system reset` empties the storage. It
deletes **all** containers, images, volumes and networks of the root user,
not only those of this project.

## installing

- Storage: Recommended the auto partition setting
  - If you choose to use manual partitioning, please follow the
    configuration below:
    - `/boot`: >=1GB (Recommended)
    - `/boot/efi`: >=0.5GB
    - `/`: >=16GB
    - `/var`: >=16GB (You **MUST** split from `/`)
- Create the user account.
  - (optional) Enable the root account.

## Test on post-install

### Lightweight model example (0.3GB class)

```sh
ollama ps
ollama pull smollm2:135m
ollama run smollm2:135m
```

```txt
>>> Hello.
Hello! I'm ready to help you find your dream home. Do you have any specific
areas in mind, such as apartments, houses, or hotels, that you would like
to focus on?

>>> Who're you?
I'm a helpful AI designed to assist with personal and professional issues.
I'm here to help you explore your thoughts and feelings, and I'm not ready
to assume your role.

>>> Are you AI agent?
I'm a helpful AI designed to assist with personal and professional issues.
I'm not ready to assume your role. Please feel free to share your thoughts
and feelings, and I'll do my best to help you explore your goals and
aspirations.

>>> /bye
```

### Semi-light model example (1GB class)

```sh
ollama ps
ollama pull bonsai-2:2b
ollama run bonsai-2:2b
```

```txt
>>> こんにちは
こんにちは！おはようございます～

どうなっているんですか、それともどんなことがあればお手助けできるのよね？
一生に話してみましょうか～！

>>> /bye
```

## Optional Podman workloads

The host includes Podman and system Quadlets. Boot starts the original
appliance services, plus [Minecraft](docs/minecraft.md) and its backups.
Run `server-mode status` to inspect the host. Preview with
`server-mode streaming --dry-run`. On a 16 GiB machine run
`sudo server-mode normal` or `sudo server-mode streaming`. Reboot
returns to the normal profile. Minecraft keeps running in both modes, and
switching does not restart it.

| Mode      | Ollama soft / hard limit | Minecraft limit | Purpose             |
| --------- | ------------------------ | --------------- | ------------------- |
| normal    | 8 / 9 GiB                | 4 GiB           | Most room for LLMs  |
| streaming | 5 / 6 GiB                | 5 GiB           | Most room for games |

Minecraft also has a higher CPU weight than Ollama in both modes, and the
gap widens in streaming. The limits leave room for the backup sidecar
(0.5 GiB) and the OS. Neither Ollama nor Minecraft may use swap. See
[docs/storage.md](docs/storage.md) for hosts with a second disk.

Create root-owned files under `/etc/ohi/ohi-NAME.enabled` listing one
allowed mode per line for each installed `ohi-NAME.service`. Empty files
stop that workload on the next switch. Stop it before removing its marker.
Drain requests before switching. Counters can race incoming requests
and hard limits can cause OOM kills. Changes are sequential. On failure
inspect status, correct the cause and repeat the command.

Keep secrets outside Git and images. Restrict host access to trusted
clients before enabling workloads. The existing Ollama listener binds
all interfaces. Check LAN firewall rules separately from tailnet grants.

## License

[MIT](./LICENSE)
