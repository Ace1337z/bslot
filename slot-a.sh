#!/bin/sh
# AW1000 Ultra: prefer previously successful BYTE slot A on the next cold boot.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
umask 077
stop(){ printf 'STOP: %s\n' "$*" >&2; exit 1; }
digest(){ line=$(sha256sum "$1") || return 1; printf '%s\n' "${line%% *}"; }
putpriority(){ printf "$1" | dd of="$2" bs=1 seek="$3" count=1 conv=notrunc,fsync 2>/dev/null; }
patch_a(){ putpriority '\017' "$1" 2056 && putpriority '\016' "$1" 2060; }
record(){ hexdump -v -s 2048 -n 16 -e '1/1 "%02x"' "$1"; }
part(){
 sys=/sys/class/block/mmcblk0p$1
 grep -qx "PARTNAME=$2" "$sys/uevent" && [ "$(cat "$sys/size")" = "$3" ] && [ -b "/dev/mmcblk0p$1" ] || stop "Unexpected $2 partition"
}
main(){
 mode=${1:-check}; force=${2:-}
 case "$mode" in check|switch) ;; *) stop 'Expected check or switch';; esac
 case "$force" in ''|--force-payload) ;; *) stop "Unknown option: $force";; esac
 [ "$(id -u)" = 0 ] || stop 'Run on the router as root'
 tr '\000' '\n' </proc/device-tree/compatible | grep -Fxq telstra,meteor2 || stop 'Wrong board'
 cmd=" $(cat /proc/cmdline) "
 case "$cmd" in *' bootslot=a '*) stop 'Already running A; no change';; *' bootslot=b '*) ;; *) stop 'Unknown slot';; esac
 case "$cmd" in *' root=/dev/mmcblk0p41 '*) ;; *) stop 'Unexpected root partition';; esac
 case "$(uname -r)" in 4.19.*|6.12.*) ;; *) stop "Unsupported source kernel $(uname -r)";; esac
 part 1 misc 1024; part 26 boot_a 65536; part 28 rootfs_a 524288
 part 39 boot_b 65536; part 41 rootfs_b 524288
 p=/dev/mmcblk0p1
 if ! mkdir /tmp/aw1000-slot-a.lock 2>/dev/null; then
   pid=$(cat /tmp/aw1000-slot-a.lock/pid 2>/dev/null)
   if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then stop 'Another run is in progress'; fi
   rm -rf /tmp/aw1000-slot-a.lock; mkdir /tmp/aw1000-slot-a.lock || stop 'Could not take lock'
 fi
 echo $$ > /tmp/aw1000-slot-a.lock/pid
 trap 'rm -rf /tmp/aw1000-slot-a.lock' EXIT
 d=$(mktemp -d /tmp/aw1000-selector.XXXXXXXX)
 cat "$p" > "$d/misc.before"
 [ "$(wc -c < "$d/misc.before")" -eq 524288 ] && cmp -s "$p" "$d/misc.before" || stop 'Backup verification failed'
 rec=$(record "$d/misc.before")
 # Portable layout check (no per-unit whitelist): "AB0\0" signature plus the two
 # bytes this script patches must already hold a priority/state value.
 case "$rec" in
 0041423000000000????????????????) ;;
 *) stop "Unexpected selector signature ($rec); no write";; esac
 for off in 2056 2060; do
  b=$(dd if="$d/misc.before" bs=1 skip="$off" count=1 2>/dev/null | hexdump -v -e '1/1 "%02x"')
  case "$b" in 00|0e|0f) ;; *) stop "Unexpected selector byte at offset $off ($b); no write";; esac
 done
 boot_a=$(digest /dev/mmcblk0p26) || stop 'Could not read boot_a'
 printf 'boot_a: %s\n' "$boot_a"
 bhead=$(hexdump -n 4 -v -e '1/1 "%02x"' /dev/mmcblk0p26 | tr 'A-F' 'a-f')
 case "$bhead" in
  414e4452|a8e5d9b3) ;;
  00000000|ffffffff) stop "boot_a is blank ($bhead); no write or reboot";;
  *) [ "$force" = --force-payload ] || stop "boot_a has an unfamiliar boot magic ($bhead); re-run as: switch --force-payload";;
 esac
 # Match the immutable SquashFS, not the mutable settings area following it.
 header=$(hexdump -n 4 -v -e '1/1 "%02x"' /dev/mmcblk0p28)
 size=$(od -An -tu8 -j40 -N8 /dev/mmcblk0p28 | tr -d ' ')
 case "$size" in
 28515080) expected=e7ef71c4b13aa68344196829a165bd1cfd9cf891cc297df55f79e14f14dd4424;;
 28517968) expected=50f9c713ec1079435bfcbfac69bd81589d81198634590dd1fdbc0c3dbe0ff657;;
 36841036) expected=273ac1dcff199f1b10d7346ae9d2eebbe513dd520d55a73061a7a342dd8b4341;;
 36866488) expected=21be7b749acbc5b1b67e96d3490addfe82079752bf32276dad3117b7c9a1f8b5;;
 *) expected='' ;;
esac
 if [ "$header" != 68737173 ] && [ "$force" != --force-payload ]; then
  stop "No SquashFS on A ($header); no reboot"
 fi
 if [ -n "$expected" ]; then
  actual=$(head -c "$size" /dev/mmcblk0p28 | sha256sum)
  if [ "${actual%% *}" != "$expected" ] && [ "$force" != --force-payload ]; then
   stop 'Unrecognized rootfs_a; no reboot'
  fi
 elif [ "$force" != --force-payload ]; then
  stop "Unrecognized rootfs_a size ($size); re-run as: switch --force-payload"
 fi
 cp "$d/misc.before" "$d/misc.expected"; patch_a "$d/misc.expected"
 echo "Read-only checks passed. Backup: $d/misc.before"
 sha256sum "$d/misc.before"
 [ "$mode" = switch ] || return 0
 echo 'Copy that backup off this router and verify its SHA-256 before continuing.'
 # A ttyd shell can have a terminal on stdin without a controlling /dev/tty.
 [ -t 0 ] || stop 'Paste the download-and-run command into an interactive router terminal; do not pipe this script to sh'
 printf 'Backup verified and recovery available? Switch to A and reboot now? [y/N] ' >&2
 IFS= read -r ans || stop 'Interactive terminal required'
 ans=$(printf '%s' "$ans" | tr -d ' \r\t' | tr 'A-Z' 'a-z')
 case "$ans" in y|yes) ;; *) stop "Cancelled (input '$ans')";; esac
 cmp -s "$p" "$d/misc.before" || stop 'Selector changed'
 ro=$(blockdev --getro "$p"); case "$ro" in
 1) trap 'blockdev --setro "$p"; rmdir /tmp/aw1000-slot-a.lock' EXIT; blockdev --setrw "$p";;
 0) ;; *) stop 'Unknown write protection';; esac
 if ! patch_a "$p" || ! cmp -s "$p" "$d/misc.expected"; then
   for off in 2056 2060; do dd if="$d/misc.before" of="$p" bs=1 skip="$off" seek="$off" count=1 conv=notrunc,fsync || stop 'Restore failed. Keep power on.'; done
   cmp -s "$p" "$d/misc.before" || stop 'Restore verification failed. Keep power on.'
   stop 'Original selector restored. Do not reboot.'
 fi
 sync
 if [ "$ro" = 1 ]; then blockdev --setro "$p" || stop 'Could not restore read-only protection; not rebooting'; fi
 echo 'Full selector verified. Rebooting to slot A.'
 /sbin/reboot
}
main "$@"
