#!/bin/zsh
set -euo pipefail
cd "${0:A:h}"
[[ "${1:-}" == --skip-build ]] || ./build.command
./package.command --skip-build
print '发布包已生成；请阅读安装说明，手动安装。此脚本不会编辑本机插件配置。'
