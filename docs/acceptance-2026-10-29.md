# 2026-10-29 真实 PVE 验收

本报告使用用户提供并重新开启的测试 PVE，连接真实服务器；不是演示数据验收。日期与操作时间按 Asia/Shanghai 记录。模拟器自身使用 UTC，因此页面时间比北京时间少 8 小时。

## 环境与版本

- 服务端：PVE 9.2.2，节点 `pve`。
- 测试资源：QEMU `100 / Alpine`、LXC `101 / AlpineCT`，开始时均已关机。
- 客户端：当前工作区构建的 `0.4.2+7` Release APK，Android API 36 x86_64 模拟器。
- WebView：`com.google.android.webview 133.0.6943.137`。
- APK SHA-256：`6CAA39F41671C2C1ED39F7F7C28C8ABF8DF75A2422FA4570C3D5B316CA51E82B`。
- `flutter analyze --no-pub` 无问题；`flutter test --no-pub` **151 项通过**；Release 构建、APK v2 签名验证、安装与冷启动通过。
- 版本同步检查与 16 KiB APK 对齐检查通过；真实 API 验收脚本最终 **15 项检查通过**。该数字仅统计脚本的读取／续期／证书检查，不包含 UI 和电源操作。
- 测试地址、密码、Ticket、CSRF Token 不写入本报告或测试脚本。实际账号为既有管理员账号，本轮不是最小权限账号验收。

## 已完成的真实验收

| 项目 | 结果与证据 |
| --- | --- |
| 登录与证书确认 | 当前证书指纹与历史记录一致；实际 Android 表单登录、核对并固定证书、保存连接成功，保持不记住密码。 |
| API 读取与 Ticket 续期 | 使用工程实际 `PveApiClient` 登录，读取版本、节点、资源、权限；续期后再次读取成功。 |
| 证书负向验证 | 使用错误固定指纹读取被 `PveCertificateMismatchException` 阻断；不配置固定指纹时，自签名证书被 `PveUntrustedCertificateException` 阻断。 |
| 实时节点监控 | CPU、I/O 等待、3 档负载、内存、Swap、根分区字段可解析；Android 页面显示真实指标。 |
| 历史趋势 | hour/day/week/month/year 五档接口可解析，Android 页面切换正常；初次周数据有 335 个时间点但无有效 CPU 样本，界面正确显示“此指标暂无历史数据”，没有伪造为 0。 |
| 存储容量 | 读取真实 `local` 存储容量、已用、可用与 active 状态成功。 |
| 断网与恢复 | 临时关闭模拟器 Wi-Fi／移动数据，确认没有默认网络；刷新后显示中文网络错误，保留旧资源和更新时间，三个电源按钮均禁用。恢复网络并从后台切回后自动刷新成功，无需重新登录；网络设置恢复原值。 |
| QEMU 开机 | Android 按钮提交 `qmstart`，PVE 任务 `OK`，界面转为运行中并显示操作完成。 |
| QEMU noVNC | 实际连接并显示 Alpine 启动及登录画面；横屏、刷新重连、键盘输入通过。通过控制台检查了客户机 ACPI 服务状态。 |
| QEMU 正常重启／关机 | 最初因客户机 `acpid` 未启动而超时；临时启动服务后，通过应用重试，`qmreboot`、`qmshutdown` 均为 `OK`，重启后 uptime 重置，最终状态为 stopped。 |
| LXC 开机／重启／关机 | Android 操作对应的 `vzstart`、`vzreboot`、`vzshutdown` 均为 `OK`；最终状态为 stopped。 |
| LXC xterm.js | 实际连接到 AlpineCT 登录提示，可接收测试输入；文字笔画残缺，两种图形模式均复现，视觉验收未通过。 |

## 已发现的问题

### 已明确失败的任务显示为“结果不确定”

QEMU 在 `acpid` 停止时，重启和正常关机任务约 63 秒后返回 `VM quit/powerdown failed - got timeout`。应用收到失败终态，显示：

> 操作结果不确定：The PVE task failed with VM quit/powerdown failed - got timeout.

这里应区分“服务端任务已失败”和“网络中断导致暂时无法确认”。错误还应提供中文解释，例如提示检查客户机 ACPI／Guest Agent。成功路径已实测通过，问题在失败状态表达；本轮只记录，未修改产品代码。

### 测试 QEMU 镜像需要 ACPI 服务

控制台确认 Alpine 从 DVD/CD 启动，`rc-service acpid status` 返回 stopped。临时执行 `rc-service acpid start` 后，同样的应用重启／关机流程均成功。没有修改开机启动项、安装软件或使用强制 stop。重启后再次临时启动该服务以完成正常关机复测。

### LXC 终端渲染

初始模拟器配置为 `hw.gpu.enabled=no`，xterm.js 文字笔画残缺，横竖屏均可复现。随后关闭模拟器，使用同一 AVD 冷启动，显式指定 `-gpu swiftshader_indirect -feature -Vulkan`，保持同一 APK、WebView、服务端及字体设置，再次登录并连接 LXC，仍复现相同的文字残缺。

因此该问题不是一次页面未加载完成，可以稳定复现；连接与输入链路通过，但终端视觉验收未通过。尚未确认根因属于 PVE xterm.js、该 WebView 版本、Flutter 平台视图组合还是模拟器特性；下一步需要实体手机及其他 WebView 版本对照，不能据此声称所有 Android 设备均失败。本轮未通过注入脚本、关闭证书校验或修改服务端来掩盖问题。

### 连接删除重复确认（较低优先级）

清理测试连接时，先出现“本机保存的连接配置和密码将被移除”，确认后又出现“保存的密码和证书指纹也会从此设备删除”。第二次确认后才删除成功。建议合并成一次完整确认。

## 下一步优先事项

1. 修复任务失败分类及中文提示，分别覆盖服务端失败、任务仍在执行、网络导致无法确认；保留 UPID 以支持重新查询。
2. 定位 LXC 字形残缺，补实体设备／WebView 版本对照后再确定兼容方案。
3. 为测试 VM 提供正常运行 ACPI 或 Guest Agent 的已安装系统，减少每次使用 LiveCD 临时准备的成本。
4. 补真实 TOTP、最小权限账号、自然会话续期和其他 PVE／Android 版本；这些项目不计为本轮通过。

## 验收边界

- 此环境未触发 TOTP；未配置新的二次认证或修改账号权限，因此不能声称真实 TOTP 和最小权限账号验收完成。
- 已验证主动 Ticket 续期；未持续运行超过 90 分钟验证自然到期续期。
- 仅验证当前 PVE 9.2.2 和 Android API 36 模拟器，不代表 PVE 8、Android 7–9 或所有实体手机。
- 没有执行宿主机电源操作；节点关机／重启需独立维护窗口。
- 证书负向测试验证客户端阻断，不涉及修改服务器证书；未穷尽原生 WebSocket 证书变化路径。
- 本轮没有验证快照、备份、迁移等应用当前未提供的功能。

## 复现与证据

新增 `tool/live_pve_acceptance.dart`，仅执行真实登录、读取、续期及证书负向检查。凭据由标准输入 JSON 提供，字段为 `host`、`port`、`username`、`realm`、`password`、`pin`；不要把真实 JSON 保存到仓库，也不要把密码放入命令行。脚本的 guest_state 检查仅表示读取成功，不能单独作为电源操作成功判据。

本机 `.dart_tool/acceptance-2026-10-29/` 保留 API 结果、APK、UI 状态与截图；该目录被 Git 忽略。截图可能含测试环境元数据，不作为公开素材。电源验收以实际 UI 操作、PVE 任务 exit status 及最终资源状态共同确认。

最终服务端复核：QEMU 100 与 LXC 101 均为 `stopped`，节点保持在线；两台资源最近的正常关机任务均为 `OK`。模拟器网络设置已恢复，测试连接删除成功并显示“连接已删除”，随后关闭本轮启动的模拟器。未改动产品业务代码，仅增加可复用的只读验收脚本、该报告及 README 验收说明。
