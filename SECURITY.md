# Security and privacy

## Report a vulnerability privately

If this repository offers **Security → Report a vulnerability**, use that form. If the private form is unavailable, ask the maintainer through a trusted private channel how to report it. Do not put the disclosure or supporting data in a public issue, discussion, or pull request.

Include the affected version or commit, whether the issue involves the iOS app or RenewalHelper, the impact you observed, and the smallest safe reproduction. Use synthetic identifiers or redact all secrets and personal data before sharing. Do not test on a car, device, or account without its owner's authorization.

## What not to share

Never share a Tesla key, signing certificate with its private key, provisioning profile, Apple login, device identifier, VIN, exact location, or raw support archive. The app is a read-only companion, not a replacement for the vehicle's own instruments. Read [Architecture](docs/architecture.md#local-data-and-boundaries) for where the app stores credentials and where system services are used.

No support window or response-time commitment is currently published. Include the exact build rather than assuming an older development build is supported.

## 简体中文：私下报告

如果仓库的 **Security** 页面有 **Report a vulnerability**，请使用该私密表单。没有表单时，先通过可信的私下渠道询问维护者如何报告，不要在公开 Issue、Discussion 或 PR 中描述漏洞。

请提供受影响的构建号、影响范围和最小复现步骤。不要分享真实 VIN、设备标识、精确位置、签名文件、车辆钥匙、Apple 账户凭据或原始日志。请只在获授权的车辆、设备和账号上测试。
