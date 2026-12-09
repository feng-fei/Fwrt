#!/bin/bash
# SPDX-License-Identifier: MIT
# Copyright (C) 2026 VIKINGYFY

FEEDS_PATH="./feeds"
PACKAGE_PATH="./package"

#修补命令统一入口：FIX <名称> <守卫目录> <命令...>
#守卫目录不存在时直接跳过，保证在 bash -e 下不中断
FIX() {
	local NAME=$1
	local GUARD=$2
	shift 2

	[ -d "$GUARD" ] || [ -f "$GUARD" ] || return 0

	echo " "
	if "$@"; then
		echo "$NAME has been fixed!"
	else
		echo "$NAME fix failed; continuing!"
	fi
}

#关闭GnuTLS的TPM2自动探测，避免引入未声明的TSS2依赖
GNUTLS_FILE="$FEEDS_PATH/packages/libs/gnutls/Makefile"
FIX "gnutls" "$GNUTLS_FILE" sed -i '/package.mk/a CONFIGURE_ARGS += --without-tpm2' "$GNUTLS_FILE"

#修改argon主题字体和颜色
ARGON_FILE="$PACKAGE_PATH/luci-theme-argon/luci-app-argon-config/root/etc/config/argon"
FIX "theme-argon" "$ARGON_FILE" sed -i "s/primary '.*'/primary '#31a1a1'/g; s/'0.2'/'0.5'/g; s/'none'/'bing'/g; s/'600'/'normal'/g" "$ARGON_FILE"

#修改aurora菜单式样
AURORA_PATH="$PACKAGE_PATH/luci-app-aurora-config/root/usr/share/aurora"
FIX "theme-aurora" "$AURORA_PATH" find "$AURORA_PATH" -type f -name '*.template' -exec sed -i \
	"s/nav_type '.*'/nav_type 'dropdown'/g; s/struct_radius_base '.*'/struct_radius_base '0.125rem'/g" {} +

#修改natmapt菜单位置
NATMAPT_FILE="$PACKAGE_PATH/luci-app-natmapt/root/usr/share/luci/menu.d/luci-app-natmap.json"
FIX "natmapt" "$NATMAPT_FILE" sed -i "s/network/services/g" "$NATMAPT_FILE"

# SDK 已提供 ndisc6 时，移除 QModem 内重复定义的副本。
if [ -d "$PACKAGE_PATH/mtk/applications/ndisc" ]; then
	FIX "qmodem-ndisc" "$PACKAGE_PATH/QModem/application/ndisc6" rm -rf \
		"$PACKAGE_PATH/QModem/application/ndisc6"
fi

# 保留 meta 一侧的冲突声明，避免双向 CONFLICTS 形成 Kconfig 循环。
FIX "mihomo-conflicts" "$PACKAGE_PATH/OpenWrt-nikki/mihomo-alpha" sed -i \
	'/^  CONFLICTS:=mihomo-meta$/d' "$PACKAGE_PATH/OpenWrt-nikki/mihomo-alpha/Makefile"

# 避免新版 WeeChat 虚拟依赖生成 Kconfig 自循环。
if grep -q '^define Package/weechat-minimal$' "$FEEDS_PATH/packages/net/weechat/Makefile"; then
	FIX "weechat-dependency" "$FEEDS_PATH/luci/applications/luci-app-weechat" sed -i \
		's/ +weechat / +!PACKAGE_weechat-full:weechat-minimal +PACKAGE_weechat-full:weechat-full /g' \
		"$FEEDS_PATH/luci/applications/luci-app-weechat/Makefile"
fi

# 360T7 板载 ESMT SPI-NAND 由 Yuzhii0718 NMBM 版 U-Boot 管理（CONFIG_ENABLE_NAND_NMBM=y）。
# 主线 DTS 的 spi_nand@0 缺少 NMBM 属性，会触发 U-Boot "FDT Mismatch!" 告警，
# 并使内核 BMT/NMBM 坏块映射与 U-Boot 不一致（分区表对不上 → 挂不上 rootfs）。
# 按 MT7981 其它机型（cudy-tr3000 / ax3000t）标准写法补齐三行，保持最新源码/内核不变。
Q360T7_DTS="target/linux/mediatek/dts/mt7981b-qihoo-360t7-common.dtsi"
if [ -f "$Q360T7_DTS" ] && ! grep -q 'mediatek,nmbm' "$Q360T7_DTS"; then
	FIX "360t7-nmbm" "$Q360T7_DTS" sed -i '/compatible = "spi-nand";/a\        mediatek,nmbm;\n        mediatek,bmt-max-ratio = <1>;\n        mediatek,bmt-max-reserved-blocks = <64>;' "$Q360T7_DTS"
fi

# 6.12 内核的 MGLRU（multi-generational LRU）在 MT7981 上存在间歇性 panic：
# lru_gen_del_folio 释放 folio 时碰到 LIST_POISON (dead000000000122)，
# kmodloader 读 overlayfs 时触发，约 2/3 概率崩溃重启。关闭 MGLRU 消除该问题。
MGLRU_CFG="target/linux/generic/config-6.12"
if [ -f "$MGLRU_CFG" ] && grep -q '^CONFIG_LRU_GEN=y' "$MGLRU_CFG"; then
	FIX "disable-mglru" "$MGLRU_CFG" sed -i 's/^CONFIG_LRU_GEN=y/# CONFIG_LRU_GEN is not set/; s/^CONFIG_LRU_GEN_ENABLED=y/# CONFIG_LRU_GEN_ENABLED is not set/' "$MGLRU_CFG"
fi

# ===================== 诊断分支专用（diag-debug-alloc，勿合入 main）=====================
# 现象：360T7 + 6.12 启动 12~14s 内随机 Oops（victim 每次不同：squashfs_readahead 的
# __folio_put、__handle_mm_fault 写只读线性映射页、load_module 的 vfree），且伴随
#   - filemap_add_folio: WARN_ON_ONCE(folio_test_active)  ← 新分配的页已带 PG_active
#   - 打印的 "Modules linked in" 字符串本身是乱码
#   - swapper pgtable（current->mm 被读成 NULL）
# 说明是"有人往内核内存乱写"，squashfs 只是受害者。要抓凶手，需要让内核在
# 首次踩坏的瞬间自己报错并打印调用栈。
# 诊断开关改为显式开启：默认关闭，避免新内核树 syncconfig 交互提问导致构建失败
if [ "${FWRT_DIAG:-0}" = "1" ]; then
	# wifi7 测试分支：只保留"分配时校验 struct page"这一项，去掉 SLUB_DEBUG/DEBUG_LIST，
	# 否则新内核树的 syncconfig 会因符号依赖重新提问而失败（run 48285301586 即此原因）。
	for DIAG_CFG in target/linux/generic/config-6.12 target/linux/mediatek/filogic/config-6.12; do
		if [ -f "$DIAG_CFG" ] && ! grep -q 'Fwrt diag memdebug' "$DIAG_CFG"; then
			{
				echo ''
				echo '# Fwrt diag memdebug: 分配时校验 struct page（bad_page 报告）'
				echo 'CONFIG_DEBUG_PAGEALLOC=y'
				echo 'CONFIG_DEBUG_PAGEALLOC_ENABLE_DEFAULT=y'
				echo 'CONFIG_DEBUG_VM=y'
			} >> "$DIAG_CFG"
			break
		fi
	done
fi
