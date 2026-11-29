# RoadDial 续签助手（macOS）

独立 Mac App，通过 Xcode 应用 Apple 新签发的开发描述文件。macOS 用户任务在登录后检查，之后每小时检查一次，仅在到期前 24 小时内尝试续签。Mac 要开机、已登录、iPhone 在局域网可达；Apple 账号失效或 macOS 请求私钥授权时需要手动处理。不会卸载 RoadDial，也不会读取、生成或导出 Tesla 只读钥匙。

## 构建与配置

1. 用当前开发者账号签出与手机已装版本完全匹配的 RoadDial iPhoneOS 构建，保留该已签名 `RoadDial.app`，不要提交它。仅使用已配对 iPhone；不要用模拟器的 .app 当基线。
2. 把 [示例配置](config.example.json) 复制到 Mac 的 `~/Library/Application Support/RoadDial Renewal/config.json`，填入本机 iOS 项目目录、已签名基线路径、签名团队 ID、目标 iPhone UDID 和干净源码对应的完整 Git 提交。为防止误装其它版本，助手要求手机上的版本号及构建号与基线一致。更换版本前要重新做签名和钥匙保留验证，并更新本地基线和配置。
3. 在本目录执行 `./build-macos.sh`，把 `build/RoadDial Renewal.app` 放入 `~/Applications` 后打开。
4. 点「检查无线连接」，再点「立即续签」验证一次。成功后才点「启用自动续签」。若 macOS 提示访问开发私钥，由你批准。不要移动已启用助手的 App 路径。
5. 如果基线已经被通过其他安装器更新，先停用自动续签；不要把旧续签记录当作新包的有效期。

运行测试：`/usr/bin/python3 -m unittest -v`。所有本机日志和安装记录留在本机，不提交。
