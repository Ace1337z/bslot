# AW1000 Ultra — slot switch helpers

Small, read-only-until-the-end scripts that change which A/B slot the router
boots next. Run them **on the router as root**, in an interactive terminal.

Both scripts verify everything before touching the boot selector, back up the
current 16-byte selector, check every write by reading it back, and restore the
original if anything does not match.

## Which slot am I on?

```sh
wget -qO /tmp/whichslot.sh https://aw1000-gate.pages.dev/whichslot.sh && sh /tmp/whichslot.sh
```

Reports the active slot, the kernel, the raw selector bytes, which slot boots
next, and whether the installer may run from here.

## Check slot B before booting it

Read-only. Mounts slot B's rootfs and reports exactly which firmware is in it.

```sh
wget -qO /tmp/check-slot-b.sh https://aw1000-gate.pages.dev/check-slot-b.sh && sh /tmp/check-slot-b.sh
```

## Switch to slot B (vendor firmware)

`slot-b.sh` with no argument checks slot B, then offers to switch.
`check` is read-only. `switch` writes the selector and reboots.

```sh
wget -qO /tmp/slot-b.sh https://raw.githubusercontent.com/Ace1337z/bslot/main/slot-b.sh && sh /tmp/slot-b.sh check
```

```sh
wget -qO /tmp/slot-b.sh https://raw.githubusercontent.com/Ace1337z/bslot/main/slot-b.sh && sh /tmp/slot-b.sh switch
```

Switch back to slot A:

```sh
wget -qO /tmp/slot-a.sh https://raw.githubusercontent.com/Ace1337z/bslot/main/slot-a.sh && sh /tmp/slot-a.sh switch
```

## Before you run them

- **A cold power cycle is required afterwards.** Pull the power, wait ~10 s,
  plug it back in. A warm reboot may not re-read the selector.
- Slot A is `rootfs_a` on `/dev/mmcblk0p28`, slot B is `rootfs_b` on
  `/dev/mmcblk0p41`. Neither script ever writes firmware — only the selector.
- Slot B normally holds the **vendor** firmware. Booting it is the recovery
  path when slot A is broken.

## If the console is degraded

A broken slot A may boot without `/proc` mounted, which makes most tools fail.
Mount the pseudo-filesystems first:

```sh
mount -t proc proc /proc
mount -t sysfs sysfs /sys
mount -t devtmpfs devtmpfs /dev
```

## If the selector cannot be made writable

Some kernels expose the misc partition read-only, and some busybox `blockdev`
builds are stubs that report success without clearing the flag. The scripts
therefore re-read the flag instead of trusting the exit status, and also try the
MMC driver switch at `/sys/class/block/mmcblk0/force_ro`.

If they report `Could not make the selector writable`, do **not** try to force
it with a raw write. Report the output instead.

## Notes

- Reading the selector requires no writes at all:
  `dd if=/dev/mmcblk0p1 bs=1 skip=2048 count=16 2>/dev/null | hexdump -C`
- The selector is 16 bytes at `misc+0x800`: magic `00 41 42 30`, four reserved
  bytes, then `[priority, tries, success, bootable]` for slot A and slot B.
  The higher priority wins the next boot.
- Piping a script into `sh` breaks the interactive confirmation. Download it
  first, then run it.
