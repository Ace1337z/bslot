# AW1000 Ultra: return from BYTE slot A to vendor slot B

For telstra,meteor2 running 6.12.118 from rootfs_a. No firmware, credentials or keys included. This is a slot selector, not an installer. Check mode reads eMMC and saves a temporary backup without writing eMMC. Switch mode requires confirmation. No automatic reboot.

**Only use on a device with known-working B and tested recovery.** The allowlist covers the stock boot/rootfs digests observed on the project unit. Other legitimate stock variants may be refused. A digest match does not guarantee a successful boot. No force mode.

Before confirming switch, copy the printed backup path to your PC (for example, from the PC: ssh root@ROUTER 'cat /tmp/aw1000-selector.XXXXXXXX/misc.before' > unit-misc.before, substituting the actual path/address). Compare sha256sum against the printed value. Never use another unit's backup. The router copy is lost on reboot.

On a write failure the tool attempts to restore the two original priority bytes and checks the complete partition. If verification fails, leave power connected. With a working authenticated recovery shell, verify p1 is named misc, exactly 524288 bytes, and the backup belongs to this device. Restore the original priority bytes from the verified backup, not a whole donor partition. With the verified backup at /tmp/unit-misc.before and p1 writable:
```sh
for n in 2056 2060; do
  dd if=/tmp/unit-misc.before of=/dev/mmcblk0p1 bs=1 skip="$n" seek="$n" count=1 conv=notrunc,fsync || exit 1
done
cmp /dev/mmcblk0p1 /tmp/unit-misc.before || exit 1
```
This restore check is for a failed switch before reboot; boot counters can change after boot. No promise of automatic fallback. Never write bootloaders, NV, modem, calibration or either rootfs with this tool.
