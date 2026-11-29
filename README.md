# RoadDial

- [RoadDial/](RoadDial/): iOS 仪表盘，包含只读 Tesla 蓝牙连接、连接引导和独立演示模式。
- [RenewalHelper/](RenewalHelper/): 本机 macOS 续签助手，通过 Xcode 和局域网给已经配对的 iPhone 原地续签。

本仓库包含源码、示例配置和演示截图。不含设备标识、证书、描述文件、Tesla 钥匙、Apple 登录凭据、签名产物或本机续签记录。Xcode 的签名团队应在本机配置。助手不会接入 Tesla 账号，也不会上传钥匙。

## 演示截图

以下为 iPhone 16 Pro 模拟器中的横屏演示。车况、车速、音乐、目的地和行程数据均为模拟数据，不代表实车已上报这些信息。

**驻车 · 车况与音乐**

![RoadDial 驻车演示：左侧车况、中间车速和挡位、右侧音乐](docs/screenshots/roaddial-parked.png)

**行驶 · 导航摘要与音乐**

![RoadDial 行驶演示：右侧导航摘要、底部音乐进度](docs/screenshots/roaddial-navigation.png)

## 开始

用 Xcode 打开 `RoadDial/RoadDial.xcodeproj`。真机安装前请阅读 [iOS 安装说明](RoadDial/INSTALL.zh-Hans.md) 及 [钥匙兼容检查](RoadDial/AGENTS.md)。如果只是先看仪表盘，选择模拟器和 App 内的「查看演示」。

构建助手和配置定时续签请看 [续签助手说明](RenewalHelper/README.md)。
