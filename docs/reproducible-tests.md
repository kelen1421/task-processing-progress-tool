# 合成回归与 GUI 检查

普通回归：

    python3 tests/check.py
    python3 tests/check_chat.py
    python3 tests/check_install.py
    dist/ai工作台.app/Contents/MacOS/CodexProgress --selfcheck-unified

GUI 检查使用独立 bundle ID，不能启动正常任务监测。测试只生成临时 SQLite、JSONL和测试偏好；不访问正式会话、不触发系统授权、不发送任务。窗口内 AppKit 局部鼠标事件，不会移动全局鼠标。

    TASK_PROGRESS_FIXTURE_BUILD=1 TASK_PROGRESS_ARCHS=arm64 zsh build.command
    python3 tests/check_gui.py

GUI 需要本机 macOS 图形会话；远程 CI 无法确保实际桌面可用，因此 CI 不把 GUI 作为已通过声明。GUI 截图来自公开版独立合成 fixture，不是个人真实任务。

## 本版本实测结果

在 Apple Silicon Mac 与兼容 macOS SDK 上，公开版源码独立构建通过；任务读取、精确已读、待处理/草稿/备忘、模型协议合成试验与聊天窗口、权限安全检查均通过。实际 GUI 合成 fixture 29/29 通过：310×310 和最小 240×268 主窗中的收起按钮为 40×36 pt，中心/边缘真实本窗口鼠标事件收起、两次圆球点击展开均通过，四次动画相位零违规，两个任务详情打开/关闭后主窗尺寸不变。

以上为合成数据与本机图形会话验收，不是任意 macOS 或 Codex 版本、Intel Mac 实际运行或真实账户联网的保证。

Universal 构建同时生成 arm64 和 x86_64 切片，应用 ZIP 与可选插件 ZIP 均通过解压后的代码签名校验、架构校验、版本一致性、归档路径与 SHA-256 校验。Intel 切片为交叉编译，未通过 Intel 实机运行验收；本地包使用临时签名，不含个人证书，不代表已经发布。
