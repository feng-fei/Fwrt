#!/bin/bash
# 360T7（MT7981）编译配置
# 以仓库自带的 mt7981 defconfig 为基线，只保留 360T7 一个设备

set -e

# 1. 生成 .config：去掉其它所有机型，只启用 360T7
grep -v '^CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_' defconfig/mt7981-ax3000.config > .config

cat >> .config <<'EOF'

# 只编译 360T7
CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_qihoo_360t7=y
CONFIG_TARGET_DEVICE_PACKAGES_mediatek_filogic_DEVICE_qihoo_360t7=""
# 中文界面
CONFIG_LUCI_LANG_zh_Hans=y
# MaoFan 主题
CONFIG_PACKAGE_luci-theme-maofan=y
EOF

# 2. 添加 MaoFan 主题（仓库为 packages/ 多包结构，按 README 拷入 package/maofan）
if [ ! -d package/maofan ]; then
  git clone --depth 1 https://github.com/huladabang/luci-theme-maofan.git /tmp/maofan
  mkdir -p package/maofan
  cp -r /tmp/maofan/packages/* package/maofan/
fi
