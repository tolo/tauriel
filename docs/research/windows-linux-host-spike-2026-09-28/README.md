# Windows and Linux native host spike, 2026-09-28

Question: can stock Dart run Tauriel while a small native helper owns the webview UI thread and event loop, with reliable startup and shutdown? This probes the process composition in [ADR-006](../../adrs/006-shell-process-composition.md), using the Shelf Handler seam in [ADR-004](../../adrs/004-transport-seam.md) and the packaged assets described in [ADR-003](../../adrs/003-asset-resolution-strategy.md). Source revision: `03e33b964b575c571ce806f55fa7e8f8af798e40` on `feature/mvp`. Nothing here changes the production shell.

## Results

| Platform and display | Result | Evidence |
| --- | --- | --- |
| Ubuntu 24.04.3 ARM64, GNOME Wayland | **VALIDATED** | JIT and AOT rendered the real starter todo Handler in WebKitGTK 4.1. The AOT run logged `visible=1 mapped=1 active=1`, the browser assertions below, and exit 0. [AOT log](logs/ubuntu-wayland-aot.log), [rendered WebKit snapshot](ubuntu-wayland-webkit.png). |
| Ubuntu 24.04.3 ARM64, GTK X11 backend through Xwayland | **VALIDATED** | JIT and AOT made the same assertions and exited 0. [AOT log](logs/ubuntu-x11-aot.log), [rendered WebKit snapshot](ubuntu-x11-webkit.png). This was Xwayland inside a Wayland session, not a standalone Xorg login. |
| Windows 11 Pro 10.0.26200.9457 ARM64 | **VALIDATED** | JIT and AOT rendered the same Handler in WebView2, made the browser assertions, closed the window, and exited 0. [AOT log](logs/windows-aot.log), [native desktop capture](windows-aot-window-live.png). |

These are feasibility verdicts for the tested ARM64 VMs. The temporary `ProbeShell` implements Tauriel's `ShellLifecycle` and is passed into real `Tauriel.run`/`FfiShell`; the production `NativeLibraryResolver` remains macOS specific. No x86-64, standalone Xorg session, installer, code signing, or release distribution was tested.

## What the probe proved

The Dart process runs the real starter todo `TaurielApp` and its Shelf Handler. Templates, web files, and component assets come from the repository. The helper only opens a native webview at the loopback URL, owns its UI loop, and watches the Dart parent. Browser assertions run inside WebKitGTK or WebView2, not from a separate HTTP client. The Linux helper returns observations through the page title; the Windows page posts its report to the temporary `probe-report` command.

| Required behavior | Observed on both platforms |
| --- | --- |
| Real page and assets | Page contains `Make today count.`; three frontend asset requests returned `[200,200,200]`; saved screenshots show the styled page. |
| Mutation, headers, CSRF | Browser POST without CSRF returned 403. With the page's token it returned 200; Handler received `title=Browser%20mutation&note=body%20verified`, parsed title `Browser mutation`, and `X-Probe-Header: browser-value`. |
| Progressive SSE and reconnect | First connection received `: connected` then `event: probe` sequence 2. A new connection received a fresh handshake then sequence 3. The browser read stream chunks before the connection ended. |
| Close and process failure | A timer invoked the native close path (`gtk_window_close` on Linux, `WM_CLOSE` on Windows), producing helper exit 0. In AOT runs, killing the Dart parent, killing the helper, and intentionally failing the server isolate left neither process alive and closed the HTTP listener. Linux [parent](logs/ubuntu-life-parent-death.result), [helper](logs/ubuntu-life-helper-death.result), and [server](logs/ubuntu-life-server-failure.result) command results show `PARENT_STATE=gone HELPER_STATE=gone HTTP_STATUS=000`. The Windows lifecycle command reported `PARENT_ALIVE=False HELPER_ALIVE=False HTTP=closed` in all three cases; see [parent](logs/windows-life-parent-death.out), [helper](logs/windows-life-helper-death.err), and [server](logs/windows-life-server-failure.err) process logs. |
| Packaged AOT | `dart compile exe` worked on each guest. Running from `bundle/bin` resolved `../Resources/{templates,web,assets}` and the native helper. Linux resolved adjacent `libwebview.so.0.12` plus system WebKitGTK; Windows resolved adjacent `webview.dll` plus installed WebView2 Runtime. |

The Linux AOT and JIT logs contain Mesa/libEGL warnings but did render and complete. The Parallels host capture did not show the Linux window despite GTK reporting a visible, mapped, active window; the saved WebKit snapshots verify its rendered content. The Windows screenshot is a desktop capture of the actual native window.

## Reproduce

The [probe source archive](probe-source.tar.gz) contains only temporary files originally kept in `.agent_temp/windows_linux_host/`. Extract it there from the repository root. The scripts assume Ubuntu's repository copy at `/home/parallels/tauriel-sdk` and the Windows guest's Parallels shared drive at `Z:\Repos\Libs\tauriel\tauriel-sdk`; edit those literals if needed. `run_linux.sh` is invoked on the macOS host over SSH to `parallels@10.211.55.4`; the other Linux scripts run inside Ubuntu. Each `windows_*.cmd` and `windows_lifecycle.ps1` runs inside Windows.

1. Use the pinned `webview` 0.12.0 source at `.agent_temp/webview-0.12.0`, Git SHA `3ab4b5d722438fc8a13e6ca830c5e2372d19a01d`. No fork patches are needed.
2. Ubuntu: install `libwebkit2gtk-4.1-dev`, `libgtk-3-dev`, `pkg-config`, `cmake`, and GCC. The tested guest had Dart 3.13.0 `linux_arm64`, GCC 13.3, and WebKitGTK runtime 2.52.6. Build webview with `cmake -S .agent_temp/webview-0.12.0 -B .agent_temp/webview-build -DWEBVIEW_BUILD_DOCS=OFF -DWEBVIEW_BUILD_EXAMPLES=OFF -DWEBVIEW_BUILD_TESTS=OFF -DWEBVIEW_BUILD_STATIC_LIBRARY=OFF`, then `cmake --build .agent_temp/webview-build`. Run `dart pub get`, `bash .agent_temp/windows_linux_host/build_linux.sh`, and `bash .agent_temp/windows_linux_host/package_linux.sh` inside the Ubuntu repo copy. From the host run `bash .agent_temp/windows_linux_host/run_linux.sh wayland aot` or `x11 aot`; replace `aot` with `jit` for source execution. Inside Ubuntu, run `bash .agent_temp/windows_linux_host/lifecycle_linux.sh parent-death`, `helper-death`, and `server-failure` separately.
3. Windows: install Dart 3.13.2 `windows_arm64`, VS Build Tools 2022 17.14.41 with ARM64 C/C++ tools and Windows SDK 26100, CMake 4.4.3, and WebView2 Runtime 153.0.4234.48. Copy the repository's `apps/`, `packages/`, `pubspec.yaml`, `pubspec.lock`, and `analysis_options.yaml` into `.agent_temp/windows_linux_host/windows_workspace`, preserving paths. Copy the starter's `apps/tauriel_cli/templates/default/` to `windows_workspace/templates/default/`, and `probe.dart` to `windows_workspace/.agent_temp/windows_linux_host/probe.dart`. The webview source sits beside `CMakeLists.txt` at `.agent_temp/webview-0.12.0`; CMake fetches the WebView2 SDK specified upstream (1.0.1150.38). Run `windows_setup.cmd`, `windows_build.cmd`, `windows_package.cmd`, then `windows_run.cmd` (AOT) or `windows_jit.cmd`. Run `powershell -File windows_lifecycle.ps1 parent-death`, `helper-death`, and `server-failure` separately.

The AOT artifact hashes below identify the exact tested binaries; they are not included in the compact bundle. `SHA256SUMS` verifies the source archive and screenshots. Logs retain URLs, PIDs, and process exit traces, so reruns should compare assertions rather than those instance values.

| Binary | SHA-256 |
| --- | --- |
| Ubuntu `bundle/bin/probe` | `16a7c2c40fe7c3d073a451a6b3961f46bf88e6bb3944d14973c9047ce2165ac2` |
| Ubuntu `bundle/bin/tauriel_shell` | `f742ea87bb33da0ea1dfd743a0c0df18dedae6eab4633f6c6166445ca8ade89a` |
| Ubuntu `bundle/bin/libwebview.so.0.12` | `29da2fb03f1366606c790ec1f4db6ec2a168a5ee1146b156a9920ae82c4f6c48` |
| Windows `windows-bundle/bin/probe.exe` | `ac6ca659dfbbd083a892e2206fc697a6e750e05e8593518c8ea2cf048e889504` |
| Windows `windows-bundle/bin/tauriel_shell.exe` | `641b010c72d7eb032e257249de4cf1ed863bc268e0faecfd11e9fe3db7f176d4` |
| Windows `windows-bundle/bin/webview.dll` | `d46bf96596ad63d6cfba4a3f88ce30943dfee2056eac9e7784e5dc83fef6bef8` |

## Production implications and remaining risks

- Add Windows and Linux helper selection, asset resolution, and packaging to the production shell and `tauriel build`; this probe supplied those pieces outside the package. Keep Dart as the server parent and the native helper as UI-loop owner.
- On Linux, `PR_SET_PDEATHSIG` followed the spawning thread and initially terminated the helper during normal startup. The passing probe watches the parent process with `pidfd_open` and also handles stdin EOF. Production needs an explicit process-level parent watcher and an OS compatibility policy for `pidfd_open`.
- On Windows, calling `webview_terminate()` from a watchdog thread initially left an orphan helper because its Windows implementation posts quit to the caller thread. The passing probe posts `WM_CLOSE` to the UI window, which exits its own loop. Production must keep this UI-thread dispatch rule.
- Test x86-64 Linux and Windows, a standalone Xorg session, runtime dependency absence/update behavior, install paths, and release packaging before claiming platform support. The current VM evidence covers ARM64 only.

Environment limit: the available Windows VM repeatedly auto-paused. A later supplemental rerun through `prlctl exec` found no `Z:` Parallels shared drive in that exec session, so it could not save another copy of the lifecycle command's stdout. The earlier Windows AOT/JIT and all three lifecycle runs completed, and their process logs are preserved here. No x86-64 VM or standalone Xorg session was available.

Repository checks on the host: `dart test packages/tauriel_core` passed 53 tests; `dart test packages/tauriel_ffi` passed 20; `dart analyze packages/tauriel_core packages/tauriel_ffi` reported no issues. **NOTICED BUT NOT TOUCHING:** full-repository `dart analyze` exited 3 with 26 existing issues under `docs/research/ios-deep-spike-evidence/src` (including unresolved `package:ffi`). Those files were outside this spike.
