#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h}"
APP="$ROOT/assets/ai工作台.app"
[[ -x "$APP/Contents/MacOS/CodexProgress" ]] || { print -u2 '请完整解压插件包。'; exit 1; }
codesign --verify --deep --strict "$APP"
print '先手动安装工作台应用，再参照随附说明，通过你自己的 Codex 插件管理安装插件。'
print '为防止权限变化和重复入口，本脚本不会复制插件缓存、编辑市场配置或替换旧版。'
open -R "$APP"
