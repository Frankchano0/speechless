# 设置备份模板（可选）

脱敏模板位于 `Speechless.app/Contents/Resources/ForkAssets/settings-backup/typewhisper-demo-backup.json`，也可从本 Skill 的 `assets/settings-backup/typewhisper-demo-backup.json` 查看。它与仓库内 `TypeWhisper/Resources/ForkAssets/settings-backup/typewhisper-demo-backup.json` 同源，不含真实历史、词典、提示词、记忆或凭据。

模板包含：1 条全局「转写校对（仅复制）」工作流、2 条演示词典（Tableau、Q一→Q1）、1 条片段（输入复核说明）、6 条提示词动作、4 组演示快捷键和基础偏好。`plugins`、`history`、`profiles` 为空；`updateChannel` 为 null。内置插件不会通过该模板重装。

## 使用方式

1. 先完成 Speechless 首次引导，确认识别引擎可用；需要本地文本处理时再部署 Ollama 路由。
2. 打开设置 → 高级 → 设置备份 → 导入，选择 `typewhisper-demo-backup.json`。
3. 已有配置的 Mac 选择 **merge**，逐项看导入报告；偏好字段可能会覆盖旧值，快捷键只填空槽，冲突会跳过。不要在不了解影响时用 replace 模式。
4. 备份不包含引擎/模型选择、OpenAI Compatible URL、API 密钥、麦克风权限、外设映射、记忆正文和启动项；导入后逐项手动补齐并在界面核对。

## 导入后核对

- 「工作流」中有已启用的「转写校对（仅复制）」，全局触发、仅复制、不自动回车。
- 「词典」有两条演示项；「片段」有「输入复核说明」；提示词动作有六项。
- OpenAI Compatible 实际指向路由端口（默认 11436，以启动为准）；Clipboard Only 与 Local Vector Memory 已内置，无需再安装 bundle。
- 四组快捷键按实际需要启用；录音器快捷键 Fn+Control+R 尚需目标机验证。
- 如导入失败或与旧配置冲突，保留导入报告和原配置，恢复导入前备份后再排查。

## 安全与回退

合并导入前导出当前设置作为备份；回退时只移除此次新增条目并恢复被改动的偏好/快捷键。若模板或导出中疑似出现个人信息，停止共享并替换模板；不要将真实凭据或私人历史写入公开仓库。
