# RoadDial

[English](README.md)

RoadDial 是一款面向 Tesla 的 iPhone 只读仪表盘。经车主批准 Vehicle Monitor 钥匙后，通过低功耗蓝牙读取车辆支持的数据。蓝牙连接不需要登录 Tesla 账号，也不需要 RoadDial 服务器。

![RoadDial 横屏导航演示，显示离线地图和音乐进度条](docs/screenshots/roaddial-navigation.png)

*模拟器画面。车速、车况、行程和音乐均为演示数据。[离线地图署名](THIRD_PARTY_NOTICES.md#offline-demonstration-map)。*

## 从这里开始

- **不连车先试：** [运行模拟器演示](docs/zh-Hans/getting-started.md)。
- **连接实车：** [安装到 iPhone](docs/zh-Hans/getting-started.md#安装到-iphone)，再[停车配对](docs/zh-Hans/vehicle-connection.md)。
- **查可用数据：** [功能与兼容性](docs/zh-Hans/compatibility.md)。
- **续签开发版：** [macOS 续签助手](RenewalHelper/README.zh-Hans.md)可为已安装的同一构建续签，无需每次插线。
- **参与开发：** [贡献指南](CONTRIBUTING.md) · [架构](docs/architecture.md) · [变更记录](CHANGELOG.md)

RoadDial 不控制车辆，不镜像车机路线，也不能替代原车仪表。请在停车时配置。遇到连接或显示问题，见[故障排查](docs/zh-Hans/troubleshooting.md)。

## 后续规划（先写在这儿，不保证有空做 😄）

- **上架 App Store**：想试的车友直接下载，不用自己编译，也不用惦记续签。
- **上车自动连，下车看小结**：沿用已有蓝牙配对，到站后如果数据齐全，就在手机上看这趟跑了多远、电量变化了多少，记录只留在本机。
- **跟上车机导航**：先把目的地、剩余距离和预计到达时间同步过来；真能验证读到车机选的路线，再考虑把它画出来。

RoadDial 免费开源。**有车友愿意试用、提反馈或[请我喝杯咖啡](DONATE.md)，我才考虑挤时间继续做。** 要是暂时只有我一个人用，那就先当我的快乐自用款。☕

## 许可证

自有源码采用 [Apache License 2.0](LICENSE)。依赖和地图数据遵循各自条款，见[第三方许可与署名](THIRD_PARTY_NOTICES.md)。RoadDial 与 Tesla 或 Apple 无隶属关系。

[支持 RoadDial](DONATE.md) · [安全与隐私问题报告](SECURITY.md)
