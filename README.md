# Board

轻量级 macOS 菜单栏 AI 额度看板（原生 SwiftUI，零第三方依赖）。

## 支持的平台

- **Cursor**：`Cursor Models` / `Other Models` 剩余额度与重置倒计时
- **Grok Bot**：`7d` 剩余额度与共享订阅档位
- **Codex**：各额度窗口与实时订阅档位（自动随套餐变更更新），可选 OpenAI API 每月剩余预算估算
- **Antigravity**：`Gemini` 与 `Claude / GPT` 双额度池各自的 `5h` / `7d` 剩余额度

## 主要特性

- **全局快捷键呼出**：在「设置 → 通用」中录制自定义组合键，随时在任意界面打开或收起看板（无需「辅助功能」权限）
- **顺手的交互操作**：支持「环形仪表」（自动置顶关注平台）、「液态蓄能」（极简充液积木，关注平台锁定置顶、其余卡片支持类 macOS 磁吸拖拽与形态自适应）与「横条卡片」（支持拖拽排序）三种看板样式切换；看板打开时支持 `⌘R` 刷新、`⌘,` 打开设置、`Esc` 收起（拖拽中按 `Esc` 撤销排序）；右键菜单栏图标可快速刷新、切换看板样式、进入设置或退出
- **低额度提醒与直显**：菜单栏红点提醒，并可在设置中开启「低额度系统通知」（同一重置周期仅提醒一次）与「菜单栏额度显示」（可选最低额度，或指定任意平台的特定窗口如 `5h` / `7d`）
- **静默省电与自动恢复**：支持打开看板时自动静默刷新（默认开启，带 20 秒间隔保护，可与后台「手动」模式搭配省电）；电脑休眠唤醒后自动刷新，看板收起时暂停后台倒计时

API 金额按每月预算减去本期组织消费并计入手动校准估算。新用户使用 UTC 自然月，已有用户沿用上次记录的预算起点。切换密钥或进入新周期后，旧校准不再生效。旧版未标记账号的校准需要重新对齐。查询失败时不使用旧金额发出提醒。

> 所有本地凭证均仅**只读**，不会修改、覆盖原客户端的登录状态，也不会将任何数据发送到第三方服务器。

## 系统要求

- macOS 15.0 及以上
- 从源码打包应用需要完整的 Xcode，使用 `xcrun actool` 编译 `Assets.xcassets` 中的应用图标。

## 安装与打包

### 方式一：拉取源码一键编译安装（推荐，支持 Apple Silicon 与 Intel）

```bash
git clone https://github.com/Oohevt/board.git
cd board
./scripts/build-app.sh --install
```

执行后会自动编译、安装到 `/Applications/Board.app` 并启动。

### 方式二：直接下载 Release 压缩包（仅 Apple Silicon）

在仓库右侧 **Releases** 下载最新压缩包（如 `Board-v0.3.0-arm64.zip`），解压后将 `Board.app` 拖入「应用程序」文件夹即可。

> 首次打开若 macOS 提示未验证开发者，可在「系统设置 → 隐私与安全性」中点一次「仍要打开」；若弹出读取 `Cursor Safe Storage` 或 `Grok Bot Safe Storage` 的钥匙串授权，点「始终允许」即可。

### 自行生成发布压缩包

```bash
./scripts/build-app.sh --release
# 可选指定版本号并同时安装到本机：
./scripts/build-app.sh --version 0.3.0 --release --install
```

产物会输出到 `dist/Board-v<版本号>-<架构>.zip`。

## 测试

运行 `swift test` 检查额度、缓存、提醒、快捷键、刷新和三种看板样式。测试使用模拟账号和临时目录，不发送系统通知。
本机已登录 Antigravity 时可运行 `BOARD_TEST_AGY=1 swift test` 额外检查本机额度读取和 `agy usage --json`。
