# CyDownload 官方二进制发布与更新通道

当前最新发行版本：**v2.1.5**（全平台安装包、便携版、NAS 容器镜像与浏览器扩展统一发布页）。

---

## 1. Windows 桌面版

- **标准安装版（推荐）**：下载 `CyDownload-Setup-<ver>-x64.exe`
  - 现代高分屏安装向导，默认安装至 `%LOCALAPPDATA%\Programs\CyDownload`（全程免 UAC 弹窗），支持自选安装盘符。
  - 自动检测 WebView2 运行时、可选注册 `.torrent` / `magnet:` 关联；卸载默认保留下载记录与配置。
- **移动便携版**：下载 `CyDownload-Portable-<ver>-x64.zip`
  - 解压至 U 盘或移动硬盘根目录即可运行（内置 `.portable` 标记，不写宿主机注册表自启，跨电脑盘符变化自动修复下载路径）。
- **App 内自动检查与一键更新**：在「设置 › 关于与更新」中点击检查/安装；所有更新包均经 **Ed25519 离线签名 + SHA-256 摘要**校验，启动后 10 秒探活异常自动回滚。

## 2. 浏览器扩展（Chrome / Edge 完整版）

- **桌面端一键受管部署（推荐）**：在桌面版「设置 › 关于与更新」或「设置 › 安全」点击「一键初始化受管扩展目录」，在 `edge://extensions` / `chrome://extensions` 开启开发者模式并加载已解压目录。
- 后续桌面版或扩展更新时将原地同步并自动热重载，无需手动重新解压。
- 纯 NAS / 远程用户也可在本页 Release 直接下载 `cydownload-extension-full-<ver>.zip`。

## 3. NAS / Linux 服务端（群晖 / 飞牛 / Unraid / 软路由）

```bash
# 一键安装（自动识别群晖 / 飞牛 / Unraid 目录习惯与 amd64/arm64 架构）
curl -fsSL https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download/install-nas.sh | bash

# 一键更新（保留全部配置与下载数据）
curl -fsSL https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download/install-nas.sh | bash -s -- --update

# 启用内网 Watchtower 伴侣容器（解锁 Web UI / 手机端一键更新 NAS，主容器无需挂载 docker.sock）
curl -fsSL https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download/install-nas.sh | bash -s -- --with-companion

# 无 Docker 的 Linux / LXC / 软路由原生 systemd 模式
curl -fsSL https://github.com/Cyzzzzzzz/CyDownload-Updates/releases/latest/download/install-nas.sh | bash -s -- --native
```

- 公开容器镜像（免登录拉取）：`ghcr.io/cyzzzzzzz/cydownload:stable`（支持 `linux/amd64` 与 `linux/arm64`）。
- 各品牌模板位于本仓 `deploy/` 目录（`compose.yaml`、`compose.synology.yaml`、`compose.fnos.yaml`、`compose.unraid.yaml`）。

## 4. 手机端（Android / iPhone）

- **Android**：通过 HTTPS（如 Tailscale `*.ts.net` 或反代）访问实例，在 Chrome / Edge 选择「安装应用」即可安装 WebAPK 并直接从系统分享菜单投递链接。
- **iPhone / iPad**：可在 Safari「添加到主屏幕」；并在「设置 › 实例与配对」一键复制 **iOS 快捷指令极简投递参数**（局域网 HTTP 与异地 HTTPS 均可 1 秒静默投递）。
