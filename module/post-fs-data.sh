#!/system/bin/sh
MODDIR=${0%/*}
BUSYBOX=/data/adb/ksu/bin/busybox
[ "$APATCH" != true ] || BUSYBOX=/data/adb/ap/bin/busybox
export ASH_STANDALONE=1
# APatch's soft reboot replaces modules and repeats this stage without calling
# the hook below. After a normal boot there is no previous service to stop.
[ "$APATCH" != true ] || "$BUSYBOX" sh "$MODDIR/emulated-soft-reboot.sh" --force
# post-fs-data is blocking: detach the watchdog and all inherited stdio.
"$BUSYBOX" nohup "$BUSYBOX" sh "$MODDIR/watchdog.sh" </dev/null >/dev/null 2>&1 &
