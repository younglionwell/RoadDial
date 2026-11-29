# 将 RoadDial 安装到 iPhone

## 首次安装

1. 在 Mac 上用 Xcode 打开 `RoadDial.xcodeproj`，选择 **RoadDial** scheme。构建还需要 Go（见 [README](README.md)）。
2. 用数据线连接 iPhone，解锁并按提示信任这台 Mac。在 iPhone 上开启[开发者模式](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)。
3. 在 **Xcode → Settings → Apple Accounts** 登录自己的 Apple 账户。在 RoadDial target 的 **Signing & Capabilities** 启用自动签名并选择自己的 Team。仅首次安装且还没有配对时，如果默认 Bundle ID 被占用，可以改成自己控制的唯一标识。
4. 选择自己的 iPhone 作为运行目标，按 **⌘R**。如果 Xcode 要求注册设备，核对设备再继续。
5. 启动后可选择「查看演示」或在停车时通过「连接车辆」设置只读蓝牙。演示状态不代表已收到实车数据。

## 升级已配对的 iPhone

在同一部 iPhone 上覆盖安装，不卸载旧 App。须沿用上一版的签名团队、App ID 前缀、Bundle ID 和钥匙串访问组，以保留 Tesla 只读钥匙。安装前按[钥匙兼容检查](README.md#升级保留只读钥匙)核对两份签名产物。

如果使用免费 Personal Team，描述文件到期后需要重新签名。可使用同一签名配置再次运行 Xcode，或按 [RenewalHelper 指南](../RenewalHelper/README.md)设置在 Mac 上原地续签。Apple 的个人团队限制见[官方说明](https://developer.apple.com/help/account/basics/about-your-developer-account/)。
