#!/bin/sh
# AW1000 Ultra: prefer known vendor slot B on the next cold boot.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
umask 077
stop(){ printf 'STOP: %s\n' "$*" >&2; exit 1; }
digest(){ line=$(sha256sum "$1") || return 1; printf '%s\n' "${line%% *}"; }
putpriority(){ printf "$1" | dd of="$2" bs=1 seek="$3" count=1 conv=notrunc,fsync 2>/dev/null; }
patch_b(){ putpriority '\017' "$1" 2060 && putpriority '\016' "$1" 2056; }
record(){ hexdump -v -s 2048 -n 16 -e '1/1 "%02x"' "$1"; }
part(){
 sys=/sys/class/block/mmcblk0p$1
 grep -qx "PARTNAME=$2" "$sys/uevent" && [ "$(cat "$sys/size")" = "$3" ] && [ -b "/dev/mmcblk0p$1" ] || stop "Unexpected $2 partition"
}
main(){
 mode=${1:-check}; [ "$#" -le 1 ] || stop 'Expected check or switch'
 case "$mode" in check|switch) ;; *) stop 'Expected check or switch';; esac
 [ "$(id -u)" = 0 ] || stop 'Run on the router as root'
 tr '\000' '\n' </proc/device-tree/compatible | grep -Fxq telstra,meteor2 || stop 'Wrong board'
 cmd=" $(cat /proc/cmdline) "
 case "$cmd" in *' bootslot=b '*) stop 'Already running B; no change';; *' bootslot=a '*) ;; *) stop 'Unknown slot';; esac
 case "$cmd" in *' root=/dev/mmcblk0p28 '*) ;; *) stop 'Unexpected root partition';; esac
 [ "$(uname -r)" = 6.12.118 ] || stop 'Unsupported source kernel'
 part 1 misc 1024; part 26 boot_a 65536; part 28 rootfs_a 524288
 part 39 boot_b 65536; part 41 rootfs_b 524288
 p=/dev/mmcblk0p1
 mkdir /tmp/aw1000-slot-b.lock || stop 'Another run or stale lock; inspect before retry'
 trap 'rmdir /tmp/aw1000-slot-b.lock' EXIT
 d=$(mktemp -d /tmp/aw1000-selector.XXXXXXXX)
 cat "$p" > "$d/misc.before"
 [ "$(wc -c < "$d/misc.before")" -eq 524288 ] && cmp -s "$p" "$d/misc.before" || stop 'Backup verification failed'
 case "$(record "$d/misc.before")" in
 00414230000000000f0001010e030101|00414230000000000f0000000e030101|00414230000000000f0201010e020101) ;;
 *) stop 'Unknown selector layout or B not marked successful';; esac
 echo 'Checking complete stock B payloads. Nothing written.'
 boot_b=$(digest /dev/mmcblk0p39) || stop 'Could not read boot_b'
 rootfs_b=$(digest /dev/mmcblk0p41) || stop 'Could not read rootfs_b'
 printf 'boot_b:   %s\nrootfs_b: %s\n' "$boot_b" "$rootfs_b"
 [ "$boot_b" = 92ac8563156a508b5d34d0a4a475a62b6b8771662a161e9b9fe3d2eca7934d55 ] || stop 'Unrecognized boot_b; no write or reboot'
 case "$rootfs_b" in
 2e8ecbd2e6a839929c8249c7a089f5fa23f6aed0ef7f4f308f04041c9c40c6db|a9fa6c44a17e2e4ae66aed2a9804d27ff2d84ac8cdc352e3a90ef7a56a4d8dbf) ;;
 *) stop 'Unrecognized rootfs_b; no write or reboot';;
 esac
 cp "$d/misc.before" "$d/misc.expected"; patch_b "$d/misc.expected"
 echo "Read-only checks passed. Backup: $d/misc.before"
 sha256sum "$d/misc.before"
 [ "$mode" = switch ] || return 0
 echo 'Copy that backup off this router and verify its SHA-256 before continuing.'
 # A ttyd shell can have a terminal on stdin without a controlling /dev/tty.
 [ -t 0 ] || stop 'Paste the download-and-run command into an interactive router terminal; do not pipe this script to sh'
 printf 'Backup verified and recovery available? Switch to B and reboot now? [y/N] ' >&2
 IFS= read -r ans || stop 'Interactive terminal required'
 case "$ans" in y|Y|yes|YES|Yes) ;; *) stop 'Cancelled';; esac
 cmp -s "$p" "$d/misc.before" || stop 'Selector changed'
 ro=$(blockdev --getro "$p"); case "$ro" in
 1) trap 'blockdev --setro "$p"; rmdir /tmp/aw1000-slot-b.lock' EXIT; blockdev --setrw "$p";;
 0) ;; *) stop 'Unknown write protection';; esac
 if ! patch_b "$p" || ! cmp -s "$p" "$d/misc.expected"; then
   for off in 2056 2060; do dd if="$d/misc.before" of="$p" bs=1 skip="$off" seek="$off" count=1 conv=notrunc,fsync || stop 'Restore failed. Keep power on.'; done
   cmp -s "$p" "$d/misc.before" || stop 'Restore verification failed. Keep power on.'
   stop 'Original selector restored. Do not reboot.'
 fi
 sync
 if [ "$ro" = 1 ]; then blockdev --setro "$p" || stop 'Could not restore read-only protection; not rebooting'; fi
 echo 'Full selector verified. Rebooting to slot B.'
 /sbin/reboot
}
main "$@"
