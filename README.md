# AI 工作台 · 1.10.2 公共版

一个 macOS 原生的、可收起成圆球的小型 Codex 任务浮窗。用于在其他应用工作时查看当前任务的进度、待看结果与待处理事项。该版本是可独立构建公共版，不包含作者本机专用电脑控制桥、私有应用迁移器、签名证书或个人会话数据。

![公共版合成数据预览](docs/images/compact-fixture.png)

## 功能

- **一个浮窗、一张任务列表**：默认 310×310 pt，可在当前、进行中、待看、待处理之间切换，按项目筛选。任务不在同一列表中重复出现。
- **64×64 pt 圆球**：约 330 ms 液态边框动画；内容先渐隐再收起，先展开边框再显示内容；减少动态效果时直接切换。
- **更容易点击**：收起按钮完整的 40×36 pt 点击区域，非激活浮窗的第一下鼠标点击也可触发。
- **精准已读判断**：仅在 Codex 本地完成事件与已读回执是同一轮次时同步已读；未知、新轮次、冲突不自动消除提示；打开外部对话请求成功不等于已读。
- **按需详情**：原会话、置顶、标为已读、稍后处理、备忘、未发送草稿和新任务入口。详情关闭后回到同一个小窗口。
- **任务进度**：有明确计划时按已完成步骤比例；否则显示「≈」阶段估计，100% 只表示当前一轮完成。
- **轻量内置聊天**：可选择打开 Codex，或使用本机已登录的 Codex CLI 的 app-server，支持最近消息、流式回复、停止、审批/提问和草稿。真正发送才启动模型任务并使用其额度。

## 从源码构建

需要 macOS 13+、兼容的 Xcode/Command Line Tools 和 Python 3。没有额外运行库；使用系统 AppKit、SwiftUI、SQLite。源码默认构建 arm64 与 x86_64；本机测试环境若 SDK/编译器不匹配，可指定兼容 SDK。

    git clone https://github.com/kelen1421/task-processing-progress-tool.git
    cd task-processing-progress-tool
    zsh build.command
    python3 tests/check.py
    python3 tests/check_chat.py
    python3 tests/check_install.py
    zsh package.command --skip-build
    python3 tests/check_release.py

- 默认输出 dist/ai工作台.app；可用 TASK_PROGRESS_ARCHS=arm64 做单架构开发构建，单架构不可打包为 universal。
- TASK_PROGRESS_SDK=/path/to/MacOSX.sdk 可指定 SDK。
- 有自己的有效签名证书时，可使用 TASK_PROGRESS_SIGNING_IDENTITY；默认是临时签名，**没有 Developer ID 公证，也不包含作者的私有证书**。
- zsh package.command --skip-build 仅生成本地 ZIP 文件和校验值。GitHub CI 只测试和上传 workflow artifacts，不会自动创建或替换 Release。公开下载请查看 [Releases](https://github.com/kelen1421/task-processing-progress-tool/releases)，本源码版本并不代表正式下载包已发布。

## 安装和权限

请先正常退出旧版，保留其完整应用包；再自行将新应用复制到原安装目录（首次可使用 ~/Applications），检查唯一启动入口。不要使用同一标识的多个运行副本。安装辅助脚本只校验包并在访达显示，不会自动覆盖、删除、停止进程或修改插件设置。

公开版保持旧公开版本的应用标识和独立本机偏好；已存置顶、窗口设置、精确已读记录仍由原偏好域读取。旧版临时签名升级可能需重新授权，不能保证跨机器或签名身份保留。需要最小化外部 Codex 窗口时才涉及辅助功能；普通升级不自动重置授权。可以在系统设置手动确认应用实际权限。

可选插件包的工具只打开已手动安装且签名验证通过的应用，不启动缓存副本；不自动编辑市场配置或删除旧入口。详见 [安装说明](docs/安装与使用.txt)。

## 隐私、边界与许可

进度监测读取本机 CODEX_HOME（默认 ~/.codex）的 SQLite 索引、项目配置和 JSONL 会话记录。无遥测、无额外云同步，数据库以只读方式打开；本地数据结构随 Codex 更新可能变化。屏幕上的任务标题与用户开启的详情仍可能包含私人信息，分享截图前请检查。

内置对话沿用本机已登录的 Codex CLI；只有用户发送才由 Codex 按其配置向模型服务传输内容。本应用不读写登录凭据、不提供模型 API 密钥管理、不直接修改 Codex 数据库。未发送草稿与备忘留在本机应用偏好中。云端未同步的会话不在监测范围内。本工具非 OpenAI 官方产品。

本版本不包含作者私有的电脑控制桥、旧私有收件箱域迁移、生产签名和机器特定升级事务；它是对应核心交互的公共源码版，而非用户本机完整版逐字节复刻。

软件可以免费下载使用。源码暂未指定开源许可证；修改与再分发授权待确认。未新增许可证或改变旧版本许可表述。

- [功能说明](docs/功能说明.md)
- [1.10.2 更新日志](docs/releases/1.10.2.md)
- [独立合成测试](docs/reproducible-tests.md)
