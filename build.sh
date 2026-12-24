#!/usr/bin/env bash

set -euo pipefail

SRC="$(cd "$(dirname "$0")" && pwd)"
DST="dist"
NAME="ohi"
IMAGE="localhost/${NAME}:dev"
IMAGE_INSTALLER="localhost/${NAME}_installer:dev"
GAME_ENV="${SRC}/game.env"
LABEL="io.github.kurone-kito.ohi.build"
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

# Podman trusts its records and never notices that a layer has vanished from
# the disk. Mounting an image fails when any of its layers is missing.
damaged() {
  podman image exists "$1" &&
    ! { podman image mount "$1" && podman image unmount "$1"; } >/dev/null
}

# Write the layers out now, so that a crash after this point cannot lose them.
flush_storage() {
  sync --file-system "$(podman info --format '{{.Store.GraphRoot}}')"
}

# Lists the damaged ones among the given images and the build cache. Images
# that others built on top of ours count only when they have no name.
damaged_images() {
  local image
  for image in "$@" $({
    podman images --all --quiet --filter "label=${LABEL}=true"
    podman images --quiet --filter "label=${LABEL}=final" \
      --filter dangling=true
  } | sort -u)
  do
    if damaged "${image}"
    then
      echo "${image}"
    fi
  done
}

# An image goes only after the images built on it, so repeat while it helps.
discard_damaged_images() {
  local image images previous=""
  images="$(damaged_images "$@")"
  if [[ -n "${images}" ]]
  then
    echo "The image storage is damaged. Discarding the damaged images." >&2
  fi
  while [[ -n "${images}" && "${images}" != "${previous}" ]]
  do
    previous="${images}"
    for image in ${images}
    do
      podman image rm "${image}" || true
    done
    images="$(damaged_images "$@")"
  done
}

stop() {
  echo "$1" >&2
  echo "If a layer is missing or damaged, see 'Repair the image storage' in" \
    "README.md." >&2
  exit 1
}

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

mapfile -t BASES < <(
  awk '$1 == "FROM" { print $2 }' Dockerfile Dockerfile.installer | sort -u
)
discard_damaged_images "${BASES[@]}" "${IMAGE}" "${IMAGE_INSTALLER}"
for base in "${BASES[@]}"
do
  run podman pull "${base}" || stop "Cannot download ${base}."
done
remaining="$(damaged_images "${BASES[@]}")"
if [[ -n "${remaining}" ]]
then
  stop "Still damaged, because something else uses it: ${remaining//$'\n'/ }"
fi
flush_storage

run podman build --network=host --pull=never \
  -t "${IMAGE}" -f Dockerfile . || stop "Cannot build ${IMAGE}."
run podman build --network=host --pull=never \
  -t "${IMAGE_INSTALLER}" -f Dockerfile.installer . ||
  stop "Cannot build ${IMAGE_INSTALLER}."
flush_storage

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
