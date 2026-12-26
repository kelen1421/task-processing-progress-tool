#!/bin/zsh
set -euo pipefail
ROOT="${0:A:h}"
APP="$ROOT/ai工作台.app"
[[ -x "$APP/Contents/MacOS/CodexProgress" ]] || { print -u2 '请完整解压安装包。'; exit 1; }
codesign --verify --deep --strict "$APP" || { print -u2 '签名校验失败。'; exit 1; }
print '请先退出旧版，备份原应用，再手动复制这个应用到 ~/Applications 或原安装位置。'
print '脚本不会覆盖、删除旧版、重新签名、重置权限或自动启动。'
open -R "$APP"
