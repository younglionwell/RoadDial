# RoadDial

- [RoadDial/](RoadDial/): iOS 仪表盘，包含只读 Tesla 蓝牙连接、连接引导和独立演示模式。
- [RenewalHelper/](RenewalHelper/): 本机 macOS 续签助手，通过 Xcode 和局域网给已经配对的 iPhone 原地续签。

本仓库只包含源码和示例配置。不含设备标识、证书、描述文件、Tesla 钥匙、Apple 登录凭据、签名产物或本机续签记录。Xcode 的签名团队应在本机配置。助手不会接入 Tesla 账号，也不会上传钥匙。

## 开始

用 Xcode 打开 `RoadDial/RoadDial.xcodeproj`。真机安装前请阅读 [iOS 安装说明](RoadDial/INSTALL.zh-Hans.md) 及 [钥匙兼容检查](RoadDial/AGENTS.md)。如果只是先看仪表盘，选择模拟器和 App 内的「查看演示」。

构建助手和配置定时续签请看 [续签助手说明](RenewalHelper/README.md)。
