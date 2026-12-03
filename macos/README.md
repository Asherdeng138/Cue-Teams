# Cue Teams for macOS / macOS 版

[English](#english) · [简体中文](#简体中文)

## English

Native SwiftUI community **preview** for **macOS 13 or later**, with a universal Apple Silicon + Intel app. It saves Teams desktop's own live captions through macOS Accessibility. It does not record audio, run another speech recognizer, use a browser extension, or upload meetings to a server.

### Install and start

1. Download the macOS DMG or ZIP from this repository's macOS preview release.
2. Open the DMG and drag **Cue Teams.app** to **Applications**; or extract the ZIP and move the app to Applications. Keep the app bundle intact.
3. Launch it. This preview is **ad-hoc signed, not Apple-notarized**, so macOS may block its first launch. Follow the system's **System Settings → Privacy & Security → Open Anyway** flow if your organization's policy permits. Do not disable Gatekeeper globally.
4. Allow the app in **System Settings → Privacy & Security → Accessibility**. The app has Request Access, Open Settings and Recheck buttons. After granting access, recheck and start again; if macOS requests a restart of the app, reopen it.
5. In Teams **desktop**, join your meeting and enable **live captions**, keeping the meeting and caption panel accessible. The app does not join meetings or click Teams controls for you.
6. Enter a meeting / file name, choose a save folder, and click **Start Saving**. Use the meeting-window picker if automatic selection finds no caption rows.
7. Confirm actual names and text appear and the **saved** count increases. A waiting state does not mean captions were captured. Missing names are explicitly marked unknown.

If changing versions, macOS may require granting Accessibility access again because this preview does not have a stable Developer ID signing identity.

### Features

- Native rounded macOS layout, with Chinese / English interface selection.
- Speaker labels and Unicode names retained as Teams provides them; no name guessing from avatar initials.
- Evolving caption updates, separate identical replies by different speakers, TXT / JSON autosave.
- File name and folder controls on the main window; save-folder preference is remembered. Apply Changes copies the current project to the new location and keeps previous files.
- **Save and Close Project** finishes the current meeting while keeping the app open. **New Project** starts a clean project without restarting, retaining the save folder. Failed saves retain current text.
- **Stop Saving** pauses capture; starting again resumes the same project. Use New Project for a separate meeting.
- Editable transcript, TXT-copy export, and reader diagnostics that omit caption values and participant names.

Shortcuts: **⌘N** new project, **⌘S** save, **⇧⌘W** save and close project, **⇧⌘S** export a TXT copy.

Default records: your Documents folder under `Cue Teams/Recordings`; choose any writable folder in the UI. Directory and language preferences use macOS UserDefaults for the app. Records are unencrypted local TXT / JSON files. While editing a transcript, existing manual edits are retained; incoming new rows append, and automatic corrections do not overwrite manually edited history.

### Compatibility and verification boundaries

The app is designed around caption containers exposed by Teams' accessibility tree. macOS permission, the Teams version, language, window visibility and organization policy can affect access. The reader requires a live-meeting control and a recognized caption region; it does not fall back to scraping the chat window. If the layout is ambiguous, it reports waiting / diagnostics rather than guessing speaker names.

CI compiles and tests on real GitHub-hosted **Apple Silicon and Intel Macs**, builds the universal application, verifies its ad-hoc signature, and runs a synthetic save / migration / new-project self-test. **This is not a real Teams meeting test.** Actual live-caption capture needs confirmation on a user's Mac with at least two speakers. macOS 13 is the deployment target; CI runs newer macOS images, so macOS 13 itself is not separately certified.

No tool can recover captions that disappeared before capture began, hidden identities, or the people behind a shared meeting-room microphone. UI changes or polling gaps can cause missed or duplicate captions. Keep the caption panel visible and check the output early in a meeting.

### Developer commands (Mac with Xcode command-line tools)

```bash
swift test --package-path macos
swift run --package-path macos CueTeamsMac
bash macos/Scripts/build.sh
```

Build outputs in `dist/macos/`: universal `.app`, `.zip`, `.dmg`, and SHA256 checksums. The GUI and native Accessibility reader require macOS; Windows cannot compile or validate those APIs locally. No third-party Swift package dependencies are used. Bundled source credit is retained under the original MIT license.

Implementation references: [Apple Accessibility API](https://developer.apple.com/documentation/applicationservices/axuielement_h), [Microsoft Teams captions](https://support.microsoft.com/en-us/teams/meetings/use-live-captions-in-microsoft-teams-meetings). Public compatibility research in [earshot](https://github.com/Bouliw/earshot) confirmed Teams can expose a caption group and text through Accessibility; no earshot code or assets were copied.

## 简体中文

这是原生 SwiftUI **预览版**，面向 **macOS 13 及以上**，通用应用同时支持 Apple Silicon 和 Intel。通过系统辅助功能读取 Teams 桌面版自身的字幕，不录音、不重新做语音识别、不使用浏览器插件，也不上传会议。

### 安装与使用

1. 在本仓库的 macOS 预览版 Release 下载 DMG 或 ZIP。
2. 打开 DMG，把 **Cue Teams.app** 拖到 **Applications / 应用程序**；或解压 ZIP 后把应用移到应用程序。保留完整 app 包。
3. 本预览版采用临时签名，**没有 Apple 开发者公证**。首次打开若被拦截，在组织政策允许的情况下，按系统提示进入“系统设置 → 隐私与安全性 → 仍要打开”。不要全局关闭 Gatekeeper。
4. 在“系统设置 → 隐私与安全性 → 辅助功能”中允许 Cue Teams。软件提供“申请权限”“系统设置”“重新检查”按钮。授权后重新检查并开始；若系统要求重启软件，请重新打开。
5. 进入 Teams **桌面客户端**会议，手动开启实时字幕，保持会议窗口和字幕面板可访问。软件不代你加入会议或点击 Teams 控件。
6. 在主界面填写文件名、选择保存文件夹，点击“开始保存字幕”。自动选择失败时，手动选择会议窗口。
7. **确认姓名和正文出现，且已保存计数增长。** 等待状态不代表采集成功；姓名不可取得时会明确标记未知。

更新版本后，系统可能需要重新授予辅助功能权限，因为此预览版没有稳定的 Developer ID 签名身份。

### 与 Windows 版对应的功能

- 原生 macOS 圆角界面，可切换中文 / English。
- 保留 Teams 提供的原文和姓名，包括中文、括号、逗号等，不根据头像缩写猜姓名。
- 同一字幕行修订、不同发言人相同短句分别记录，自动保存 TXT / JSON。
- 主界面改文件名、选择并记住保存目录；“应用更改”会复制到新位置，旧文件保留。
- “保存并关闭项目”保存当前会议并保持软件打开；“新建项目”在同一窗口准备下一场，保留保存目录。保存失败时不会清空字幕。
- “停止保存字幕”暂停采集，重新开始会继续同一项目；不同会议请使用“新建项目”。
- 可编辑字幕、导出 TXT 副本；读取诊断不包含发言人姓名或字幕正文。

快捷键：**⌘N** 新建，**⌘S** 保存，**⇧⌘W** 保存并关闭项目，**⇧⌘S** 导出 TXT 副本。

默认保存到“文稿 / Documents”中的 `Cue Teams/Recordings`，也可自选可写目录。目录与语言偏好保存在 macOS 的 UserDefaults。字幕为未加密的本地 TXT / JSON。手动编辑内容后，新字幕继续追加；已有手动编辑不会被字幕自动修订覆盖。

### 已验证范围与限制

软件只接受 Teams 活跃会议中的字幕区域，不会退回抓取聊天窗口；布局有歧义时显示等待 / 诊断，不猜测姓名。系统授权、Teams 版本、界面语言、窗口可见性和组织策略均可能影响读取。

CI 在 GitHub 的 **Apple Silicon 和 Intel 真正 Mac 环境**中编译、运行合成数据测试，构建通用 app 并校验临时签名；**这些不能替代真实 Teams 会议实测**。仍需在使用者的 Mac 上以至少两名发言人验证。macOS 13 是最低编译目标，CI 使用较新系统，未单独认证 macOS 13。

开始前已经消失的字幕无法补回，隐藏身份、多人共用麦克风也不能恢复真实个人。Teams 改版或轮询间隔可能导致漏采 / 重复。请在会议开头确认姓名、正文和文件都正常。

### 开发与许可

在安装 Xcode 命令行工具的 Mac 上运行上方开发命令。输出包括通用 app、ZIP、DMG 和 SHA256 校验文件。Windows 不能本地编译这些系统 API。

原项目 Digitalgrub Cue 的 MIT 声明保留；macOS 目录为针对同一需求重新实现的原生版本。没有第三方 Swift 包依赖，也没有复制 earshot 的代码或资产。请依照适用的会议规则保存和分享字幕。
