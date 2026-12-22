# 🦙 IaC of the Ollama host with Tailscale

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](./LICENSE)

Generate an ISO installation image to set up an OS for an Ollama host based
on Fedora bootc. Includes the following components:

- htop
- ollama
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

### Launch the builder

```sh
sudo ./build.sh
ls -lh ./dist
```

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

## License

[MIT](./LICENSE)

## Optional Podman workloads

The host includes Podman and system Quadlets. Boot starts only the
original appliance services. Run `server-mode status` to inspect the
host. Preview with `server-mode streaming --dry-run`. On a 16 GiB
machine run `sudo server-mode normal`, `sudo server-mode streaming` or
`sudo server-mode research`. These set transient Ollama ceilings of
8, 5 and 11 GiB respectively. Reboot resets the profile. On 4 GiB
keep the boot defaults. CPU weights are relative, not guarantees.

Create root-owned files under `/etc/ohi/ohi-NAME.enabled` listing one
allowed mode per line for each installed `ohi-NAME.service`. Empty files
stop that workload on the next switch. Stop it before removing its marker.
Drain requests before switching. Counters can race incoming requests
and hard limits can cause OOM kills. Changes are sequential. On failure
inspect status, correct the cause and repeat the command.

Keep secrets outside Git and images. Restrict host access to trusted
clients before enabling workloads. The existing Ollama listener binds
all interfaces. Check LAN firewall rules separately from tailnet grants.

See [Minecraft setup](docs/minecraft.md) for the optional game server.

See [OpenClaw setup](docs/openclaw.md) for the private retrieval lab.
