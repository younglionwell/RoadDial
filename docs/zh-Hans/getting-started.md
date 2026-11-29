# 快速开始

[English](../getting-started.md) · [首页](../../README.zh-Hans.md)

## 运行模拟器演示

1. 在 Mac 上安装 Xcode 和 iOS 模拟器运行时。安装 Go 1.23 或更高版本，确认 `go version` 能运行。首次构建可能下载锁定的 Go 依赖。项目已用 Xcode 27.2 验证。
2. 打开仓库中的 `RoadDial/RoadDial.xcodeproj`。选 **RoadDial** scheme 和一个 iPhone 模拟器，按 **⌘R**。
3. 在欢迎页点「查看演示」，用齿轮切换驻车和导航场景。把模拟器转成横屏，即可查看首页所示的仪表盘。

**验证：** 界面应有演示标记。进入演示不会扫描真车。模拟器只能验证界面和样例行为，不能验证实车蓝牙。

![模拟器中的驻车仪表盘](../screenshots/roaddial-parked.png)

## 安装到 iPhone

工程的最低部署目标是 iOS 17。以下步骤安装从源码构建的开发版。

1. 用数据线连接已解锁的 iPhone，按提示信任 Mac，并开启[开发者模式](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)。
2. 在 **Xcode → Settings → Apple Accounts** 登录。在 RoadDial target 的 **Signing & Capabilities** 选择自己的 Team，启用自动签名。
3. 选择实体 iPhone 为目标，按 **⌘R**。只有首次安装且默认 Bundle ID 被占用时，才换成自己的唯一标识。已经配对的升级不要改它。
4. 启动 RoadDial。可以先试演示，也可以停车后[配置只读连接](vehicle-connection.md)。

## 覆盖升级已配对的安装

在同一部 iPhone 上原地覆盖。保持签名团队、App ID 前缀、Bundle ID 和钥匙串访问组一致，不卸载 App，不靠重建只读钥匙解决签名问题。安装候选版前执行[覆盖升级核对](../../CONTRIBUTING.md#verify-an-in-place-upgrade)。

开发描述文件过期时，用相同身份重新签名。可选的 [macOS 续签助手](../../RenewalHelper/README.zh-Hans.md)只续签同一个已装版本，不会自动安装新功能。
