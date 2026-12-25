# altdb（APatch 版）

[English](README.md) | **简体中文**

独立的 ADB 服务，适用于已 root 的 Android 设备。支持经局域网的 TLS 加密连接、可选的 USB 连接，以及虚拟机到宿主机的 `vsock`。关掉系统的 USB 调试后，仍可用标准 `adb` 连接。配对、端口、网卡和权限都在模块的 WebUI 里管理，不改动系统 `adbd` 和它已有的密钥。

**[下载最新版本](https://github.com/shinanyan/AltDusB/releases/latest)**

> **非官方 APatch 移植版。** 原项目只支持 KernelSU。本仓库修改自 [LSPosed/AltDusB](https://github.com/LSPosed/AltDusB)（它是 [Dr-TSNG/altdb](https://github.com/Dr-TSNG/altdb) 0.4.0 的 fork，增加了 USB），使其也能在 APatch 上运行。请不要向上游项目反馈本移植版的问题。

## 移植状态

| | 在 APatch 上 |
| --- | --- |
| **可用** | TCP 配对与连接、shell、`su`、PTY、`push`/`pull`、`forward`、`adb root`/`unroot`、`logcat`、USB“永久”模式、开机自启、模块操作按钮 |
| **未测试** | USB“仅开机”模式、`reverse` 实际传数据、mDNS 自动连接、独立 PTY、卸载模块、APatch 软重启 |
| **不支持** | APatch 默认的 magiskpolicy 以外的策略模式 |

只在一台 Android 12（内核 4.19、APatch `11313`、KernelPatch `0.14.0`）设备上测试过。KernelSU 的代码保留，但没有重新测试。与 KernelSU 的差异和原因见[架构文档的 APatch 一节](docs/ARCHITECTURE.md#apatch)。

## 特点

- **网络传输使用 TLS 1.3**：TCP 连接用 6 位配对码（SPAKE2）配对，并按电脑逐一授权，不会退回明文。`vsock` 通过 TLS 直接认证虚拟机宿主（CID 2），无需配对。
- **权限隔离**：解析网络数据的进程没有 root 权限，运行在单独的 `altdb_net` 域（APatch：UID 9999，不属于任何应用，启动时会检查它确实拿不到 root；KernelSU：UID 2000，并禁止提权）。每个 ADB 服务都在各自的子进程里运行。
- **日常 ADB 功能**：交互与非交互 shell、`push`/`pull`、安装和卸载应用、`logcat`、`reboot`、`forward`/`reverse` 端口转发。
- **网络灵活**：默认绑定已连接的 Wi-Fi（IPv4）并开启 mDNS 发现，也可以指定以太网、VPN、移动网络等网卡，按网卡绑定并过滤入站连接。
- **启动与共存**：在 `post-fs-data` 阶段提前启动；系统调试开启时自动让出；仅重启系统框架时保留现有连接。
- **自带 WebUI**：查看状态、复制命令、显示配对码、修改设置、管理电脑和查看诊断日志，支持英文和简体中文。

## 要求

- **Android 11+**（API 30+），**ARM64**（`arm64-v8a`）
- **APatch**（在 `11313` 上验证），或 **KernelSU v3.2.5**（`32525`）及以上
- 电脑上有标准的 **`adb`**，并且：
  - **TCP**：能通过 IPv4 访问设备
  - **vsock**：支持 `AF_VSOCK` 的虚拟机环境

## 快速开始（TCP）

1. 在 APatch 中安装模块 ZIP，然后重启。（KernelSU：在管理器中安装，支持热安装的版本会立即启动。）
2. 关闭系统的 **USB 调试**和**无线调试**。只要其中一个开着，altdb 就会暂停，“开始配对”也不能点。
3. 打开模块的 **WebUI**，点**开始配对**。
4. 在电脑上运行 WebUI 显示的命令，输入 6 位配对码：

   ```sh
   adb pair <设备IP>:<配对端口>
   adb connect <设备IP>:<通信端口>
   ```

> 配对端口和通信端口不同。配对窗口开放 5 分钟，成功配对一次后自动关闭。以后直接用 `adb connect` 连接，或让 `adb` 通过 mDNS 发现设备。

## 开关与共存

- **启用 / 停用**：用 WebUI 顶部的开关、模块的**操作**按钮，或 `altdb ctl toggle`。停用状态会保存，并断开现有连接。
- **与系统调试共存**：系统的 USB 调试或无线调试开启时（或系统 `adbd` 仍在运行时），TCP 和 `vsock` 都会自动暂停，并关闭监听和连接。关闭系统调试且 `adbd` 停止后自动恢复，权限回到 `shell`。

## 设置

所有选项都在模块的 WebUI 中：

| 设置 | 默认 | 说明 |
| --- | --- | --- |
| **传输后端** | `TCP` | 选择 `TCP` 或 `vsock`。切换会断开连接并关闭配对；TCP 的设置会保留，在 `vsock` 模式下隐藏。 |
| **USB** | `关闭` | `仅开机`：在 Android 启动完成前提供救援连接。`永久`：启动后也会响应 USB 连接。系统 adbd 优先。 |
| **通信端口**（TCP） | `随机` | 随机端口，或固定端口（`1024–65535`）。端口被占用时会报错。`vsock` 始终使用 `5555`。 |
| **mDNS 自动发现**（TCP） | `开` | 在已绑定的局域网网卡（Wi-Fi / 以太网）上广播连接和配对服务。不支持组播的网卡会跳过，不影响启动。 |
| **绑定网卡**（TCP） | `自动 (Wi-Fi)` | 不选时自动绑定已连接的 Wi-Fi（IPv4）；选择后只绑定所选网卡（以太网、VPN、移动网络等），并过滤其他网卡的入站连接。 |
| **允许 adb root** | `关` | 允许用 `adb root` / `adb unroot` 切换**之后新开**的服务的权限，不影响已建立的连接和正在运行的服务。更改此设置会断开现有连接；服务重启后回到 `shell`。 |
| **独立 PTY** | `关` | 在单独的 `devpts` 中分配新终端，shell 仍在原来的挂载空间。需要重新打开终端的程序应使用已有的文件描述符或 `/dev/tty`，不要用 `tty` 返回的路径。 |
| **已配对电脑**（TCP） | — | 撤销后立即断开该电脑，需重新配对才能连接。 |
| **语言** | `跟随系统` | 跟随系统语言，或在设备上单独保存选择（`English` / `简体中文`）。 |

### 权限、Shell 环境与升级

- 连接默认使用 `shell` 权限。**APatch 始终允许 `shell` 获取 root**，所以任何已配对的电脑都能运行 `su`，和系统 `adb` 一样，关闭“允许 adb root”也是如此。只配对你信任的电脑。在 KernelSU 上，`su` 取决于它对 `shell` 的授权。
- 想直接以 root 操作：开启**允许 adb root**，再运行 `adb root`。之后新开的 shell 和 `push`/`pull` 都以 root 运行，可直接读写受保护的路径。它适用于 TCP 和 `vsock`，不适用于 USB；运行 `adb unroot` 或服务重启后回到 `shell`。
- `adb root` 之后，新 shell 的 `PATH` 会加上 `/data/adb/ap/bin`，交互式 shell 会加载 `/data/adb/ap/.aprc`（如果存在）；KernelSU 对应 `/data/adb/ksu/bin` 和 `/data/adb/ksu/.ksurc`。非交互命令（`adb shell <命令>`、`adb exec-out <命令>`）不会加载。
- 更新模块会保留设置和已配对电脑。APatch 需要重启才生效；KernelSU 热安装会重启服务并断开现有连接。卸载会删除 altdb 自己的数据目录（`/data/adb/altdb`）。

## USB

先通过 TCP 配对一次电脑，再在设置里打开 **USB**。之后标准 adb 客户端可以用同一密钥离线连接。USB 使用 ADB AUTH 认证，传输不加密，请使用可信的数据线和电脑。shell、PTY、exec 和文件传输以 Android shell 用户运行，在 APatch 上仍可使用 `su`。USB 不提供新配对、`adb root` 和端口转发。

USB 需要支持设备模式的控制器、带有配置的 ConfigFS gadget 和 FunctionFS。程序在运行时识别布局，支持只有一个 gadget 或没有 MTP 的情况，不会创建或删除 gadget。不同固件的支持情况不同。添加接口或交还给系统时，其他 USB 功能可能短暂中断；重新识别后请新开 shell。可在**诊断日志**里查看 USB 事件。“活跃会话”只统计网络连接。

## vsock 后端

在 WebUI 中选择 **vsock**（或在配置中设置 `"backend": "vsock"`）。它完全不依赖 Wi-Fi、以太网和 IP 地址。

- 监听 `AF_VSOCK` 端口 `5555`，只接受来自虚拟机宿主（`CID 2`）的 TLS 1.3 连接。
- 宿主在 TLS 握手时证明持有自己的 ADB 密钥，没有配对步骤，也不使用配对记录，因此运行该虚拟机的宿主都能直接连接。
- 可直接配合 SuperAVD 的宿主桥接使用。在 Linux 宿主上，把虚拟机端点转发到本机回环地址（只绑定 `127.0.0.1`，因为能访问这个端口的程序都会获得宿主的 ADB 权限）：

```sh
socat TCP4-LISTEN:15555,bind=127.0.0.1,reuseaddr,fork VSOCK-CONNECT:<GUEST_CID>:5555
adb connect 127.0.0.1:15555
```

## 命令行

程序位于 `/data/adb/modules/altdb/bin/altdb`（命令行输出始终为英文）：

```sh
altdb ctl status       # 查看状态、地址、配置和已配对电脑（JSON）
altdb ctl toggle       # 启用或停用 altdb
altdb ctl pair-start   # 开启 5 分钟的 TCP 配对窗口
altdb ctl pair-stop    # 关闭当前配对窗口
altdb ctl logs         # 查看最近的事件
altdb doctor           # 检查 root 管理器和权限隔离
```

## 范围与排查

- **不支持**：JDWP/IDE 调试、增量安装、`remount`、`verity` 和 recovery sideload。部分命令仍受设备权限限制。
- **连不上时**：查看 WebUI 里的状态原因和**诊断日志**，确认系统的 USB 调试和无线调试都已关闭；服务不可用时运行 `altdb doctor`；也可以手动运行页面上显示的 `adb connect` 命令。连接卡顿时先 `ping` 设备，排除 Wi-Fi 丢包。

## 文档

- [架构与安全边界](docs/ARCHITECTURE.md)
- [构建与开发](docs/BUILD.md)
- [验证记录](docs/VALIDATION.md)（来自上游项目，基于 KernelSU）

## 许可证

[Apache-2.0](LICENSE)，与上游项目相同。
