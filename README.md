# PVE 管家

## 软件介绍

PVE 管家是一款简单、干净、没有多余杂项的 Proxmox VE Android 客户端，源码公开、免费使用，支持 Android 7.0 及以上版本，无需 Google 服务，自动适配手机和平板。

| 功能 | 你可以做什么 |
| --- | --- |
| 多主机管理 | 给主机起别名，按主机分组浏览资源，单独折叠或重连 |
| 虚拟机与容器 | 启动、正常关机或重启，通过 noVNC 远程操作 QEMU 虚拟机，通过 xterm.js 访问 LXC 容器 |
| 节点监控 | 查看 CPU、内存、网络和存储用量，切换时间范围查看历史趋势 |
| 宿主机电源任务 | 跟踪关机或重启进度，查看来宾关闭和节点重连状态 |
| 自动重连 | 短暂断网后自动重试。启用「记住密码」后，会话过期时可自动尝试重新登录一次 |
| HTTPS 证书指纹固定 | 通过可信渠道核对并固定自签名证书的 SHA-256 指纹。指纹变化时暂停连接，需重新核对 |

「记住密码」默认关闭。对宿主机执行关机或重启前，请核对目标主机并输入完整节点名确认。电源请求超时后不会自动重发，请先查看任务结果和节点状态。

## 下载与安装

[前往 GitHub Releases 下载 APK](https://github.com/sanduo-656/pve-manager/releases/latest)

当前最新安装包为 **v0.5.2**。**v0.6.0** 源码已发布，包含上表中的多主机分组和自动重连改进，可按下方开发步骤自行打包。

1. 在发布页的 **Assets** 中下载 APK。手机和平板共用一个安装包，支持 `arm64-v8a`、`armeabi-v7a` 和 `x86_64`，无需 Google Play 服务（GMS）。
2. 安装前计算 APK 的 SHA-256，与发布页提供的校验值逐位比对。Windows 用户可在下载目录运行 `Get-FileHash .\*.apk -Algorithm SHA256`。校验值不一致时请勿安装。
3. 在 Android 设备上打开 APK，按系统提示允许当前浏览器或文件管理器安装应用，完成安装后可关闭该权限。

## 界面预览

以下均为演示数据。手机截图展示 v0.6.0，登录图示例中手动开启了「记住密码」。

| 手机资源页 | 资源详情 | 登录 |
| :---: | :---: | :---: |
| ![按主机查看资源](docs/screenshots/rt2w7_home_390x905.png) | ![查看用量和打开控制台](docs/screenshots/rt2w7_detail_390x843.png) | ![设置主机别名和登录信息](docs/screenshots/r5ynd_login_390x844.png) |

**Pad 横屏双栏已完成验证**，左侧选择资源，右侧查看详情。下图沿用早期演示样式。

| Pad 横屏双栏 | 节点监控 |
| :---: | :---: |
| <img src="docs/screenshots/pad_landscape_flutter_demo.png" alt="资源列表和详情并排显示" width="660"> | <img src="docs/screenshots/node_monitoring_demo.png" alt="节点负载和存储概览" width="200"> |

## 克隆、运行与打包（开发基线）

开发基线为 Flutter 3.41.7、Dart 3.11.5（项目约束 `^3.11.5`）和 JDK 17。Android 配置为 `minSdk 24`、`compileSdk 36`、`targetSdk 36`。

> **Windows 打包请使用纯英文路径或 CI。** 源码路径含中文（如 `PVE简易工具`）时，Gradle/Kotlin 可能漏打 `assets/icons/` 和字体，即使构建成功也可能缺少界面资源。

在纯英文目录下打开 PowerShell，克隆仓库并检查项目。

```powershell
git clone https://github.com/sanduo-656/pve-manager.git
cd pve-manager
flutter pub get
dart run tool/sync_app_version.dart --check
flutter analyze
flutter test
```

连接 Android 设备或启动模拟器后运行应用。

```powershell
flutter run
```

按 `q` 退出调试，再构建发布包并列出关键资源。

```powershell
.\tool\build_release.ps1
$apk = Get-ChildItem .\dist\PVE-Manager-*-release.apk | Sort-Object LastWriteTime -Descending | Select-Object -First 1
jar tf $apk.FullName | Select-String 'AssetManifest\.bin|assets/icons/|\.(ttf|otf)$'
```

发布脚本将 APK 和 `SHA256SUMS.txt` 写入 `dist\`。发布前逐项确认 APK 内有 `AssetManifest.bin`、`assets/icons/` 下的图标和字体文件。

---

**版本记录** · [v0.6.0](docs/release-v0.6.0.md) · [v0.5.2](docs/release-v0.5.2.md)

### 反馈

欢迎通过 [Issues](https://github.com/sanduo-656/pve-manager/issues) 反馈问题或提出功能需求。请勿提交密码、Ticket、验证码或未脱敏的管理网络信息。

PVE 管家是独立的第三方项目，与 Proxmox Server Solutions GmbH 无隶属关系。

### 授权说明

项目当前尚未指定整体开源许可证。随项目分发的字体和图标各有授权文件：[Noto Sans SC / SIL OFL](assets/fonts/OFL.txt)、[Inter / SIL OFL](assets/fonts/Inter-OFL.txt)、[Lucide 图标授权](assets/icons/LICENSE)。第三方组件的授权以各组件声明为准。
