# PVE 管家 0.5.0+8 构建与验证报告

日期：2026-12-03（Asia/Shanghai）。

- 下载：[GitHub Release 最新版](https://github.com/sanduo-656/pve-manager/releases/latest)，APK 放在 Release 的 Assets 中。
- 文件：`PVE-Manager-0.5.0+8-release.apk`；67,886,145 字节。
- 实际版本：`versionName=0.5.0`、`versionCode=8`；包名 `com.sanduo.pvemanager`。
- min SDK 24，compile / target SDK 36；arm64-v8a、armeabi-v7a、x86_64。
- SHA-256：`A4ED3E199D7D36CA07A13C0402D047FDC360DDD2E7278BBB715FFE24EECC746E`。
- `apksigner verify` 通过，继续沿用现有 Android Debug 内部测试证书。
- Flutter 自动测试 165 项通过，静态分析与应用版本同步检查通过。
- 最终 APK 已在 Android API 36 模拟器安装验证：Pad 横屏 / 侧边导航 / 双栏，手机竖屏与横屏。

本轮未连接或操作真实 PVE；小米 Pad / HyperOS 真机、真实控制台输入及断线恢复尚未验收。详情见[发布说明](../docs/release-v0.5.0.md)及[验证记录](../docs/acceptance-pad-2026-12-03.md)。
