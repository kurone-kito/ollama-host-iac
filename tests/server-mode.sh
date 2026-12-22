#!/usr/bin/env bash
set -euo pipefail
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir "$work/etc" "$work/run"
sed -e "s|/etc/ohi|$work/etc|g;s|/run/ohi|$work/run/ohi|g;s|/proc/meminfo|$work/memory|g;s|EUID == 0|1 == 1|" rootfs/usr/bin/server-mode > "$work/mode"

cat >"$work/systemctl" <<'SH'
#!/usr/bin/env bash
echo "$*" >>"$LOG"
if [[ $1 == show ]]
then
  echo "${CURRENT:-100}"
fi
SH

chmod +x "$work/systemctl"
export PATH="$work:$PATH" LOG="$work/log"
mode() { bash "$work/mode" "$@"; }
echo 'MemTotal: 4000000 kB' >"$work/memory"
if mode normal
then
  exit 1
fi
if mode invalid
then
  exit 1
fi
mode normal --dry-run >/dev/null
test ! -f "$LOG"
echo 'MemTotal: 16000000 kB' >"$work/memory"
mode normal
grep -q 'MemoryMax=10G' "$LOG"
printf 'normal\nstreaming\n' > "$work/etc/ohi-game.enabled"
printf 'normal\nresearch\n' > "$work/etc/ohi-lab.enabled"
for profile in streaming research
do
  : > "$LOG"
  mode "$profile"
  test "$(cat "$work/run/ohi-mode")" = "$profile"
  test "$(awk '/^(start|stop|set-property) / {print $1}' "$LOG" | xargs)" = 'stop set-property start'
done
grep -q 'stop ohi-game.service' "$LOG"
grep -q 'start ohi-lab.service' "$LOG"
if CURRENT=99999999999 mode streaming
then
  exit 1
fi
