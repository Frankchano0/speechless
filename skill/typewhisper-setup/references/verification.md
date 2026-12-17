# 验证记录与已知边界

更新日期：2026-12-17（Asia/Shanghai）。本文件记录本 Skill 与 Speechless 仓库当前资产的证据边界，不将配置状态、文件级演示和真实设备验收混同。

## 仓库事实核对（当前）

- `SetupWizardView.swift` 当前只提供「腾讯云混元 ASR 3.0（云端）」与「本机 Qwen3 ASR（离线优先）」两条路径；其他旧推荐模型逻辑不进入首次引导界面。
- 腾讯云保存路径：引导用 `KeychainService.save` 写入 `local.tencentcloud.asr.account-v1`，Debug 完整 service 为 `com.typewhisper.mac.dev.apikey.local.tencentcloud.asr.account-v1`，Release 为 `com.typewhisper.mac.apikey.local.tencentcloud.asr.account-v1`；保存后自动启用插件并切换 `tencent-cloud-asr` / `Hy-ASR` / `auto`。
- Qwen3 路径：`qwen3-asr-1.7b-8bit` 对应 `mlx-community/Qwen3-ASR-1.7B-8bit`，约 2.5 GB，适用于 Apple Silicon/macOS 14+，插件建议 32 GB+ 统一内存；只在插件 `isConfigured` 后切换默认引擎。
- `Speechless.app/Contents/PlugIns/` 已含 `TencentASRPlugin.bundle`（1.1.0）、`ClipboardOnlyPlugin.bundle`、`LocalVectorMemoryPlugin.bundle`、`Qwen3Plugin.bundle`、`OpenAICompatiblePlugin.bundle`。
- `Speechless.app/Contents/Resources/ForkAssets/` 已含 `router/`、`karabiner/`、`meeting/` 和脱敏 `settings-backup/typewhisper-demo-backup.json`。
- `README.md` 与 `NOTICE` 明确 Speechless 是非官方 GPLv3 fork，已因上游商标要求改名。
- `APIKeySyncService`、云同步、Premium/商业入口与 Sparkle 自动更新在当前 Speechless 运行时已移除或禁用；本机密钥只存在本机 Keychain。
- 社区插件目录、本地 `.bundle`/ZIP 安装仍保留。

## 已有证据

- 当前 `ForkAssets` 资源与旧 Skill `assets/` 对应内容逐文件核对一致；本轮未将旧 `outputs/typewhisper-setup` 修改，只作为只读来源参考。
- Qwen3 曾对公开合成 WAV 完成文件推理，但同日早先多次 30/45/75 秒超时，恢复后未定位根因；文件推理不替代真实麦克风、热词或录音器验收。
- 腾讯云文件级 Hy-ASR 演示曾成功，但仍需目标账号确认热词、额度、方言与真实麦克风。
- Local Vector Memory 的源码/Ollama 通路已做隔离验证，含向量迁移前 `vectors-legacy.json` 备份；未宣称主界面实际注入已通过。检索规则为相似度阈值 `>= 0.45` 后再乘可信度。
- 路由回答 15 秒修复仅在隔离副本 11437 验证；主服务仍保留 6.5 秒逻辑。端口以实际启动为准，部署前必须核对进程。

## 仍需现场验证

- Speechless 首次引导在本机全流程、实际麦克风权限、真实听写、剪贴板粘贴、媒体暂停与长录音。
- 混元真实账号、个人热词、粤语/潮汕话等多方言自动检测与 300 秒边界。
- Qwen3 麦克风/热词/长会议，以及同日超时是否再次出现。
- Local Vector Memory 主界面实际记忆注入；旧机 1.0.0 与新包 1.0.0 表单/数据兼容。
- Karabiner 实体鼠标/耳机事件、会议脚本真实双人长会议；以及目标机上的 LaunchAgent 权限与回退。
