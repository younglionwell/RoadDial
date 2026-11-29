# RoadDial · Quiet Orbit R3

基于本机 RoadDial 1.4（build 5）的独立 iOS 源码副本。应用版本为 1.5（build 6）。基线提交 `42c3ca6` 保留了旧界面、文档与测试。设计基准为 iPhone 16 Pro 横屏 874 × 402 pt。

## 在模拟器运行

用 Xcode 打开 `RoadDial.xcodeproj`，选择 `RoadDial` scheme 和 iPhone 16 Pro 模拟器，点击 Run。首次启动默认为 Tesla BLE，已保存的数据源设置会继续生效。点左上角 **RoadDial** 进入设置，在「速度来源」选择「演示」，然后在「演示场景」选择「无导航」或「导航中」。模拟器使用独立 bundle ID `com.roaddial.local.quietorbit`。真实车辆模式保持原 1.4 的身份验证和本机密钥存储。

模拟器构建需要 Xcode、iOS Simulator SDK、Go，以及 `Monitor/go.mod` 锁定的模块。Xcode 的 Build local monitor 阶段会从源码构建蓝牙桥。命令行可按本机 `simctl list devices` 的结果设置设备 UUID。

```sh
xcodebuild test -project RoadDial.xcodeproj -scheme RoadDial \
  -destination "platform=iOS Simulator,id=$ROADDIAL_SIM_ID" \
  -parallel-testing-enabled NO -resultBundlePath /tmp/QuietOrbit-R3.xcresult
swift test
(cd Monitor && go test ./drivestate ./blewrite)
python3 -B -m unittest discover -s Feasibility -p 'test_*.py'
```

界面测试从普通启动入口进入设置、选择演示、切换两态，用 `XCUIScreen.main.screenshot()` 保存两张 PNG。另一项用例强制模拟器离线，再切回无连接的 Tesla BLE。两者均可在 Xcode 的测试附件中查看。

## 数据与回退

- **读取调度**　在已验证的 Vehicle Monitor 会话中读取 DriveState。主读取沿用 500 ms 间隔，最多另有一项可选请求等候回复，期限为 2 秒。SDK 按请求身份匹配加密回复，可选类别失败后独立退避至少 15 秒。读请求超时后，底层写仍等待该帧最后一段的实际确认，再允许新帧进入。4 秒没有物理确认则走原有的重连流程。车速和挡位继续使用 3 秒有效期。该时序已经编译进 iOS 应用，车端延迟与可用率有待实车测量。
- **车况**　里程从百分之一英里换算。闭合、车锁和加热尊重 protobuf 字段是否存在。未知用虚线或文字标记，只有确认未关的部位触发琥珀色提醒。主副驾字段需要已知驾驶位才能映射为左右；可在设置中选择。未确认时保留主副驾文字描述。
- **音乐**　MediaState 和 MediaDetailState 独立读取。换曲、切换来源、过期或断线时清空关联。只有同一曲目和来源的元数据前后包围一个新鲜的、单位已知的详情样本，才使用该时间。只收到一项时可以独立显示该值。已锁定协议未声明媒体时间单位，因此实车模式只显示已确认的曲名和歌手，以「—」表示未知时间。
- **定位**　车辆和终点各自验证。车位可使用明确的 native WGS、协议注明的缺少原生字段时的 WGS 经纬度，或独立的原始 WGS GPS 坐标对。航向取同一定位族，缺失时画点。GCJ 和基准不明的点不参与投图。DriveState 的目标坐标没有基准标签，所以实车终点标记等待驻车校验。到达电量仅在新鲜、有效的行程中取车端显式上报的 0–100 百分比。可用的目的地、剩余距离、剩余时间及按剩余时间推算的 ETA 会继续显示。
- **地图**　右卡使用系统 MapKit，禁用兴趣点与交通图层，保留系统署名。原生路名可由系统地图绘制。标记以 MapKit 原生屏幕投影定位。底图缺失时保留行程文字。仅演示场景可调用打包的成都道路底图，绘制时显示离线标记和版权来源。资源只包含地理要素，界面、阴影、箭头和终点均由 App 绘制。
- **验证范围**　模拟器测试使用合成输入。实际车型可读字段、车端回包延迟及地图点位的当地配准需要实车验证。

Tesla 的官方字段表把同名 `drive_state.active_route_energy_at_arrival` 映射为预计到达百分比。音乐毫秒定义对应 `media_info`，蓝牙读取的是 `MediaDetailState`，其协议缺少单位及跨接口等价说明。终点坐标缺少独立基准，国内底图的实地配准仍需驻车比对。核验仅查阅了公开文档。[Tesla 字段映射](https://developer.tesla.com/docs/fleet-api/fleet-telemetry/available-data)

协议字段依据 [Tesla vehicle-command v0.4.1](https://github.com/teslamotors/vehicle-command/blob/v0.4.1/pkg/protocol/protobuf/vehicle.proto)。仅供演示的地图几何来自 R3 采用的 [OpenFreeMap](https://openfreemap.org/)、[OpenMapTiles](https://openmaptiles.org/) 和 [© OpenStreetMap contributors](https://www.openstreetmap.org/copyright)。`Tools/prepare_demo_map.py` 从 R3 源设计的地理图层抽取并重投影此资源。普通构建直接使用随源码提供的资产。

## 升级保留只读钥匙

在原 iPhone 上覆盖安装，保留旧 App 和车辆上的配对。正式交付前用 `python3 Tools/check_upgrade_identity.py 上一版已签名.app 候选已签名.app` 核对实际签名产物的 Bundle ID、签名团队、应用标识（含 App ID 前缀）和钥匙串访问组。核对失败应先修正构建与签名配置。

钥匙仍在原 Keychain service 中按原 VIN 读取，保持 `WhenUnlockedThisDeviceOnly` 属性。已配对车辆升级、自动重连及手动连接使用现有钥匙。只有用户主动请求登记且对应项确实不存在时才能创建新钥匙。临时不可读时等待设备解锁。

`bash Tools/verify_key_upgrade.sh 42c3ca6 com.apple.CoreSimulator.SimRuntime.iOS-27-2 /tmp/RoadDial-Upgrade-Run` 在新建的空模拟器为旧版生成随机测试钥匙，覆盖安装候选，再验证原钥匙串条目、公开身份、已保存车辆及自动重连偏好。每次传入新的结果目录，并将基线提交设置为对应的上一发行版。测试在自己的模拟器完成后释放该模拟器。
