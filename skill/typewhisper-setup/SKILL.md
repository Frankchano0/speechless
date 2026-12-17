---
name: typewhisper-setup
description: 协助配置、迁移或排查 macOS 上的 Speechless（基于 TypeWhisper GPLv3 的开源定制 fork）听写与可选扩展。覆盖首次引导的内置腾讯云混元 ASR 3.0 / 本机 Qwen3 ASR、社区插件、Ollama 文字整理与路由、仅复制工作流、Karabiner 外设和带说话人标签的会议转录。
---

# 配置 Speechless

Speechless 是基于 TypeWhisper GPLv3 修改的开源定制 fork，不是腾讯或 TypeWhisper 官方产品；因上游 `TRADEMARK.md` 要求，fork 已改名并使用独立品牌。本仓保留 GPLv3 原 `LICENSE` 与 `NOTICE`。

## 先确认使用者的识别方式

首次配置或切换识别方案时，先问「语音识别用腾讯云混元还是本机 Qwen3？」。使用者已经明确选择时复述选择并继续；尚未选择时只做只读盘点，暂停下载、启用引擎、发送音频、导入设置和安装组件。

- **腾讯云混元 ASR 3.0（云端）**：音频会发送到腾讯云。使用者本人在 Speechless 首次引导或插件设置中填写 AppID（纯数字）、SecretID（字母数字）、SecretKey（ASCII），可选填写热词表 ID。密钥只写入本机 Keychain，不经手、不写入文件、命令行或聊天。
- **本机 Qwen3 ASR**：Apple Silicon、macOS 14+，使用 `qwen3-asr-1.7b-8bit`（Hugging Face `mlx-community/Qwen3-ASR-1.7B-8bit`，约 2.5 GB，插件建议 32 GB+ 统一内存）。音频不离开本机，无需 API 密钥。

两条首次引导入口是内置的。若使用者安装的是 **Speechless App**，无需从零安装腾讯云、Qwen3、Clipboard Only、Local Vector Memory、OpenAI Compatible 插件，也不要再拷贝 `.bundle`。其他模型或社区插件在引导结束后由使用者在设置或社区插件市场中自行选择。

## Speechless App 操作顺序

1. **首次启动**：打开 Speechless，引导只提供两条路径。
   - 选混元：使用者本人在安全字段填入 AppID / SecretID / SecretKey，可选热词表 ID。保存后引导自动启用 `TencentASRPlugin`，切换 `tencent-cloud-asr` / `Hy-ASR` / 语言 `auto`。Debug 的 Keychain service 为 `com.typewhisper.mac.dev.apikey.local.tencentcloud.asr.account-v1`；Release 为 `com.typewhisper.mac.apikey.local.tencentcloud.asr.account-v1`。
   - 选 Qwen3：先检查可用磁盘空间，再下载 `qwen3-asr-1.7b-8bit`。下载/加载进度来自插件状态，不伪造百分比；插件报告就绪后切换 `qwen3` / `qwen3-asr-1.7b-8bit` / 语言 `auto`。
   - 引导中不提供其他模型或外部能力开关。完成后进入设置，可按需调整引擎、麦克风、快捷键和工作流。
2. **基础听写验收**：确认麦克风权限与输入源，以「把 JSON 转成 CSV，字段名保留英文，空值留空」演示。历史中的引擎/模型标识和原始转写是识别证据；云端还须用使用者自己的腾讯云账号确认真实出字。混元单次实时上限 300 秒，超长听写和长会议改用本机 Qwen3。
3. **可选文字整理与路由**：需要本地语义校对、语音指令或记忆提取时，安装并启动本机 Ollama，再按[本地模型与路由](references/local-router.md)部署 `router`。路由绑定 `127.0.0.1:11436`，端口以实际启动为准；回答模式 15 秒修复只在隔离副本（11437）验证过，路由主服务仍保留 6.5 秒逻辑。启用 OpenAI Compatible 指向本机路由，核对「转写校对（仅复制）」工作流。
4. **可选记忆、外设与会议**：按[插件与资源](references/plugins.md)核对内置插件和 `ForkAssets`；按[外设与会议](references/hardware-meeting.md)配置 Karabiner 与会议脚本；按[设置备份](references/settings-backup.md)选择性导入脱敏模板。
5. **复核与交接**：用[验收表](references/acceptance.md)逐项写明已实测、仅配置、默认关闭、缺设备或凭据受阻。

## 已有官方 TypeWhisper 1.9.0 直装版的迁移与复刻

已有官方版用户若继续使用官方 App，或目标机没有 Speechless 内置引导，可按原手工路径复刻六个定制扩展：由本机或匹配 SDK 构建三个自建插件并安装 `.bundle`/ZIP，再部署路由、配置 Karabiner 和运行会议脚本。材料和边界见[插件与资源](references/plugins.md)及[官方版迁移](references/official-migration.md)。

官方版有商业许可证/Premium、iCloud Keychain 与云同步、Sparkle 自动更新等上游功能。Speechless fork 已移除这些商业和云同步入口，不是非商业版破解，也不提供 Premium 功能；只保留本机听写、工作流、词典、历史、本地数据管理、社区插件目录及本地文件安装 `.bundle`/ZIP。本机密钥只存在本机 Keychain，不调用 `APIKeySyncService` 或 iCloud。

## 配置边界

- 回答问答的 15 秒修复只在隔离副本 11437 验证；路由主服务仍为 6.5 秒基线。部署前核对实际进程端口与版本，勿混同隔离验证和主服务。
- Local Vector Memory 是内置资源之一（旧机 1.0.0 无表单，源码/新包 1.0.0 有管理表单），检索先按相似度 `>= 0.45` 过滤，再乘以记忆可信度排序；主界面实际记忆注入仍需现场验收。
- 混元 `Hy-ASR` 用于普通话、英语和粤语/多方言（含潮汕话等）自动检测；真实方言识别、个人热词及额度以目标账号实测为准。
- 本地 Qwen3 已知能对文件音频推理，真实麦克风、热词、实体外设、Local Vector Memory 主界面注入与真实长会议仍需目标机现场验收。Qwen3 曾出现同日超时后自愈，根因未定；遇错保留日志与版本，不反复冷启动冒充已修。
- 中文内容需核对简体准确用词；涉及外部查询、系统提醒事项、云上传或写入启动项的，先向使用者说明并取得授权。
