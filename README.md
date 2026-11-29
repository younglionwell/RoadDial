# RoadDial

- [RoadDial/](RoadDial/): iOS 仪表盘，包含只读 Tesla 蓝牙连接、连接引导和独立演示模式。
- [RenewalHelper/](RenewalHelper/): 本机 macOS 续签助手，通过 Xcode 和局域网给已经配对的 iPhone 原地续签。

本仓库包含源码、示例配置和演示截图。不含设备标识、证书、描述文件、Tesla 钥匙、Apple 登录凭据、签名产物或本机续签记录。Xcode 的签名团队应在本机配置。助手不会接入 Tesla 账号，也不会上传钥匙。

## 许可证

RoadDial 自有源码使用 [Apache License 2.0](LICENSE)。依赖与演示地图数据遵循各自许可，见 [第三方许可与署名](THIRD_PARTY_NOTICES.md)。

## 演示截图

以下为 iPhone 16 Pro 模拟器中的横屏演示。车况、车速、音乐、目的地和行程数据均为模拟数据，不代表实车已上报这些信息。导航截图使用离线演示地图，数据署名见 [第三方许可与署名](THIRD_PARTY_NOTICES.md#offline-demonstration-map)。

**驻车 · 车况与音乐**

![RoadDial 驻车演示：左侧车况、中间车速和挡位、右侧音乐](docs/screenshots/roaddial-parked.png)

**行驶 · 导航摘要与音乐**

![RoadDial 行驶演示：右侧导航摘要、底部音乐进度](docs/screenshots/roaddial-navigation.png)

## RenewalHelper：给开发版 RoadDial 续签

![Mac 上的 RoadDial 续签助手：检查无线连接、立即续签和启停自动续签](docs/screenshots/renewal-helper.png)

上图为续签助手界面，显示的是示例状态。

RenewalHelper 是独立的 macOS 工具，给通过 Xcode 安装在 iPhone 上的开发版 RoadDial 续签。它让 Xcode 使用 Apple 新签发的描述文件，为**同一版本**重新签名，再通过局域网覆盖安装。不用每周插线，也不需要把 Apple 登录凭据交给工具。它不会绕过免费账号的 7 天期限，也不会把新功能自动部署到手机。

- **手动续签**：先检查无线连接，再点「立即续签」。
- **自动续签**：启用后，Mac 登录时立即检查，之后每小时检查；只在到期前 24 小时内尝试续签。Mac 要保持登录且能连到已配对的 iPhone；系统弹出私钥授权时需要手动允许。
- **保留 Tesla 钥匙**：安装前核对应用标识和钥匙串访问组。不匹配就停止，不卸载 App，不读取或重建 Tesla 只读钥匙。

见 [构建与配置说明](RenewalHelper/README.md)。

## 开始

用 Xcode 打开 `RoadDial/RoadDial.xcodeproj`。真机安装前请阅读 [iOS 安装说明](RoadDial/INSTALL.zh-Hans.md) 及 [钥匙兼容检查](RoadDial/AGENTS.md)。如果只是先看仪表盘，选择模拟器和 App 内的「查看演示」。

构建助手和配置定时续签请看 [续签助手说明](RenewalHelper/README.md)。
