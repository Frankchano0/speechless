# 从官方 TypeWhisper 1.9.0 迁移或手工复刻

适用于已有官方 TypeWhisper 1.9.0 直装版、或仅需在官方 App 复刻六个定制扩展的用户。若用户已安装 Speechless，请改走 [SKILL.md](../SKILL.md) 的原生首次引导与 `ForkAssets`，不要重复安装内置插件。

## 两个版本的区别

- Speechless 是上游 GPLv3 的定制 fork，已改名以遵守 `TRADEMARK.md`；非腾讯、非官方产品。
- Speechless 已移除商业许可证/Premium、iCloud Keychain 同步、云同步和 Sparkle 自动更新，非商业版破解。
- Speechless 保留社区插件市场、在线目录拉取和从本地 `.bundle` / ZIP 安装能力；插件仍放在用户数据目录 `~/Library/Application Support/TypeWhisper/Plugins/`。
- 官方 1.9.0 仍保留商业/同步/更新入口。两条路线不要混用插件 bundle，也不要将作者机器的私有配置当作通用预设。

## 手工复刻六个定制扩展

官方 TypeWhisper 1.9.0 已自带 Qwen3 ASR 与 OpenAI Compatible；需要额外复刻的是以下六个定制能力：

1. **腾讯云实时识别**：使用 `TypeWhisperPluginSDK/Plugins/TencentASRPlugin/` 源码（`local.tencentcloud.asr`，1.1.0，minHost 1.9.0，arm64）。
2. **Clipboard Only**：使用 `TypeWhisperPluginSDK/Plugins/ClipboardOnlyPlugin/` 源码（`com.frank.typewhisper.clipboard-only`）。
3. **Local Vector Memory**：使用 `TypeWhisperPluginSDK/Plugins/LocalVectorMemoryPlugin/` 源码（`com.frank.typewhisper.memory.local-vector`，1.0.0）。旧机 1.0.0 无表单，源码/新包 1.0.0 有管理表单；升级前备份记忆目录。
4. **Ollama 文字整理与路由**：按 [本地路由](local-router.md) 准备 Ollama、启动路由器并接入 OpenAI Compatible 与「转写校对（仅复制）」工作流。
5. **Karabiner 外设映射**：按 [外设与会议](hardware-meeting.md) 生成并校验鼠标/耳机规则与状态同步。
6. **会议说话人转录脚本**：按 [外设与会议](hardware-meeting.md) 构建本机说话人工具并运行分段转录。

官方直装版可用匹配的 `TypeWhisperPluginSDK.framework` 和 SDK module 编译插件；安装、启用、验收与回退按 [插件与资源](plugins.md)。Speechless 已把上述自建插件与 Qwen3/OpenAI Compatible 一起内置，不需要重复安装。
