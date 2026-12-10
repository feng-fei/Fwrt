import sys, os; sys.stdout.reconfigure(encoding="utf-8", errors="replace")

initd = r"""#!/bin/sh /etc/rc.common
# 360T7 射频校准自愈：每次启动检查 Factory 分区头，缺失则从 /etc/wifi-cal 写回
START=15
STOP=90

CAL_DIR=/etc/wifi-cal
BLOCK=$CAL_DIR/factory_block.bin
ORIG=$CAL_DIR/factory_orig_128k.bin
MAGIC=fffe824e

log() { logger -t wifi-cal "$*"; echo "wifi-cal: $*" > /dev/console; }

factory_dev() {
    awk '$4 ~ /Factory/ { gsub(":", "", $1); print "/dev/" $1; exit }' /proc/mtd
}

read_magic() {
    dd if="$1" bs=1 count=4 2>/dev/null | od -An -tx1 | tr -d ' \n'
}

do_cal() {
    [ -f "$BLOCK" ] || { log "no image ($BLOCK), skip"; return 0; }
    DEV=$(factory_dev)
    [ -b "$DEV" ] || { log "Factory partition not found, skip"; return 0; }
    if [ "$(read_magic $DEV)" = "$MAGIC" ]; then
        log "calibration already present on $DEV"
        return 0
    fi
    log "calibration missing on $DEV, writing $(wc -c < $BLOCK) bytes"
    dd if="$BLOCK" of="$DEV" bs=1024 conv=notrunc 2>/dev/null
    if [ $? -ne 0 ]; then
        log "write failed (Factory is read-only in this build), skip"
        return 1
    fi
    sync
    if [ "$(read_magic $DEV)" = "$MAGIC" ]; then
        log "calibration written and verified on $DEV"
    else
        log "verify FAILED after write on $DEV"
        return 1
    fi
    return 0
}

do_restore() {
    [ -f "$ORIG" ] || { log "no original image ($ORIG)"; return 1; }
    DEV=$(factory_dev)
    dd if="$ORIG" of="$DEV" bs=1024 conv=notrunc 2>/dev/null || { log "restore write failed"; return 1; }
    sync
    log "original Factory block restored on $DEV"
}

start() { do_cal; }
stop() { :; }

case "$1" in
    restore) do_restore ;;
esac
"""

restore = r"""#!/bin/sh
# 一键回滚：把出厂原始的 Factory 首 128KB 写回（校准也随之移除）
/etc/init.d/wifi-cal restore
"""

apply = r"""#!/bin/sh
# 首启把校准写回并启用开机自检
/etc/init.d/wifi-cal enable 2>/dev/null
/etc/init.d/wifi-cal start
exit 0
"""

def w(p, s):
    os.makedirs(os.path.dirname(p), exist_ok=True)
    open(p, "w", encoding="utf-8", newline="\n").write(s)
    print("wrote", p, len(s), "chars")

open("calfw/initd-wifi-cal","w",encoding="utf-8",newline="\n").write(initd)
open("calfw/restore-factory-cal","w",encoding="utf-8",newline="\n").write(restore)
open("calfw/98-apply-cal","w",encoding="utf-8",newline="\n").write(apply)
print("ok")

p = ".github/workflows/build-360t7-ap.yml"
s = open(p, encoding="utf-8").read()
old = "cp -f calfw/98-apply-cal wrt/files/etc/uci-defaults/98-apply-cal"
new = ("cp -f calfw/98-apply-cal wrt/files/etc/uci-defaults/98-apply-cal\n"
       "          cp -f calfw/initd-wifi-cal wrt/files/etc/init.d/wifi-cal\n"
       "          cp -f calfw/restore-factory-cal wrt/files/usr/sbin/restore-factory-cal")
assert old in s
s = s.replace(old, new)
s = s.replace("chmod +x wrt/files/etc/uci-defaults/98-apply-cal",
              "chmod +x wrt/files/etc/uci-defaults/98-apply-cal wrt/files/etc/init.d/wifi-cal wrt/files/usr/sbin/restore-factory-cal")
s = s.replace("mkdir -p wrt/files/etc/wifi-cal wrt/files/etc/uci-defaults",
              "mkdir -p wrt/files/etc/wifi-cal wrt/files/etc/uci-defaults wrt/files/etc/init.d wrt/files/usr/sbin")
open(p,"w",encoding="utf-8",newline="\n").write(s)
print("workflow updated")
