#!/bin/sh
# AW1000 Ultra: switch the next boot to slot B (vendor firmware).
#
#   sh slot-b.sh            check, then offer to switch (interactive)
#   sh slot-b.sh check      read-only: verify slot B and report; no write
#   sh slot-b.sh switch     verify, confirm, write the selector, reboot
#
# Read-only until the final step. Backs up the 16-byte selector, verifies every
# write, and restores the original on any doubt. Slot B holds the vendor
# firmware and is never written by this script.
set -eu
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
umask 077
stop(){ printf 'STOP: %s\n' "$*" >&2; exit 1; }
say(){ printf '%s\n' "$*"; }

# --- helpers ---------------------------------------------------------------
# Write one or more bytes. Takes an octal escape string (see printf %b).
putbytes(){	printf '%b' "$1" | dd of="$2" bs=1 seek="$3" conv=notrunc,fsync 2>/dev/null; }
magic(){ dd if="$1" bs=1 count=4 2>/dev/null | hexdump -v -e '1/1 "%02x"'; }
record(){ dd if="$1" bs=1 skip=2048 count=16 2>/dev/null | hexdump -v -e '1/1 "%02x"'; }
getro(){ cat "/sys/class/block/$(basename "$1")/ro" 2>/dev/null || echo 2; }

# The 6.12 kernel exposes misc read-only. busybox `blockdev` is a stub on some
# builds and returns success WITHOUT clearing the flag, so never trust its exit
# status: always re-read `ro`, and fall back to the MMC driver's own switch.
unlock(){
	dev=$1
	[ "$(getro "$dev")" = 0 ] && return 0
	blockdev --setrw "$dev" 2>/dev/null || true
	[ "$(getro "$dev")" = 0 ] && return 0
	for f in /sys/class/block/mmcblk0/force_ro /sys/block/mmcblk0/force_ro; do
		[ -w "$f" ] && { printf '0' > "$f" 2>/dev/null || true; }
	done
	[ "$(getro "$dev")" = 0 ] && return 0
	# Last resort: opening the whole disk clears the per-partition view on some
	# kernels, so re-check after touching it.
	[ -w /sys/class/block/mmcblk0/ro ] && { printf '0' > /sys/class/block/mmcblk0/ro 2>/dev/null || true; }
	[ "$(getro "$dev")" = 0 ]
}

part(){
	sys=/sys/class/block/mmcblk0p$1
	grep -qx "PARTNAME=$2" "$sys/uevent" 2>/dev/null \
		&& [ "$(cat "$sys/size" 2>/dev/null)" = "$3" ] \
		&& [ -b "/dev/mmcblk0p$1" ] || stop "Unexpected $2 partition"
}

# --- main ------------------------------------------------------------------
main(){
	mode=${1:-ask}
	case "$mode" in ask|check|switch) ;; *) stop 'Expected: check or switch';; esac

	[ "$(id -u)" = 0 ] || stop 'Run on the router as root'

	# Board identity. Only if the device tree is readable; a degraded boot may
	# not expose it, and that must not block recovery.
	if [ -r /proc/device-tree/compatible ]; then
		tr '\000' '\n' </proc/device-tree/compatible | grep -Fxq telstra,meteor2 \
			|| stop 'This is not an AW1000 Ultra'
	fi

	[ -r /proc/cmdline ] || stop 'No /proc/cmdline: run mount -t proc proc /proc first'
	cmd=" $(cat /proc/cmdline) "
	case "$cmd" in
	*' bootslot=b '*) stop 'Already running slot B; nothing to do';;
	*' bootslot=a '*) ;;
	*) stop 'Cannot tell the current slot from /proc/cmdline';;
	esac
	say "currently booted : slot A ($(uname -r 2>/dev/null || echo 'unknown kernel'))"

	# Any kernel is acceptable: the vendor A slot runs 4.19 and a Byte A slot
	# runs 6.12. Requiring one of them locked out real users.
	part 1 misc 1024; part 26 boot_a 65536; part 28 rootfs_a 524288
	part 39 boot_b 65536; part 41 rootfs_b 524288

	p=/dev/mmcblk0p1
	mkdir /tmp/aw1000-slot-b.lock 2>/dev/null || {
		pid=$(cat /tmp/aw1000-slot-b.lock/pid 2>/dev/null || true)
		if [ -n "${pid:-}" ] && kill -0 "$pid" 2>/dev/null; then stop 'Another run is in progress'; fi
		rm -rf /tmp/aw1000-slot-b.lock; mkdir /tmp/aw1000-slot-b.lock || stop 'Could not take lock'
	}
	printf '%s\n' "$$" > /tmp/aw1000-slot-b.lock/pid
	trap 'rm -rf /tmp/aw1000-slot-b.lock' EXIT

	# --- read and vet the selector -----------------------------------------
	before=$(record "$p")
	[ "${#before}" = 32 ] || stop "Could not read the selector from $p"
	say "selector         : $before"
	case "$before" in
	00414230????????*) ;;
	*) stop "Not an A/B selector (expected magic 00414230, got $before); no write";;
	esac
	for off in 2056 2060; do
		b=$(dd if="$p" bs=1 skip="$off" count=1 2>/dev/null | hexdump -v -e '1/1 "%02x"')
		case "$b" in 00|0e|0f) ;; *) stop "Unfamiliar slot field at offset $off ($b); no write";; esac
	done
	[ "$(record "$p")" = "$before" ] || stop 'Selector changed while reading; no write'

	# --- is slot B usable? --------------------------------------------------
	bm=$(magic /dev/mmcblk0p39)
	rm=$(magic /dev/mmcblk0p41)
	say "slot B boot      : ${bm:-unreadable}"
	say "slot B rootfs    : ${rm:-unreadable}"
	case "$bm" in
	414e4452|a8e5d9b3) ;;
	00000000|ffffffff|'') stop 'Slot B boot image is blank; refusing to boot it';;
	*) stop "Slot B boot image has an unknown header ($bm); refusing";;
	esac
	case "$rm" in
	68737173|55aa55aa|55424923) ;;
	00000000|ffffffff|'') stop 'Slot B rootfs is blank; refusing to boot it';;
	*) stop "Slot B rootfs has an unknown header ($rm); refusing";;
	esac

	# Mount it read-only and identify what is actually in there.
	mnt=/tmp/aw1000-slotb.$$
	mkdir -p "$mnt" || stop 'Could not create a mountpoint'
	mounted=''
	trap 'rm -rf /tmp/aw1000-slot-b.lock; [ -n "$mounted" ] && umount "$mnt" 2>/dev/null; rmdir "$mnt" 2>/dev/null' EXIT
	if mount -t squashfs -o ro /dev/mmcblk0p41 "$mnt" 2>/dev/null; then
		mounted=1
		desc=$(sed -n "s/^DISTRIB_DESCRIPTION='\(.*\)'/\1/p" "$mnt/etc/openwrt_release" 2>/dev/null | head -1)
		[ -n "$desc" ] || desc=$(sed -n 's/^PRETTY_NAME="\(.*\)"/\1/p' "$mnt/etc/os-release" 2>/dev/null | head -1)
		rel=$(sed -n "s/^DISTRIB_RELEASE='\(.*\)'/\1/p" "$mnt/etc/openwrt_release" 2>/dev/null | head -1)
		prof=$(cat "$mnt/etc/firmware-profile" 2>/dev/null | head -1 || true)
		kmod=$(ls "$mnt/lib/modules" 2>/dev/null | head -1 || true)
		umount "$mnt" 2>/dev/null; mounted=''
		say "slot B firmware  : ${desc:-unknown release}"
		[ -n "${rel:-}" ] && say "slot B release   : $rel"
		[ -n "${kmod:-}" ] && say "slot B kernel    : $kmod"
		case "${rel:-}" in
		19.07.*) say 'slot B contents  : VENDOR OpenWrt 19.07 firmware';;
		'') ;;
		*) say "slot B contents  : OpenWrt $rel (not the vendor image)";;
		esac
		[ -n "${prof:-}" ] && say "slot B note      : contains a Byte profile ($prof)"
	else
		stop 'Slot B rootfs will not mount; it is damaged. Refusing to boot it'
	fi

	# --- what will be written ----------------------------------------------
	# Factory record: A disabled, B preferred and marked good. This is the
	# known-good state the unit shipped in, and it is what actually boots the
	# vendor image. Writing only the priority bytes leaves B's trailing state
	# as found, which on real units has been 00 (not marked good).
	want=0041423000000000000000010f030101
	say "selector becomes : $want"
	[ "$mode" = check ] && { say; say 'Check only. Nothing written.'; exit 0; }

	# --- confirm ------------------------------------------------------------
	d=$(mktemp -d /tmp/aw1000-selector.XXXXXXXX)
	printf '%s\n' "$before" > "$d/before.txt"
	say "backup           : $d/before.txt"
	say "backup sha256    : $(sha256sum "$d/before.txt" 2>/dev/null | cut -d' ' -f1)"
	say ''
	say 'The backup above is the current 16-byte selector. Keep it.'
	say 'A cold power cycle is required after the switch.'
	say ''
	printf 'Switch the next boot to slot B and reboot now? [y/N] ' >&2
	[ -t 0 ] || stop 'Run this from an interactive terminal, not a pipe'
	IFS= read -r ans || stop 'Interactive terminal required'
	ans=$(printf '%s' "$ans" | tr -d ' \r\t' | tr 'A-Z' 'a-z')
	case "$ans" in y|yes) ;; *) stop "Cancelled (input '$ans')";; esac

	# --- write --------------------------------------------------------------
	[ "$(record "$p")" = "$before" ] || stop 'Selector changed before writing; no write'
	unlock "$p" || stop 'Could not make the selector writable; nothing written'
	say 'selector writable: yes'

	if ! putbytes '\000\101\102\060\000\000\000\000\000\000\000\001\017\003\001\001' "$p" 2048 \
	   || [ "$(record "$p")" != "$want" ]; then
		# Restore the original bytes, then prove it.
		putbytes "$(octal "$before")" "$p" 2048 || true
		[ "$(record "$p")" = "$before" ] || stop 'RESTORE FAILED: keep power on and do not reboot'
		stop 'Write failed; original selector restored. Not rebooting.'
	fi
	sync
	say "selector now     : $(record "$p")"
	say 'Verified. Rebooting to slot B.'
	/sbin/reboot
}

# Turn a hex string into an octal escape string for printf %b. Octal works on
# busybox, dash and bash alike, unlike \xHH which dash emits literally.
octal(){
	h=$1
	out=''
	i=1
	while [ $i -lt 32 ]; do
		byte=$(( 0x$(printf '%s' "$h" | cut -c$i-$((i+1))) ))
		out="$out\\$(printf '%03o' "$byte")"
		i=$((i + 2))
	done
	printf '%s' "$out"
}

main "$@"
