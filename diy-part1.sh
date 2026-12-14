#!/bin/bash
# 添加额外插件源
# sed -i '$a src-git custom https://github.com/xiaorouji/openwrt-passwall' feeds.conf.default
# 添加 Lucky 插件源
git clone https://github.com/gdy666/luci-app-lucky.git package/luci-app-lucky
# 添加 Vantage 主题源（含 luci-theme-vantage 与 luci-app-vantage）
# git clone https://github.com/anothaDev/luci-theme-vantage.git package/luci-theme-vantage
# 添加 honk 插件源（含 honk 内核包与 luci-app-honk 界面）
git clone https://github.com/QiuSimons/luci-app-honk.git package/luci-app-honk
# 固定到 2026-12-06 版本（77ee70f，12-07 成功构建时用的就是它）：上游 2026-12-08 起要求预编译 honk-core.bin 带匹配的 .stamp 元数据，否则回退源码编译并需要 zig/cargo/bpf-linker 而失败（zig not found）。该版本构建脚本在 bin 存在且无 .stamp 时直接使用预编译 bin，与下方下载配套；再次升级 honk 前需先评估是补 stamp 还是在 CI 装 Rust/zig 工具链。
git -C package/luci-app-honk checkout --detach 77ee70fe004d25d8076e27b2af38970135f1026e
# honk-core 直接用上游预编译二进制（固定版本下 bin 存在且无 .stamp 时构建脚本跳过 Rust 编译）
HONK_CORE_VER=v0.1.0-beta.5
mkdir -p package/luci-app-honk/honk/files
curl -fL --retry 3 -o /tmp/honk-core.tar.gz \
  "https://github.com/daeuniverse/honk/releases/download/${HONK_CORE_VER}/honk-core-${HONK_CORE_VER}-x86_64-unknown-linux-musl-full.tar.gz"
tar -xzf /tmp/honk-core.tar.gz -C /tmp
# QiuSimons 的 init 脚本没挂 bpffs，honk 启动前必须有 /sys/fs/bpf
[ -f package/luci-app-honk/honk/files/honk.init ] && {
sed -i '/^start_service() {/a\
      mkdir -p /sys/fs/bpf\
      mount -t bpf bpf /sys/fs/bpf 2>/dev/null || true' package/luci-app-honk/honk/files/honk.init
}
install -m 0755 "/tmp/honk-core-${HONK_CORE_VER}-x86_64-unknown-linux-musl-full/honk-core" \
  package/luci-app-honk/honk/files/honk-core.bin
# honk 的 LuCI 界面在官方 daeuniverse/openwrt-packages（QiuSimons 仓库只有内核），只拷两个界面包，避免 honk 包重名
git clone --depth 1 https://github.com/daeuniverse/openwrt-packages.git /tmp/dae-pkgs
cp -r /tmp/dae-pkgs/luci-app-honk /tmp/dae-pkgs/luci-lib-daeuniverse package/
rm -rf /tmp/dae-pkgs
# 添加 MaoFan 主题（仓库为 packages/ 多包结构，按 README 拷入 package/maofan）
git clone --depth 1 https://github.com/huladabang/luci-theme-maofan.git /tmp/maofan
mkdir -p package/maofan
cp -r /tmp/maofan/packages/* package/maofan/
#luci-app-aurora 增加
# git clone https://github.com/eamonxg/luci-theme-aurora.git package/luci-theme-aurora
# git clone https://github.com/eamonxg/luci-app-aurora-config.git package/luci-app-aurora-config
