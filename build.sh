#!/usr/bin/env bash

set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DST="dist"
NAME="ohi"
IMAGE="localhost/${NAME}:dev"
IMAGE_INSTALLER="localhost/${NAME}_installer:dev"
WORK="$(mktemp -d /var/tmp/bootc-build.XXXXXX)"

dnf install -y image-builder podman util-linux

cp "${SRC}/Dockerfile" "${WORK}/"
cp "${SRC}/Dockerfile.installer" "${WORK}/"
cp -r "${SRC}/installer" "${WORK}/"
cp -r "${SRC}/rootfs" "${WORK}/"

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
