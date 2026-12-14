#!/bin/bash

# 1. 修改默认 IP 与 主机名
sed -i 's/192.168.1.1/172.28.10.1/g' package/base-files/files/bin/config_generate
sed -i 's/ImmortalWrt/F-WRT/g' package/base-files/files/bin/config_generate

# 1.1 设置固件版本和编译日期
BUILD_DATE=$(date +%Y%m%d)
# 直接重写 os-release（原 sed 改的 DISTRIB_DESCRIPTION 字段在 os-release 里不存在，导致 LuCI 页脚显示 %D %V (%R)）
cat > package/base-files/files/etc/os-release <<OSE
NAME="F-WRT"
VERSION="$BUILD_DATE"
ID="immortalwrt"
ID_LIKE="lede openwrt"
PRETTY_NAME="F-WRT $BUILD_DATE"
VERSION_ID="$BUILD_DATE"
HOME_URL="https://github.com/feng-fei/Fwrt"
BUG_URL="https://github.com/feng-fei/Fwrt/issues"
SUPPORT_URL="https://github.com/feng-fei/Fwrt"
BUILD_ID="$BUILD_DATE"
OPENWRT_BOARD="x86/64"
OPENWRT_ARCH="x86_64"
OSE

# 2. 注入配置到 .config
cat >> .config <<EOF
CONFIG_TARGET_x86=y
CONFIG_TARGET_x86_64=y
CONFIG_TARGET_x86_64_DEVICE_generic=y
# honk 为 eBPF/CO-RE 程序，需要内核 BTF（x86_64 默认不开启，这里显式打开）
CONFIG_KERNEL_DEBUG_INFO=y
CONFIG_KERNEL_DEBUG_INFO_REDUCED=n
CONFIG_KERNEL_DEBUG_INFO_BTF=y
CONFIG_TARGET_KERNEL_PARTSIZE=64
CONFIG_TARGET_ROOTFS_PARTSIZE=944
CONFIG_LUCI_LANG_zh_Hans=y
CONFIG_PACKAGE_luci=y
CONFIG_PACKAGE_luci-app-lucky=y
CONFIG_PACKAGE_lucky=y
# CONFIG_PACKAGE_luci-app-aurora-config is not set
CONFIG_PACKAGE_luci-app-homeproxy=n
CONFIG_PACKAGE_luci-app-openclash=y
# CONFIG_PACKAGE_luci-theme-vantage is not set
# CONFIG_PACKAGE_luci-app-vantage is not set
CONFIG_PACKAGE_luci-app-honk=y
CONFIG_PACKAGE_luci-lib-daeuniverse=y
CONFIG_PACKAGE_honk=y
CONFIG_PACKAGE_adguardhome=y
CONFIG_PACKAGE_luci-app-adguardhome=y
CONFIG_PACKAGE_luci-app-autoreboot=y
CONFIG_PACKAGE_luci-app-ttyd=y
# CONFIG_PACKAGE_luci-theme-aurora is not set
CONFIG_PACKAGE_luci-theme-maofan=y
CONFIG_PACKAGE_nlbwmon=y
CONFIG_PACKAGE_luci-app-maofan=y
CONFIG_PACKAGE_maofan-stun=y
CONFIG_PACKAGE_maofan-data=y
CONFIG_PACKAGE_kmod-r8125=y
CONFIG_PACKAGE_kmod-virtio-net=y
CONFIG_PACKAGE_kmod-virtio-blk=y
CONFIG_PACKAGE_kmod-virtio-balloon=y
EOF

# 3. 密码设置
# 建议首次开机后手动设置：在 LuCI 系统 -> 管理权 中修改，或 SSH 执行 passwd
# 如果仍要在编译时注入，取消下方注释
# sed -i 's/^root:.*$/root:$1$vI6f7.oW$8X7Q1t7T6k1fR0T0e1/:18888:0:99999:7:::/g' package/base-files/files/etc/shadow

# 4. 系统启动初始化
mkdir -p package/base-files/files/etc/uci-defaults
cat > package/base-files/files/etc/uci-defaults/99-f-wrt-init <<'INIT'
#!/bin/sh

# ----- 网络优化 -----
echo "net.core.default_qdisc=fq" >> /etc/sysctl.conf
echo "net.ipv4.tcp_congestion_control=bbr" >> /etc/sysctl.conf
echo "vm.swappiness=10" >> /etc/sysctl.conf
echo "vm.vfs_cache_pressure=50" >> /etc/sysctl.conf
echo "vm.dirty_ratio=30" >> /etc/sysctl.conf
echo "vm.dirty_background_ratio=5" >> /etc/sysctl.conf

# ----- 强制中文界面 -----
uci set luci.main.lang=zh_cn
uci set luci.main.mediaurlbase='/luci-static/maofan'
uci commit luci

exit 0
INIT
chmod +x package/base-files/files/etc/uci-defaults/99-f-wrt-init

# 5. DNS 链路默认配置（AGH 前置过滤 + clash 分流 + 防泄漏 + 看门狗）
#    文件来源：fwrt-files/（沿用主路由当前配置）
cp -a "$(cd "$(dirname "$0")" && pwd)/fwrt-files/." package/base-files/files/
chmod +x package/base-files/files/etc/uci-defaults/zz-fwrt-dns package/base-files/files/etc/uci-defaults/90-honk-autostart package/base-files/files/etc/init.d/honk package/base-files/files/usr/libexec/fwrt-dns-watchdog
