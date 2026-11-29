## 已配对车辆的升级

在同一部 iPhone 上覆盖安装。使用上一版的签名团队、App ID 前缀、Bundle ID 及钥匙串访问组。保留旧 App、原车辆只读钥匙和已有配对。升级专用检查及复验步骤见 [README](README.md#升级保留只读钥匙)。

以下是 1.0 的历史首次安装说明，仅适用于首次安装。

# RoadDial 1.0 安装到 iPhone 16 Pro

版本 1.0，构建号 1，支持 iOS 17 及以上。本工程用 Xcode 27.2 验证。首次安装请使用能识别手机当前 iOS 版本的 Xcode。

1. 在 Mac 上解压 `RoadDial-1.0-InstallProject.zip`，打开里面的 `RoadDial.xcodeproj`。在 Xcode 顶部选择 **RoadDial Release** 方案。
2. 用支持数据传输的 USB-C 线连接 iPhone 16 Pro。解锁手机，按提示点 **信任**。在 Xcode 的 Device Hub 核对自己的实体手机名称和型号。
3. 在 iPhone 的 **设置 → 隐私与安全性 → 开发者模式** 打开开关，按提示重启并再次确认。如果开关尚未出现，先在 Xcode 对这台手机发起配对。[Apple 开发者模式说明](https://developer.apple.com/documentation/xcode/enabling-developer-mode-on-a-device)
4. 在 **Xcode → Settings → Apple Accounts** 登录现有 Apple Account。点左侧蓝色工程图标，选 **TARGETS → RoadDial → Signing & Capabilities**。打开 **Automatically manage signing**，在 **Team** 选择自己的团队或 **Personal Team**。如果有 **Set Up Signing**，可从那里选择团队。仅限尚未配对的首次安装：如果 Xcode 提示 Bundle Identifier 被占用，将默认的 `com.roaddial.local.dashboard` 换成自己唯一的反向域名标识。
5. 在运行目的地选中自己的实体 **iPhone 16 Pro**，然后按 **⌘R**。Xcode 会为这台手机签名、安装并启动应用。如出现 **Register Device**，核对设备后确认。手机如果提示信任开发者，按系统指引检查开发者是自己的团队后确认。[Apple 真机运行与签名说明](https://developer.apple.com/documentation/xcode/running-your-app-on-simulated-or-physical-devices)
6. 首次打开进入演示，联网后可看到上海道路和示例驾车路线。点 **全屏** 放大仪表和地图，点仪表区 **退出全屏** 返回。在停车状态下，打开 **设置 → 车速来源 → 手机 GPS**，允许使用 App 时定位，即可查看手机测速。D、限速和车灯仅在演示模式显示。请在停车时规划目的地。

免费 Personal Team 的描述文件自签发起 7 天有效。到期后用相同团队、相同 Bundle Identifier 再按 **⌘R** 重装。[Apple 个人团队说明](https://developer.apple.com/help/account/basics/about-your-developer-account/)

同批次的 `RoadDial-1.0-unsigned.xcarchive` 是 iPhoneOS arm64 的未签名 Release 归档。个人手机的安装入口是上述工程 ZIP。
