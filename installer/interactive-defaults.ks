bootc --source-imgref containers-storage:localhost/ohi:dev --target-imgref localhost/ohi:dev

%pre-install --interpreter=/bin/bash --erroronfail --log=/tmp/bootc-scratch.log
set -euo pipefail

TARGET="/mnt/sysimage/var"
MIN_FREE_KIB=$((8 * 1024 * 1024))

if ! mountpoint -q "$TARGET"; then
    echo "ERROR: /var must be a separate filesystem."
    exit 1
fi

FSTYPE=$(findmnt -n -o FSTYPE -M "$TARGET")

case "$FSTYPE" in
    ext4|xfs)
        ;;
    *)
        echo "ERROR: Unsupported scratch filesystem: $FSTYPE"
        exit 1
        ;;
esac

if [[ "$(stat -c %d "$TARGET")" == "$(stat -c %d /mnt/sysimage)" ]]; then
    echo "ERROR: /var must be on a distinct filesystem."
    exit 1
fi

AVAILABLE=$(df -Pk "$TARGET" | awk 'END {print $4}')

if (( AVAILABLE < MIN_FREE_KIB )); then
    echo "ERROR: At least 8 GiB of free space is required."
    exit 1
fi

SCRATCH=$(mktemp -d "$TARGET/.bootc-install-scratch.XXXXXX")

chmod 1777 "$SCRATCH"
mount --bind "$SCRATCH" /var/tmp

printf '%s\n' "$SCRATCH" > /run/bootc-scratch.path

echo "Scratch storage configured successfully."

findmnt -T /var/tmp
df -h /var/tmp
%end

%post --nochroot --interpreter=/bin/bash --log=/tmp/bootc-scratch-cleanup.log
set -euo pipefail

if [[ -f /run/bootc-scratch.path ]]; then
    SCRATCH=$(cat /run/bootc-scratch.path)

    if mountpoint -q /var/tmp; then
        umount /var/tmp
    fi

    if ! rmdir "$SCRATCH"; then
        echo "WARNING: Scratch directory is not empty or unavailable."
    fi

    rm -f /run/bootc-scratch.path
fi
%end
