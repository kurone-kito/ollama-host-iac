#!/usr/bin/env bash
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/bin" "$work/src" "$work/bad"
cp -r Dockerfile Dockerfile.installer build.sh installer rootfs "$work/src/"
sed -i "s|/run/ohi-build.lock|$work/lock|" "$work/src/build.sh"
printf 'EULA=TRUE\nVERSION=1\n' > "$work/src/game.env"

# An image is damaged while a file named after it exists in $work/bad. The
# file "kept" there means that a container uses every image.
cat >"$work/bin/podman" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$LOG"
if [[ -e /proc/self/fd/9 ]]
then
  echo "got the lock" >>"$LOG.leak"
fi
key="$BAD/$(basename "${!#}")"
case "$1 $2" in
  "images "*) echo cached ;;
  "image mount") test ! -e "$key" ;;
  "image rm") test ! -e "$BAD/kept" && rm "$key" ;;
  "pull "*) test ! -e "$BAD/pull" ;;
  "build "*)
    # A helper that needs a moment to clean up after the command has ended.
    if [[ -n "${BUILD_TIME:-}" ]]
    then
      bash -c 'trap "sleep 1; echo cleaned >>\"$LOG\"; exit" TERM
        echo ready >>"$LOG"
        sleep 5 & wait' &
    fi
    sleep "${BUILD_TIME:-0}"
    echo "end of build" >>"$LOG"
    ;;
  "info "*) echo / ;;
esac
SH
cat >"$work/bin/image-builder" <<'SH'
#!/usr/bin/env bash
if [[ -e /proc/self/fd/9 ]]
then
  echo "got the lock" >>"$LOG.leak"
fi
while (($#))
do
  if [[ $1 == --output-dir ]]
  then
    mkdir -p "$2"
    echo iso >"$2/ohi.iso"
  fi
  shift
done
SH
printf '#!/bin/sh\n' >"$work/bin/dnf"
printf '#!/bin/sh\n' >"$work/bin/sync"
chmod +x "$work/bin/"*
export PATH="$work/bin:$PATH" LOG="$work/log" BAD="$work/bad"
build() { : >"$LOG"; bash "$work/src/build.sh" >/dev/null 2>"$work/error"; }
stops_with_advice() {
  if build
  then
    exit 1
  fi
  grep -q 'README.md' "$work/error"
  if grep -q '^build' "$LOG"
  then
    exit 1
  fi
  rm "$BAD/"*
}
removed() { sed -n 's/^image rm //p' "$LOG"; }
label=$(sed -n 's/^LABEL="\(.*\)"$/\1/p' build.sh)

# The label marks every step except the finished image, which others build on.
for file in Dockerfile Dockerfile.installer
do
  test "$(grep -v '^#' "$file" | sed -n 2p)" = "LABEL $label=true"
  test "$(tail -n 1 "$file")" = "LABEL $label=final"
done

# A healthy storage is left alone.
build
test -z "$(removed)"

# Only the damaged images go.
touch "$BAD/cached"
build
test "$(removed)" = cached
touch "$BAD/fedora-bootc:45"
build
test "$(removed)" = quay.io/fedora/fedora-bootc:45

# Stop with advice when a container keeps the damage, or a download fails.
touch "$BAD/cached" "$BAD/kept"
stops_with_advice
touch "$BAD/pull"
stops_with_advice

# A second build does not start while the first one runs.
code=0
: >"$LOG"
flock "$work/lock" bash "$work/src/build.sh" 2>"$work/error" || code=$?
test "$code" = 75
grep -q 'Another build' "$work/error"
test ! -s "$LOG"

# Stopping the script stops the running command too, then frees the lock.
for signal in TERM HUP
do
  : >"$LOG"
  BUILD_TIME=2 bash "$work/src/build.sh" >/dev/null 2>&1 &
  pid=$!
  until grep -qx ready "$LOG"
  do
    sleep 0.1
  done
  kill -s "$signal" "$pid"
  wait "$pid" || true
  grep -qx cleaned "$LOG"
  flock --nonblock "$work/lock" true
  sleep 2
  test "$(grep -Ec '^(build|end of build)' "$LOG")" = 1
done

# Commands that may leave a container behind never hold the lock.
test ! -e "$LOG.leak"
