#!/bin/zsh
# 用法：./build.sh        编译并安装到 /Applications，然后在后台启动
#       ./build.sh open   同上，并打开设置窗口
set -e
cd "$(dirname "$0")"
# 源码在 T7（exFAT），编译产物放内置盘，避免 ._ 文件破坏签名
DD="$HOME/Library/Developer/Xcode/DerivedData/SpaceGlance-T7"
find . -name "._*" -delete 2>/dev/null || true
python3 scripts/i18n/build_catalog.py
xcodegen generate --quiet
xcodebuild -project SpaceGlance.xcodeproj -scheme SpaceGlance -configuration Release \
  -derivedDataPath "$DD" build -quiet
APP="$DD/Build/Products/Release/SpaceGlance.app"
pkill -x SpaceGlance 2>/dev/null || true; sleep 0.5
rm -rf /Applications/SpaceGlance.app && cp -R "$APP" /Applications/
if [[ "$1" == "open" ]]; then
  open /Applications/SpaceGlance.app
else
  open /Applications/SpaceGlance.app --args --background
fi
echo "已安装 → /Applications/SpaceGlance.app"
