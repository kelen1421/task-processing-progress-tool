#!/bin/zsh
set -euo pipefail
# Forward to the user's manually installed application, never start a cached copy.
APP=""
for candidate in "$HOME/Applications/ai工作台.app" "/Applications/ai工作台.app"; do
  [[ -x "$candidate/Contents/MacOS/CodexProgress" ]] || continue
  id=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$candidate/Contents/Info.plist" 2>/dev/null || true)
  [[ "$id" == local.codex.progress ]] || continue
  codesign --verify --deep --strict "$candidate" >/dev/null 2>&1 || continue
  if [[ -n "$APP" ]]; then print -u2 '检测到多个已安装副本，请先确认唯一入口。'; exit 2; fi
  APP="$candidate"
done
[[ -n "$APP" ]] || { print -u2 '请先手动安装 ai工作台 应用。'; exit 1; }
case "${1:-show}" in
  show|start) open "$APP";;
  status) print "已确认安装入口；请通过应用菜单栏确认运行状态。";;
  stop) print '请通过 ai工作台 菜单栏选择「退出」，以保留进行中的内置会话。';;
  diagnose) print '为保护本机记录，插件不自动导出诊断；请在本机手动运行源码说明中的合成测试。';;
  *) print -u2 '用法：control.command show|status|stop|diagnose'; exit 2;;
esac
