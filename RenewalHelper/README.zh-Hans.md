# macOS 续签助手

[English](README.md) · [RoadDial](../README.zh-Hans.md)

续签助手通过 Xcode 在局域网中给 iPhone 已装的**同一开发构建**续签，不卸载 App，不读取或重建 Tesla 只读钥匙。

![续签助手演示界面](../docs/screenshots/renewal-helper.png)

## 配置与验证

1. 保留与手机上同版本、同构建号匹配的已签名 iPhoneOS `RoadDial.app` 和对应的干净源码。不能用模拟器产物当基线。
2. 将[示例配置](config.example.json)复制到 `~/Library/Application Support/RoadDial Renewal/config.json`。填写 iOS 工程路径、已签名 App 路径、签名团队、配对设备 ID 和完整 Git 提交。配置只放本机。
3. 在本目录执行 `bash build-macos.sh`，将生成的 `build/RoadDial Renewal.app` 移到 `~/Applications` 后打开。
4. 点「检查无线连接」。Mac 和 iPhone 须在可互通的局域网，且已用 Xcode 配对。如需定时检查，点「启用自动续签」；启用后不要移动助手位置。
5. Xcode 只有取得有效期更长的描述文件才能续签。若系统提示使用 Apple Development 私钥，由你确认。刚签过的构建不必马上再签。

## 自动续签和更新版本

Mac 登录时及之后每小时检查一次，只在到期前 24 小时内尝试自动续签。Mac 休眠或手机不可达时可能错过检查。新功能要先按[覆盖升级步骤](../docs/zh-Hans/getting-started.md#覆盖升级已配对的安装)在手机上安装，验证新签名后更新助手的源码提交及基线。手机版本与基线不符时，助手会停止而不是覆盖。

在本目录运行 `python3 -B -m unittest discover -p 'test_*.py'`，不会签名或连接真机。不要上传本机配置、日志和已签名 App。
