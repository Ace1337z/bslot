
```sh
for n in 2056 2060; do
  dd if=/tmp/unit-misc.before of=/dev/mmcblk0p1 bs=1 skip="$n" seek="$n" count=1 conv=notrunc,fsync || exit 1
done
cmp /dev/mmcblk0p1 /tmp/unit-misc.before || exit 1
```
