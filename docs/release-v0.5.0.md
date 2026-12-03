# PVE 管家 v0.5.0 · 手机与 Pad 自动适配

版本：**0.5.0+8** · 发布日期：**2026-12-03** · Android **7.0+**

同一个 APK 自动识别手机和平板。下载下方 **Assets** 中的 `PVE-Manager-0.5.0+8-release.apk` 即可安装，无需 Google Play 服务。

## 本版更新

- **Pad 横屏布局**：左侧导航，宽窗口同时显示资源／节点列表与详情，点击列表直接更新右侧详情。
- **自动适应分屏**：窗口变窄或字号放大时自动切换为单栏，保留选择、过滤条件及组件状态；隐藏搜索框释放键盘焦点。
- **手机保持熟悉的操作**：底部导航、进入详情及返回列表；手机横屏不会误判为 Pad。
- **控制台方向统一**：Pad 控制台遵循横屏策略，退出后仍保持 Pad 横屏；手机保留原方向切换。

![实际 Flutter Pad 横屏界面，演示数据](https://raw.githubusercontent.com/sanduo-656/pve-manager/v0.5.0/docs/screenshots/pad_landscape_flutter_demo.png)

## 下载与版本核对

- APK：`PVE-Manager-0.5.0+8-release.apk`，67,886,145 字节，约 64.7 MiB。
- 包名：`com.sanduo.pvemanager`；实际 `versionName=0.5.0`、`versionCode=8`。
- Android 7.0+，包含 arm64-v8a、armeabi-v7a、x86_64。
- `SHA256SUMS.txt` 用于校验 APK；`Source code` 为对应 Tag 标记的源码，不是安装文件。
- 当前继续沿用此前的内部测试签名。

APK SHA-256：

```text
A4ED3E199D7D36CA07A13C0402D047FDC360DDD2E7278BBB715FFE24EECC746E
```

## 验证范围

通过 **165 项 Flutter 自动测试**、静态检查、版本同步检查和最终 APK 签名验证。Android API 36 模拟器已实际安装最终 APK：Pad 显示侧边导航和双栏；手机可正常竖屏／横屏。

小米 Pad / HyperOS 真机尚未验收，本轮未连接或操作真实 PVE。系统锁定竖屏时，Pad 应用可能在横屏留黑区域显示；不同设备与分屏行为还需实测。真实控制台输入、软键盘和断线恢复不在本次模拟器方向验证范围内。

详细记录：[Pad 适配验证](https://github.com/sanduo-656/pve-manager/blob/v0.5.0/docs/acceptance-pad-2026-12-03.md)。
