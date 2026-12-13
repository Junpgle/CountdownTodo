# CountDownTodo · Lite Wearable（Beta）

在 DevEco Studio 中打开本目录。首页四块卡片进入待办、倒计时、课表和番茄钟。使用左右箭头翻页，课表中间按钮切换未来七天。番茄钟用结束时间恢复，退出后不提供后台通知。

- 执行 `node scripts/preview.mjs` 后打开 `build/preview.html` 可体验示例。浏览器模拟布局，刷新会清空操作。
- 执行 `node --test test/watch.test.mjs` 运行逻辑测试。
- 在配置好 DevEco 工具链的终端执行 `hvigorw clean assembleHap --no-daemon`。修改共享 CSS 后应干净构建。真机安装还需要签名和设备验证。

## 离线数据

默认使用示例。用 `node scripts/import.mjs ../CountDownTodo-band/src/common/sample_data.json` 测试导入，也可以传入同格式的本地 JSON。日期使用 YYYY-MM-DD 或毫秒时间戳，课程时间使用 HH:mm。执行 `node scripts/import.mjs --demo` 恢复示例。每次切换都需重新构建。

导入文件生成的 local.js 已被 Git 忽略，但数据会以明文随包分发，请勿分享含有个人数据的安装包。变更快照后会使用独立的本地状态。离线数据的完成记录仅保存在手表，不会回写到手机。

## 华为手机互联（Android 端，待真机验证）

1. 在华为开发者平台创建 Android 手机应用，配置手机 APK 的 SHA-256 证书指纹，开通账号服务并申请 Wear Engine 设备管理和应用间通信能力。Android 正式包名为 `com.math_quiz.junpgle.com.math_quiz_app`，调试包多 `.debug` 后缀，注意核对签名及包名。手表端独立包名为 `com.junpgle.countdowntodo.wear`。旧版同名包与新版不能覆盖安装。
2. 用 DevEco Studio 对 Lite Wearable 应用签名，安装到已注册的目标手表。取实际安装包所用的手表签名证书 SHA-256 指纹。不要把私钥、密码、签名配置或调试 Profile 加入 Git。
3. 在本机 `~/.gradle/gradle.properties` 单独一行写入 `cdtHuaweiPhoneAppId=手机应用的数字APP ID`，不要填写手表 APP ID 或 Client Secret。Android 构建还需提供 Gradle 属性 `cdtWearFingerprint`，可在本机 `~/.gradle/gradle.properties` 中写入 `cdtWearFingerprint=手表证书的64位十六进制指纹`。支持冒号分隔。变更后重新构建手机应用。未配置时会在连接前提示。
4. 小米手机安装华为运动健康并仅连接目标手表。打开手表应用首页，在手机互联设置的「华为手表」页点击「同意并查找手表」，如出现授权提示请允许设备访问。核对手表名称及同步范围后点击「确认并同步」。每次同步都需在手表首页点击「允许本次」，拒绝或超时不会发送快照。点击首页同步时间可清除手表上的手机数据。手机和手表需同时升级。只有收到对应会话回执，手机才会显示接收成功。
5. 保持手机同步页打开，在手表上完成或撤销待办，核实手机中同一条记录已更新。若手表显示未确认，回首页重新同步。验证断连、重连和手机侧改动后的旧操作是否被拒绝。

当前仅支持前台手动同步，手机快照仅在手表应用进程中保留。每次传输最多 20 条未完成待办、12 个未过期倒计时、七天最多 40 节课程，各文本字段截取前 36 个 Unicode 码点。番茄钟为同步时的只读状态。浏览器预览不接入 Wear Engine。GT 6 Pro 上的 FeatureAbility 消息字段、回执和包签名匹配仍需真机验证。

参考 [华为 Wear Engine Android 开发示例](https://developer.huawei.com/consumer/en/codelab/WearEngine/) 和 [消息发送结果](https://developer.huawei.com/consumer/en/doc/connectivity-guides/phone-send-message-0000001051059209/)。
