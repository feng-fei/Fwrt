import sys, hashlib, os, io
sys.stdout.reconfigure(encoding="utf-8", errors="replace")
bak = open(r"D:\360\device_mtd2_Factory_20261210.bin","rb").read()
cal = open(r"D:\360\mtd3_Factory.bin","rb").read(0x5000)
block = bytearray(bak[:0x20000]); block[0:0x5000] = cal; patched = bytes(block)
os.makedirs("calfw", exist_ok=True)
open("calfw/factory_block.bin","wb").write(patched)
open("calfw/factory_orig_128k.bin","wb").write(bak[:0x20000])
script = """#!/bin/sh
# 一次性把射频校准写回 Factory 分区（仅在 Factory 为可写的测试固件里生效）
[ -f /etc/wifi-cal/.done ] && exit 0
[ -f /etc/wifi-cal/factory_block.bin ] || exit 0
dd if=/etc/wifi-cal/factory_block.bin of=/dev/mtd2 bs=1024 count=128 conv=notrunc 2>/dev/null || exit 0
sync
head -c 4 /dev/mtd2 | hexdump -C | grep -q "ff fe 82 4e" || exit 0
touch /etc/wifi-cal/.done
echo "== wifi calibration written, rebooting ==" > /dev/console
sleep 8
reboot
exit 0
"""
open("calfw/98-apply-cal","w",newline="\n").write(script)
print("block md5:", hashlib.md5(patched).hexdigest())
print("orig  md5:", hashlib.md5(bak[:0x20000]).hexdigest())
# distinct release naming
p = ".github/workflows/build-360t7-ap.yml"
s = open(p, encoding="utf-8").read()
s = s.replace("tag_name: Fwrt-360t7-${{ env.WRT_DATE }}", "tag_name: Fwrt-360t7-cal-${{ env.WRT_DATE }}")
s = s.replace("name: Fwrt 360T7 AP (CloseWRT-style) - ${{ env.WRT_DATE }}", "name: Fwrt 360T7 AP (cal-test) - ${{ env.WRT_DATE }}")
open(p,"w",encoding="utf-8",newline="\n").write(s)
print("workflow naming updated")
