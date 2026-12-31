# PVE 管家 · v0.7.0

## 软件简介与核心特色

PVE 管家是一款面向普通 Proxmox VE 玩家和家庭实验室用户的轻量 Android 客户端。用手机查看虚拟机和容器，在平板横屏双栏中切换资源、打开控制台或处理日常维护。

- **连接与安全**　默认不记密码，支持证书指纹固定和断线自动重连。缓存超过 45 秒会标明数据已陈旧。同一集群的多个入口自动去重，主机别名作为粗体主标题。读取失败可切换入口，写操作不会自动重放。
- **资源与节点**　按主机、名称、VMID 或状态查找资源，查看 CPU、内存、磁盘和所在节点。多网卡地址默认折叠，点按即可复制 IP。
- **快照与备份**　创建、回滚或删除快照，查看历史备份和「备份 · N」份数统计。手动备份默认全部保留，也可通过 PVE 内置的 `prune-backups` 指定留存规则。`prunebackups` 只读试算基于已有备份，新增备份后实际清理结果可能不同。规则仅用于本次手动备份，不改动定时计划或存储全局策略。
- **最近任务**　在单个资源或全局按「全部 / 进行中 / 失败」筛选，跟踪进度，点开失败任务查看日志末尾。
- **电源与迁移**　支持开机、正常关机和重启。「⋯ 更多」提供暂停、恢复、强制停止及集群内一键迁移。离线宿主机可通过局域网 WOL 网络唤醒。
- **外观与语言**　可跟随系统、使用浅色或 Slate Dark 深色模式，支持简体中文 / English 即时切换。

本工具不提供虚拟机创建与删除、磁盘扩容与直通、Ceph、防火墙或网桥配置。项目采用 [MIT 许可证](LICENSE)，是独立第三方项目，与 Proxmox Server Solutions GmbH 无隶属关系。

## 下载安装与校验

从 [GitHub Releases 下载 v0.7.0 正式发行版](https://github.com/sanduo-656/pve-manager/releases/latest)。选择一个 APK，并下载同一版本的校验文件。

| 文件 | 适用场景 |
| --- | --- |
| PVE-Manager-v0.7.0-arm64-release.apk | ARM64 轻量包，推荐多数手机和平板 |
| PVE-Manager-v0.7.0-release.apk | 通用包，包含 arm64-v8a、armeabi-v7a、x86_64，适合模拟器或不确定架构的设备 |
| SHA256SUMS.txt | 两个 APK 的 SHA-256 校验值 |

在下载目录用 PowerShell 运行 `Get-FileHash .\PVE-Manager-v0.7.0*-release.apk -Algorithm SHA256`，逐位比对校验文件中同名 APK 的哈希值。相符后再在 Android 上打开安装包。

**验证范围**　已在 Android 平板和模拟器上验证浅色、深色及横屏双栏，并在真实 PVE 环境验证核心读取、管理和留存试算流程。局域网 WOL、集群在线迁移、暂停与硬断电建议先在测试环境验证。硬断电可能导致数据丢失或文件系统损坏。

## 界面预览

以下截图使用模拟数据。

![平板双栏资源概览](docs/screenshots/pad-overview-light.png)

| 深色资源列表 | 更多操作 | 连接与偏好 |
| --- | --- | --- |
| ![深色资源列表](docs/screenshots/phone-home-dark.png) | ![更多操作](docs/screenshots/phone-detail-more.png) | ![连接与偏好](docs/screenshots/phone-conn-pref.png) |

## 克隆运行与打包基线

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

随附资源分别遵循 [Noto Sans SC / SIL OFL](assets/fonts/OFL.txt)、[Inter / SIL OFL](assets/fonts/Inter-OFL.txt) 和 [Lucide 图标授权](assets/icons/LICENSE)。通过 [Issues](https://github.com/sanduo-656/pve-manager/issues) 反馈时，请移除凭据和管理网络信息。
