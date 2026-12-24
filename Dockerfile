FROM quay.io/fedora/fedora-bootc:45
# Marks the cached steps, so build.sh can tell its own images apart.
LABEL io.github.kurone-kito.ohi.build=true
RUN dnf install -y dnf5-plugins fastfetch htop linux-firmware podman \
  tmux util-linux which && dnf clean all
RUN curl -fsSL https://ollama.com/install.sh | sh
RUN curl -fsSL https://tailscale.com/install.sh | sh
COPY rootfs/ /
RUN systemctl enable ollama.service \
  && systemctl enable sshd.service \
  && systemctl enable tailscaled.service

# Images built on top of this one inherit the label. End the mark here.
LABEL io.github.kurone-kito.ohi.build=final
