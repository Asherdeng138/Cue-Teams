# macOS validation / 验证范围

Date / 日期：2026-12-03

- Native Swift code is tested on GitHub-hosted Apple Silicon and Intel runners; the workflow names the exact macOS images. Initial native checks also passed on macOS 15 on both architectures.
- 32 core XCTest cases cover Unicode / exact names, caption revision, repeated replies, missing names, chat exclusion, ambiguous layouts, safe file names, TXT / JSON saving, directory migration, save failure, project close/new and stale capture results.
- Each architecture also runs the actual application's `--self-test`, including GUI-model state, pending save settings, isolated preferences, multiple speakers, saving, relocation and separate meetings.
- The packaging workflow builds a universal arm64 + x86_64 binary, verifies both slices and its ad-hoc signature, runs the universal application's self-test, and creates a DMG / ZIP. Check the corresponding Actions run for the packaging result.
- The optional preview render uses synthetic content in the application's own view; it is not a screenshot of a real meeting.

**Not validated:** an actual Teams meeting on a user's Mac; the user's Accessibility authorization flow; every Teams UI version; macOS 13 itself. Synthetic tree fixtures do not prove that the current Teams client exposes the same hierarchy. This is a compatibility preview, not a guarantee of complete capture.

两种架构均使用真正的 GitHub Mac 环境编译及测试，不能替代实际 Teams 会议实测。32 项核心测试及实际 app 自检验证解析、姓名、保存、目录迁移、项目隔离和界面模型状态。通用包与临时签名校验由打包工作流执行，以相应 Actions 结果为准。

未验证用户实际 Mac 的 Teams 会议、系统授权操作、所有 Teams 界面版本，也未单独认证最低目标 macOS 13。需要在会议开始时检查至少两名发言人的姓名、正文及输出文件。
