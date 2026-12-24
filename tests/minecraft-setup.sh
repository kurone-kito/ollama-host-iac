#!/usr/bin/env bash
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
sed -e "s|/var/lib/ohi|$work/ohi|g" rootfs/usr/libexec/ohi-minecraft-setup > "$work/setup"

cat >"$work/podman" <<'SH'
#!/usr/bin/env bash
case "$2" in
  exists) test -f "$SECRET" ;;
  create) cat >"$SECRET" ;;
esac
SH

chmod +x "$work/podman"
export PATH="$work:$PATH" SECRET="$work/secret"
bash "$work/setup"
test -d "$work/ohi/game"
test -d "$work/ohi/backups"
grep -Eqx '[0-9a-f]{64}' "$SECRET"
before=$(cat "$SECRET")
chmod 0750 "$work/ohi/game"
bash "$work/setup"
test "$(cat "$SECRET")" = "$before"
test "$(stat -c %a "$work/ohi/game")" = 750

# The build must refuse a missing or incomplete game.env before it starts.
mkdir "$work/src"
cp build.sh "$work/src/"
refuses() { ! bash "$work/src/build.sh" >/dev/null 2>"$work/error" && grep -q 'game.env' "$work/error"; }
refuses
cp game.env.example "$work/src/game.env"
refuses
