#!/bin/sh
set -eu
export PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
root=${1:?Runner workspace is required}
out="$root/ppc64le-evidence"
state="$root/ppc64le-state"
disk="$state/work.raw"
mountpoint=/mnt/ppc-sdk-qa
test "$(uname -s):$(uname -p)" = FreeBSD:powerpc64le
case "$(freebsd-version -u)" in 15.1-RELEASE*) ;; *) exit 2 ;; esac
test -f "$disk" && test ! -L "$disk"
test "$(stat -f %z "$disk")" = 64424509440
mkdir -p "$out" "$mountpoint"
unit=$(mdconfig -a -t vnode -f "$disk")
case "$unit" in md[0-9]*) ;; *) exit 3 ;; esac
mdconfig -l -u "$unit" -v | grep -F "$disk"
if [ ! -f "$state/format.state" ]; then
    newfs -U -L ppcnetqa "/dev/$unit" > "$out/newfs.log"
    printf 'initialized\n' > "$state/format.state"
fi
fsck_ufs -p "/dev/$unit" > "$out/fsck.log" 2>&1
mount -o noatime "/dev/$unit" "$mountpoint"

# Останавливаем группу сборки до предела GitHub, оставляя время на
# размонтирование и сохранение чистого диска средствами Linux-хоста.
set +e
(
    timeout -k 60 16200 sh "$root/eng/freebsd/qa/ppc64le-native-tools.sh" \
        "$root/ppc64le-inputs" "$out"
    printf '%s\n' "$?" > "$out/stage.exit"
) 2>&1 | tee "$out/native-tools.log"
set -e
result=$(cat "$out/stage.exit")
if [ -d "$mountpoint/done" ]; then
    ls "$mountpoint/done" > "$out/completed-tools.txt"
    tar -cf "$out/native-tools.tar" -C "$mountpoint" native
fi
sync
umount "$mountpoint"
mdconfig -d -u "$unit"
printf 'clean\n' > "$out/checkpoint-clean"
printf 'POWERPC64LE_STAGE_EXIT=%s\n' "$result"
exit "$result"
