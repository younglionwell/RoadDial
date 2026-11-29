# RoadDial 升级

- 在同一部 iPhone 上覆盖升级时，必须保留已配对的 Vehicle Monitor 只读钥匙。沿用旧版的钥匙串 service、VIN 账户、设备本地访问属性及已保存的车辆身份。升级与重连路径只能读取现有凭据。
- 每个升级候选都用 Tools/verify_key_upgrade.sh 从上一发行版执行一次隔离模拟器覆盖安装回归。给实体手机安装前，用 Tools/check_upgrade_identity.py 对照上一版与候选正式签名产物的应用身份及钥匙串访问组。发现不匹配时，修正打包配置后再升级。
