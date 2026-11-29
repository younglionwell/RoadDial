# 参与贡献

[English](../../CONTRIBUTING.md) · [首页](../../README.zh-Hans.md)

提交范围尽量聚焦。在 Issue 中写清环境、预期、实际现象和最短复现步骤。漏洞走[安全报告流程](../../SECURITY.md)。不要上传 VIN、钥匙、签名产物、精确位置或未经脱敏的日志。

## 构建与验证

macOS 上准备 Xcode、iOS 模拟器、Go 1.23 或更新版本，以及用于助手测试的 Python 3。按[快速开始](getting-started.md)打开项目并运行。完整的 Swift、Go、Python 和 Xcode 测试命令见[英文贡献指南](../../CONTRIBUTING.md#build-and-test)。

模拟器数据是合成的。蓝牙改动或新的车型支持声明，需要单独的停车实车验证。[架构说明](../architecture.md)介绍 App、Go 蓝牙模块和 Mac 助手之间的边界。

## 覆盖升级

先用隔离模拟器从前一版覆盖安装，验证原钥匙和已保存的车辆不会丢失；再用两份已签名的 iPhone 产物比对身份。命令见[覆盖升级核对](../../CONTRIBUTING.md#verify-an-in-place-upgrade)。签名团队、App ID 前缀、Bundle ID 或钥匙串访问组不一致时，先修配置，不卸载原 App，不重配钥匙。

## 提交 PR

说明变化影响哪些车型、来源或界面，并列出真实运行过的测试。变更用户行为时同步修改中英文文档。截图用合成数据，导出为真实横屏像素，并清理元数据。保留第三方署名。
