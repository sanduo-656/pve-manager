# PVE 管家 0.5.2+10 构建与验证报告

日期：2026-12-04（Asia/Shanghai）。

- 下载：[GitHub Release v0.5.2](https://github.com/sanduo-656/pve-manager/releases/tag/v0.5.2)，APK 和 `SHA256SUMS.txt` 位于 Assets 中。
- 文件：`PVE-Manager-0.5.2+10-release.apk`；68,345,605 字节，约 65.2 MiB。
- 实际版本：`versionName=0.5.2`、`versionCode=10`；包名 `com.sanduo.pvemanager`。
- min SDK 24，compile / target SDK 36；arm64-v8a、armeabi-v7a、x86_64。
- SHA-256：`1ABBBB66BE506CA7750E9E731745D43422A1DC10106644D429E300D2E4A039A2`。
- `apksigner verify` 通过，APK v2 签名有效；`zipalign -c -P 16 4` 通过。
- 签名证书 SHA-256：`f453b856278c8549c7bb413165bb3b4db17d317549245318c4ad66cb20be84cb`，继续沿用已有 Android Debug 内部测试签名。
- APK 对应应用源码提交 `632aa57b0de2e390f535dd4dd6994c94d5fb77e9`；发布提交只更新文档和校验清单，未修改应用代码。
- 该源码的 221 项 Flutter 自动测试、静态分析和版本同步检查均已通过；本次发布重新核对最终 APK 的版本、哈希、签名与对齐。
- 构建验收记录包含 Android API 36 模拟器从 0.5.1 覆盖安装、冷启动及首页版本显示验证。

真实 PVE 宿主机关机、重启和小米 Pad / HyperOS 真机尚未验收。持续断连推定的关机完成不能独立证明物理机断电；任务记录仅保存在应用进程内。详情见[发布说明](../docs/release-v0.5.2.md)、[任务流程验证](../docs/acceptance-shutdown-2026-12-03.md)及[自动收尾验证](../docs/acceptance-shutdown-2026-12-04.md)。
