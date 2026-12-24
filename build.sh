#!/usr/bin/env bash

set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DST="dist"
NAME="ohi"
IMAGE="localhost/${NAME}:dev"
IMAGE_INSTALLER="localhost/${NAME}_installer:dev"
GAME_ENV="${SRC}/game.env"

if ! grep -Eiq '^EULA=TRUE[[:space:]]*$' "${GAME_ENV}" 2>/dev/null ||
  ! grep -Eq '^VERSION=[^[:space:]]+' "${GAME_ENV}"
then
  echo "Copy game.env.example to game.env, then set EULA and VERSION." >&2
  exit 1
fi

WORK="$(mktemp -d /var/tmp/bootc-build.XXXXXX)"

dnf install -y image-builder podman util-linux

cp "${SRC}/Dockerfile" "${WORK}/"
cp "${SRC}/Dockerfile.installer" "${WORK}/"
cp -r "${SRC}/installer" "${WORK}/"
cp -r "${SRC}/rootfs" "${WORK}/"
install -d "${WORK}/rootfs/etc/ohi"
# Windows editors may add carriage returns, which would end up in the values.
tr -d '\r' < "${GAME_ENV}" > "${WORK}/rootfs/etc/ohi/game.env"

cd "${WORK}"

podman build --network=host --pull=always \
  -t "${IMAGE}" -f Dockerfile .
podman build --network=host --pull=always \
  -t "${IMAGE_INSTALLER}" -f Dockerfile.installer .

image-builder build \
    --bootc-default-fs ext4 \
    --bootc-installer-payload-ref "${IMAGE}" \
    --bootc-ref "${IMAGE_INSTALLER}" \
    --output-dir "${SRC}/${DST}" \
    --output-name "${NAME}" \
    generic-iso

cd "${SRC}/${DST}"

test -s "${NAME}.iso"
sha256sum "${NAME}.iso" > "${NAME}.iso.sha256"

rm -rf "${WORK}"
