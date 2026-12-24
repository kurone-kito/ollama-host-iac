#!/usr/bin/env bash

set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DST="dist"
NAME="ohi"
IMAGE="localhost/${NAME}:dev"
IMAGE_INSTALLER="localhost/${NAME}_installer:dev"
GAME_ENV="${SRC}/game.env"
LOCK="/run/ohi-build.lock"

if ! grep -Eiq '^EULA=TRUE[[:space:]]*$' "${GAME_ENV}" 2>/dev/null ||
  ! grep -Eq '^VERSION=[^[:space:]]+' "${GAME_ENV}"
then
  echo "Copy game.env.example to game.env, then set EULA and VERSION." >&2
  exit 1
fi

dnf install -y image-builder podman util-linux

# Two builds at once would share the image storage and the output directory.
# The commands that may leave a container behind do not get the lock (9).
exec 9> "${LOCK}"
if ! flock --nonblock 9
then
  echo "Another build is running. Wait for it to finish." >&2
  exit 75
fi
podman() { command podman "$@" 9>&-; }

# Runs a long command in a process group of its own. When the script is
# stopped, it ends the whole group first, and only then gives up the lock.
running=""
run() {
  local code=0
  running=1
  setsid "$@" 9>&- &
  wait "$!" || code=$?
  running=""
  return "${code}"
}
stopped() {
  local group="${!:-}" tries=300
  trap '' HUP INT TERM
  if [[ -n "${running}" && -n "${group}" ]]
  then
    kill -- "-${group}" 2>/dev/null || kill "${group}" 2>/dev/null || true
    # Helpers may need longer than the command itself. Allow 30 seconds.
    while ((tries-- > 0)) && kill -0 -- "-${group}" 2>/dev/null
    do
      sleep 0.1
    done
    kill -KILL -- "-${group}" 2>/dev/null || true
  fi
  exit 1
}
trap stopped HUP INT TERM

WORK="$(mktemp -d /var/tmp/bootc-build.XXXXXX)"
trap 'rm -rf "${WORK}"' EXIT

cp "${SRC}/Dockerfile" "${WORK}/"
cp "${SRC}/Dockerfile.installer" "${WORK}/"
cp -r "${SRC}/installer" "${WORK}/"
cp -r "${SRC}/rootfs" "${WORK}/"
install -d "${WORK}/rootfs/etc/ohi"
# Windows editors may add carriage returns, which would end up in the values.
tr -d '\r' < "${GAME_ENV}" > "${WORK}/rootfs/etc/ohi/game.env"

cd "${WORK}"

run podman build --network=host --pull=always \
  -t "${IMAGE}" -f Dockerfile .
run podman build --network=host --pull=always \
  -t "${IMAGE_INSTALLER}" -f Dockerfile.installer .

run image-builder build \
    --bootc-default-fs ext4 \
    --bootc-installer-payload-ref "${IMAGE}" \
    --bootc-ref "${IMAGE_INSTALLER}" \
    --output-dir "${SRC}/${DST}" \
    --output-name "${NAME}" \
    generic-iso

cd "${SRC}/${DST}"

test -s "${NAME}.iso"
sha256sum "${NAME}.iso" > "${NAME}.iso.sha256"
