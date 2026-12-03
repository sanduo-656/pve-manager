# 手机 / Pad 自动适配候选验证

日期：2026-12-03。构建：`0.5.0+8`。本报告对应 GitHub `v0.5.0` Release 的 APK 与源码。

## 已实现行为

- 完整显示屏逻辑短边达到 600 dp 时进入 Pad 模式，分屏窗口缩窄不会变成手机；手机横屏继续使用手机布局。
- Pad 请求左右两个横屏方向，覆盖登录、首页和控制台；控制台隐藏竖屏切换，退出后恢复 Pad 横屏策略。
- Pad 使用 88 dp 左侧导航；标准字号且窗口宽度至少 840 dp 时，资源 / 节点列表和详情同时显示。大字体提高双栏阈值，窄窗口切换为单主内容。
- 列表与详情在窗口切换中保留组件状态。隐藏面板排除焦点并暂停动画，各面板独立管理滚动。
- 手机保留底部导航、进入详情和返回列表的流程。

## Flutter 验证

- `flutter analyze --no-pub`：无问题。
- `dart run tool/sync_app_version.dart --check`：通过。
- `flutter test --no-pub --concurrency=2 --reporter expanded`：**165 项全部通过**。
- 新增与调整覆盖：设备完整显示屏与窗口尺寸的区别、手机横屏、Pad 分屏、839 / 840 dp 边界、2 倍字号、选择与过滤保留、隐藏搜索框释放焦点、手机返回和控制台方向恢复。
- 第一轮旧手机 fixture 默认使用 800 × 600 dp 显示屏，导致底部导航断言失败；已明确配置手机 display，并保留原断言。一次并发测试运行出现测试编译器退出，最终使用上述低并发完整重跑通过。

实际 Flutter 组件使用本地演示数据截图：[横屏双栏](screenshots/pad_landscape_flutter_demo.png)、[窄窗口](screenshots/pad_split_flutter_demo.png)。截图不代表连接真实 PVE 或小米真机验收。

## APK 核验

- 文件：GitHub Release 的 `PVE-Manager-0.5.0+8-release.apk` 附件。
- APK 实际元数据：包名 `com.sanduo.pvemanager`，`versionName=0.5.0`，`versionCode=8`，`minSdk=24`，`targetSdk=36`。
- SHA-256：`A4ED3E199D7D36CA07A13C0402D047FDC360DDD2E7278BBB715FFE24EECC746E`。
- 大小：67,886,145 字节；`apksigner verify --print-certs` 通过。当前候选沿用现有 Android Debug 签名配置，证书 SHA-256：`f453b856278c8549c7bb413165bb3b4db17d317549245318c4ad66cb20be84cb`。

## Android 与验收边界

Android API 36 模拟器已实际安装最终哈希对应的 APK。Pad 1200 × 800 dp 显示侧边导航和双栏，方向请求为 `USER_LANDSCAPE`；手机竖屏和横屏请求均保持 `UNSPECIFIED`。系统锁定竖屏时，Pad 应用仍以横屏在兼容留黑区域显示，不能据此宣称系统显示本身被强制横屏。

设备结果见[设备验收摘要](acceptance-pad-device-2026-12-03.md)。原始 dumpsys、UI XML 和截图保留在开发工作区的验收目录；模拟器显示与旋转设置已恢复，应用已停止，随后关闭了本轮启动的模拟器。

当前 target API 36 在 Activity 声明 `android.window.PROPERTY_COMPAT_ALLOW_RESTRICTED_RESIZABILITY=true`，以保留 Pad 方向请求。[Android 官方大屏行为说明](https://developer.android.com/about/versions/16/behavior-changes-16#ignore-orientation)将其作为临时兼容机制；后续提升 target SDK 需要复查方向规则，系统多窗口仍可影响实际窗口方向。

本轮未连接或操作真实 PVE，未执行客户机 / 宿主电源操作。Xiaomi Pad / HyperOS 真机、实体键盘、软键盘、真实控制台输入及断线恢复尚未验收。
