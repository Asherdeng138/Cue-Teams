# 来源与改动

本项目衍生自 **Cue / meeting-copilot**，原作者 **Digitalgrub**。

- 原仓库：https://github.com/Digitalgrub-Org/meeting-copilot
- 基础版本：`v1.2.3`
- 基础提交：`3665cdc51e55bcf4cdb0ff0e4188c1600bdeca0e`
- 原版权声明：`Copyright (c) 2026 Digitalgrub`
- 原代码许可：MIT；[LICENSE](LICENSE) 原文完整保留。

此仓库由当前维护者整理，包含 AI 辅助完成的修改，保留原项目的大部分底层代码，不声称整个软件从零原创。

## 此衍生版本增加 / 修改的内容

- Teams 专用入口、原生字幕读取器和逐行结构化结果。
- 姓名与正文配对、Unicode 处理、字幕行修订及按发言人保留重复短句。
- 明确的等待 / 失败 / 保存状态，自动 TXT / JSON 保存。
- 主界面文件名和保存路径、记录中迁移和冲突避免。
- 浅色圆角界面、相关回归测试与便携构建配置。
- 公开发布整理：替换真实身份 / 客户示例、排除运行数据、重绘图标、增加本仓库文档和 Windows CI。

`live_capture.py` 基于上游修改；其他保留的原模块仍归原作者的版权声明覆盖。`UPSTREAM.json` 列出导入文件相对基础提交的关系，文本比较忽略 BOM 与换行差异。

没有包含原项目 `.git/` 历史，避免混入本地账号与路径元数据。基础提交可从上述公开原仓库核对。

## Native macOS implementation / 原生 macOS 实现

The `macos/` directory independently implements the same caption-saving and project workflow in Swift / SwiftUI with Apple's Accessibility API. Its ledger and project rules follow this derivative's existing behavior; the original Digitalgrub MIT notice is retained. No code or assets from earshot were copied; its public documentation / source was consulted to check Teams accessibility attribute compatibility. The macOS app icon is drawn by the included original build script.

`macos/` 为相同需求的 Swift / SwiftUI 原生实现，使用 Apple 辅助功能 API，字幕与项目规则沿用本衍生版，保留原作者 MIT 声明。参考 earshot 的公开资料核对 Teams 暴露的辅助功能属性，没有复制其代码或资产。Mac 图标由随源码提供的新绘图脚本生成。

## 资产

原项目的图标、Digitalgrub Logo 与宣传材料由原作者另行保留权利，不包含在此公开包中。这里的 `cue.ico` 为独立绘制的新图标，沿用文件名以兼容既有代码路径。商标名称用于说明兼容性与来源，不表示获得官方背书。
