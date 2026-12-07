#!/bin/bash
# 软件包处理：复刻 CloseWRT-CI Scripts/Packages.sh 的 UPDATE_PACKAGE 机制
set -e

# 安装和更新软件包
UPDATE_PACKAGE() {
	local PKG_NAME=$1
	local PKG_REPO=$2
	local PKG_BRANCH=$3
	local PKG_SPECIAL=$4
	local PKG_LIST=("$PKG_NAME" $5)
	local REPO_NAME=${PKG_REPO#*/}
	local REPO_PATH="./package/$REPO_NAME"

	echo " "

	for NAME in "${PKG_LIST[@]}"; do
		echo "Search directory: $NAME"
		local FOUND_DIRS=$(find ./feeds/luci/ ./feeds/packages/ -maxdepth 3 -type d -iname "*$NAME*" 2>/dev/null)
		if [ -n "$FOUND_DIRS" ]; then
			while read -r DIR; do
				rm -rf "$DIR"
				echo "Delete directory: $DIR"
			done <<< "$FOUND_DIRS"
		else
			echo "Not found directory: $NAME"
		fi
	done

	git clone --depth=1 --single-branch --branch $PKG_BRANCH "https://github.com/$PKG_REPO.git" $REPO_PATH

	if [[ "$PKG_SPECIAL" == "pkg" ]]; then
		find $REPO_PATH/*/ -maxdepth 3 -type d -iname "*$PKG_NAME*" -prune -exec cp -rf {} ./package \;
		rm -rf $REPO_PATH
	fi
}

# MaoFan 主题仓库是 packages/ 多包结构（luci-theme-maofan / luci-app-maofan /
# maofan-data / maofan-stun），不能用通用 pkg 模式，按已验证的方式整体拷入。
# 仓库默认分支是 main。
if [ ! -d ./package/luci-theme-maofan ]; then
	git clone --depth 1 --single-branch --branch main \
		https://github.com/huladabang/luci-theme-maofan.git /tmp/maofan
	mkdir -p ./package
	cp -rf /tmp/maofan/packages/* ./package/
	rm -rf /tmp/maofan
fi

# 需要其它插件时，按 CloseWRT 格式在这里追加，例如：
# UPDATE_PACKAGE "lucky"   "gdy666/luci-app-lucky"        "main"
# UPDATE_PACKAGE "vantage" "anothaDev/luci-theme-vantage" "main"
# UPDATE_PACKAGE "honk"    "QiuSimons/luci-app-honk"      "main"
