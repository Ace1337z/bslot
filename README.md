# AW1000 Ultra: select vendor slot B from ttyd

Open the **router's** ttyd terminal on the trusted management LAN. Run this as root. Paste the whole line; do not paste a raw dd command.

```sh
wget -qO /tmp/slot-b.sh https://raw.githubusercontent.com/Ace1337z/bslot/0e892e6fd82370b91e76201c1443917e36f3b0dd/slot-b.sh && echo '4b0fedb9e2efa4e266f85a69b30b88ed2734e92e5ae2c09f3a03b1e779f9e0da  /tmp/slot-b.sh' | sha256sum -c - && sh /tmp/slot-b.sh check
```

Check mode does not write flash. To proceed after it passes:

``sh
sh /tmp/slot-b.sh switch
``

Switch mode makes a new backup and prints its path and checksum. Before answering y, copy that file off-device (from a second management terminal) and verify its checksum. Keep the ttyd tab open until verification finishes. The command runs as a child shell: cancellation does not exit your login shell. Do not source it or pipe wget into sh.

Only the known board, Linux 6.12.118 slot-A layout, selector states and stock-B hashes are accepted. Unknown/changed stock images are refused. Selecting B changes only two priority bytes in misc, not firmware. There is no automatic reboot or guaranteed fallback. Only cold-cycle after the full-selector verification succeeds. If verification fails, leave power on: the script attempts to restore the original bytes and verifies the result. Retain the off-device backup for same-unit recovery.
