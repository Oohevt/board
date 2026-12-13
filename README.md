# Board

轻量级 macOS 菜单栏 AI 额度看板（原生 SwiftUI，零第三方依赖）。

支持实时查看：
- **Cursor**：`Cursor Models` / `Other Models` 剩余额度与重置倒计时
- **Grok Bot**：`7d` 剩余额度与共享订阅档位
- **Codex**：各额度窗口与实时订阅档位（自动随套餐变更更新）
- **Antigravity**：`Gemini · 5h` 与 `Gemini · 7d` 剩余额度

> 所有本地凭证均仅**只读**，不会修改、覆盖原客户端的登录状态，也不会将任何数据发送到第三方服务器。

## 系统要求

- macOS 15.0 及以上
- 若从源码编译，需已安装 Xcode 或 Command Line Tools（`xcode-select --install`）

## 在另一台 Mac 上安装

### 方式一：拉取源码一键编译安装（推荐，支持 Apple Silicon 与 Intel）

```bash
git clone https://github.com/Oohevt/board.git
cd board
./scripts/build-app.sh --install
```

执行后会自动编译、安装到 `/Applications/Board.app` 并启动。

### 方式二：直接下载 Release 压缩包（仅 Apple Silicon）

在仓库右侧 **Releases** 下载 `Board-v0.1.0-arm64.zip`，解压后将 `Board.app` 拖入「应用程序」文件夹即可。

> 首次打开若 macOS 提示未验证开发者，可在「系统设置 → 隐私与安全性」中点一次「仍要打开」；若弹出读取 `Cursor Safe Storage` 的钥匙串授权，点「始终允许」即可。
