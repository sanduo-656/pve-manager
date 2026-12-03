# Android 设备布局与方向验收摘要

日期：2026-12-03。设备：Android API 36 x86_64 模拟器。

已实际安装最终 APK：`versionName=0.5.0`、`versionCode=8`、`targetSdk=36`。SHA-256 为 `A4ED3E199D7D36CA07A13C0402D047FDC360DDD2E7278BBB715FFE24EECC746E`。

| 项目 | 实测结果 |
| --- | --- |
| Pad 识别及双栏 | 显示覆盖为 2400×1600 / 320 dpi，逻辑屏 1200×800 dp。原生请求为 USER_LANDSCAPE，首页显示侧边导航及列表／详情双栏。 |
| 系统锁竖屏后冷启动 | 应用保持 w800dp h600dp land，方向请求仍为 USER_LANDSCAPE。Android 使用横屏兼容留黑区域；应用没有切换为竖屏布局。 |
| 留黑窗口中的设备身份 | 仍显示 Pad 侧边导航，未误切为手机模式。 |
| 手机竖屏 | 1080×2400 / 420 dpi 下为 w411dp h914dp port，请求 UNSPECIFIED。 |
| 手机横屏 | 旋转后为 w914dp h411dp land，请求仍为 UNSPECIFIED；没有被 Pad 规则锁住。 |

验证后恢复显示尺寸、密度及旋转设置，停止应用并关闭模拟器。原始设备配置、UI XML 和截图保留在开发工作区；本摘要不包含账号或连接凭据。

这不是 Xiaomi Pad / HyperOS 真机验收。未进行真实 PVE 登录、电源操作、监控或 noVNC / xterm 输入测试；系统分屏及浮窗未进行完整真机操作，窄窗口策略由 Flutter widget 测试覆盖。Android 临时方向兼容配置需在后续提升 target SDK 时复查，不能承诺所有 OEM 的显示效果相同。
