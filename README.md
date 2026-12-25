# altdb for APatch

**English** | [简体中文](README.zh-CN.md)

A standalone ADB daemon for rooted Android devices, with TLS over TCP, optional USB access and guest-to-host `vsock`. Turn off system USB debugging and keep using the standard `adb` client. Pairing, ports, interfaces, and permissions are managed from the module WebUI. System `adbd` and its existing keys are left untouched.

**[Download the latest release](https://github.com/shinanyan/AltDusB/releases/latest)**

> **Unofficial APatch port.** The original project supports KernelSU only. This fork modifies [LSPosed/AltDusB](https://github.com/LSPosed/AltDusB), itself a fork of [Dr-TSNG/altdb](https://github.com/Dr-TSNG/altdb) 0.4.0 that adds USB, so that it also runs under APatch. Please do not report problems with this port to the upstream projects.

## Port Status

| | On APatch |
| --- | --- |
| **Working** | TCP pairing and connection, shell, `su`, PTY, `push`/`pull`, `forward`, `adb root`/`unroot`, `logcat`, USB in `Always` mode, start at boot, Action button |
| **Untested** | USB `Boot only` mode, `reverse` data transfer, mDNS auto-connect, Private PTY, module uninstall, APatch soft reboot |
| **Not supported** | APatch policy modes other than the default magiskpolicy mode |

Tested on a single Android 12 device with kernel 4.19, APatch `11313` and KernelPatch `0.14.0`. The KernelSU code path is kept but was not retested. See [APatch](docs/ARCHITECTURE.md#apatch) for what differs from KernelSU and why.

## Highlights

- **TLS 1.3 for network transports**: TCP connections use 6-digit SPAKE2 pairing and per-host key authorization with no plaintext fallback. `vsock` authenticates the VM host (CID 2) directly via TLS without pairing.
- **Privilege separation**: Network parsing runs in an unprivileged `altdb_net` worker (APatch: UID 9999, which belongs to no app and is checked at startup to have no root access; KernelSU: UID 2000 with root escalation blocked), while each ADB service runs in its own isolated child process.
- **Everyday ADB support**: Interactive and non-interactive shell, `push`/`pull` file sync, app install/uninstall, `logcat`, `reboot`, and `forward`/`reverse` port forwarding.
- **Flexible networking**: Auto-binds active Wi-Fi IPv4 interfaces with mDNS discovery by default, or bind specific interfaces (Ethernet, VPN, cellular) with per-interface socket binding and ingress filtering.
- **Clean lifecycle**: Starts early during `post-fs-data`, yields automatically whenever system debugging is enabled, supports KernelSU hot install, and preserves active sessions across framework-only soft restarts.
- **Built-in WebUI**: Live status, one-tap copy commands, pairing code display, settings, host management, and diagnostics in English and Simplified Chinese.

## Requirements

- **Android 11+** (API 30+) on **ARM64** (`arm64-v8a`)
- **APatch** (verified with `11313`), or **KernelSU v3.2.5** (`32525`) or later
- A computer with standard **`adb`** installed:
  - **TCP**: reachable IPv4 network
  - **vsock**: VM environment with `AF_VSOCK` transport

## Quick Start (TCP)

1. Install the module ZIP in APatch and reboot. (KernelSU: install it in KernelSU Manager; versions with hot install start altdb immediately.)
2. Disable system **USB debugging** and **Wireless debugging**. While either is on, altdb stays paused and **Start pairing** is unavailable.
3. Open the module **WebUI** and select **Start pairing**.
4. Run the commands shown in the WebUI on your computer and enter the 6-digit pairing code:

   ```sh
   adb pair <PHONE_IP>:<PAIRING_PORT>
   adb connect <PHONE_IP>:<CONNECTION_PORT>
   ```

> Pairing and connection use different ports. A pairing window stays open for 5 minutes and closes automatically after one successful pairing. Afterward, reconnect with `adb connect` directly (or let `adb` discover the device via mDNS).

## Controls & Coexistence

- **Enable / disable**: Toggle altdb using the WebUI master switch, the module **Action** button, or `altdb ctl toggle`. Turning it off persists the state and disconnects active sessions.
- **System debugging coexistence**: Both TCP and `vsock` backends automatically pause while system USB or wireless debugging is enabled (or system `adbd` is running), closing listeners and sessions. Once debugging is turned off and `adbd` has stopped, altdb resumes automatically in `shell` mode.

## Settings

All options are configured from the module WebUI:

| Setting | Default | Description |
| --- | --- | --- |
| **Transport backend** | `TCP` | Choose between `TCP` and `vsock`. Switching disconnects sessions and closes pairing; TCP settings are saved while hidden in `vsock` mode. |
| **USB** | `Off` | `Boot only` provides rescue access until Android finishes booting. `Always` also watches for USB connections after boot. System adbd has priority. |
| **Connection port** *(TCP)* | `Random` | Use a random port or a fixed port (`1024–65535`). Port conflicts are reported as an error. `vsock` always listens on port `5555`. |
| **mDNS discovery** *(TCP)* | `On` | Advertises connection and pairing services on bound LAN interfaces (`Wi-Fi` / Ethernet). Interfaces that reject multicast are skipped without blocking startup. |
| **Network interfaces** *(TCP)* | `Auto (Wi-Fi)` | Automatically binds active Wi-Fi IPv4 interfaces when none are selected, or binds only selected interfaces (Ethernet, VPN, cellular, etc.) with per-interface socket binding and ingress filtering. |
| **Allow adb root** | `Off` | Permits `adb root` / `adb unroot` to switch permissions for *new* services across connections without dropping TLS sessions or changing running services. Toggling this setting disconnects existing sessions; a service restart resets to `shell`. |
| **Private PTY** | `Off` | Allocates new terminal PTYs in a separate `devpts` instance while keeping the shell in its original mount namespace. Programs that reopen their terminal should use existing FDs or `/dev/tty` rather than the path returned by `tty`. |
| **Paired computers** *(TCP)* | — | Revoking a host immediately disconnects it; it must pair again to reconnect. |
| **Language** | `System` | Follows system locale (`English` / `简体中文`) or stores a manual override on the device. |

### Permissions, Shell Environment & Upgrades

- Sessions start with `shell` permissions by default. **APatch always grants root to `shell`**, so any paired computer can run `su`, exactly as with system `adb`, even when **Allow adb root** is off. Pair only computers you trust. On KernelSU, `su` follows its grant for `shell`.
- For direct root access, enable **Allow adb root** and run `adb root`. New shells and `push`/`pull` then run as root, including on protected paths. This applies to TCP and `vsock`, not USB, and returns to `shell` after `adb unroot` or a service restart.
- After `adb root`, new shells append `/data/adb/ap/bin` to `PATH`, and interactive shells load `/data/adb/ap/.aprc` when present (`/data/adb/ksu/bin` and `/data/adb/ksu/.ksurc` on KernelSU). Non-interactive commands (`adb shell <cmd>`, `adb exec-out <cmd>`) do not load it.
- Module updates preserve settings and paired computers. APatch needs a reboot to apply them; KernelSU hot install restarts the daemon and disconnects active sessions. Uninstalling removes altdb's own data directory (`/data/adb/altdb`).

## USB

Pair the computer over TCP once, then select **USB** in Settings. The paired key works offline with the stock adb client. USB uses ADB AUTH with no transport encryption. Use a trusted cable and host. Shell, PTY, exec and file sync run as the Android shell user, which can still use `su` on APatch. USB does not expose new pairing, adb root or port forwarding.

USB requires a device-mode controller, an existing ConfigFS gadget with a configuration, and FunctionFS support. The controller discovers the layout at runtime, including single-gadget setups and configurations without MTP. It never creates or deletes a gadget. Firmware support varies. Adding an interface or handing control back to Android can briefly interrupt other USB functions. Open a new shell after enumeration. Use **Diagnostics** to check USB events. The connection count covers the network backend.

## vsock Backend

Select **vsock** in the WebUI (or set `"backend": "vsock"` in the configuration). The `vsock` backend is completely independent of Wi-Fi, Ethernet, and IP addresses.

- Listens on `AF_VSOCK` port `5555` and accepts TLS 1.3 connections only from the VM host (`CID 2`).
- The host proves possession of its ADB key during the TLS handshake—no pairing step or pairing records are used, so any host running the VM can connect immediately with its own ADB key.
- Works directly with SuperAVD's host bridge. On a Linux VM host, forward the guest endpoint to loopback (bind only to `127.0.0.1`, as any client able to reach the bridge shares host ADB access):

```sh
socat TCP4-LISTEN:15555,bind=127.0.0.1,reuseaddr,fork VSOCK-CONNECT:<GUEST_CID>:5555
adb connect 127.0.0.1:15555
```

## CLI

The binary is installed at `/data/adb/modules/altdb/bin/altdb` (CLI output is always in English):

```sh
altdb ctl status       # Show daemon state, endpoints, config, and paired hosts (JSON)
altdb ctl toggle       # Enable or disable altdb
altdb ctl pair-start   # Open a 5-minute TCP pairing window
altdb ctl pair-stop    # Close the active pairing window
altdb ctl logs         # Show recent daemon events
altdb doctor           # Check the root manager and escalation isolation
```

## Scope & Troubleshooting

- **Not supported**: JDWP/IDE debugging, incremental installation, `remount`, `verity`, and recovery sideload. Some commands remain subject to device permissions.
- **Connection issues**: Check the status reason and **Diagnostics** log in the WebUI, confirm system USB/wireless debugging is off, run `altdb doctor` if the service is unavailable, and try the manual `adb connect` command shown on the page.

## Documentation

- [Architecture & Security Boundaries](docs/ARCHITECTURE.md)
- [Building & Development](docs/BUILD.md)
- [Validation Notes](docs/VALIDATION.md) (from the upstream project, on KernelSU)

The documents above are in Chinese.

## License

[Apache-2.0](LICENSE), the same as the upstream projects.
