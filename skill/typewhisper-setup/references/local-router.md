# 本地模型、Ollama 与文字路由

适用对象：已安装 Speechless App 并完成首次引擎引导，想额外启用本机语义校对、语音指令、词典处理和 Local Vector Memory 的用户。两项能力互相独立：识别引擎可以是云端混元或用本机 Qwen3，文字整理都可在本机 Ollama 完成。

## 1. 本机 Qwen3 ASR

1. 若首次引导已选择「本机 Qwen3 ASR」并显示就绪，直接验收；否则在设置 → 插件启用 Qwen3 ASR，确认模型 `qwen3-asr-1.7b-8bit`（约 2.5 GB，Apple Silicon、macOS 14+，插件建议 32 GB+ 统一内存）。磁盘不足时先由用户处理空间。
2. 设置听写引擎为 `qwen3`，模型 `qwen3-asr-1.7b-8bit`，语言 `auto`。验收离线时确认工作流/录音器/文件转录不再指向云；如要断网，先由用户同意并配置 Ollama `OLLAMA_NO_CLOUD=1` 或 `disable_ollama_cloud`。
3. 用公开演示句「把 JSON 转成 CSV，字段名保留英文，空值留空」测试真实麦克风，历史记录核对引擎、模型与文字。

已知 Qwen3 文件推理成功，但真实麦克风、热词、长会议等需目标机验收。曾出现同日超时后自愈，根因未定；不要重装或反复冷启动掩盖问题。

## 2. Ollama 准备（可选）

1. 安装并启动 Ollama（<https://ollama.com> 或 `brew install ollama`），确认 `curl http://127.0.0.1:11434/api/version` 响应。
2. 拉取路由所需模型：

   ```sh
   ollama pull mimo-v2.6:9b-mxfp8     # dictationModel
   ollama pull qwen3.5:9b-mlx         # 制作作者标签的基础模型
   ollama pull qwen3-embedding:0.6b   # Local Vector Memory
   ```

   `qwen3.5:9b-4k` 是作者本地标签；按需用 `ollama create qwen3.5:9b-4k -f "$ROUTER/Modelfile.qwen3.5-9b-4k"` 创建。模型以本机实际可用和内存容量为准。

## 3. 从内置资源部署路由（可选）

`Speechless.app/Contents/Resources/ForkAssets/router/` 提供了路由脚本与设置。复制到用户可写稳定目录（如 `~/Library/Application Support/typewhisper-router/`）后，`$ROUTER` 指向它。

1. 路由是 Node 脚本（`tw-router.mjs` + `tw-runtime.mjs`），默认监听 `127.0.0.1:11436`；`TYPEWHISPER_ROUTER_PORT` 可改端口，**端口以实际启动为准**。默认转发到本机 Ollama `127.0.0.1:11434`。
2. 使用 Node ≥ 22.13。默认关闭联网查询；如用户明确开启，才准备 `@modelcontextprotocol/sdk` 依赖并说明会联网。
3. 编辑 `router-settings.json`：`dictationModel`（默认 `mimo-v2.6:9b-mxfp8`）、`enableNetworkQueries: false`、`enableReminders: false`、`staticTriggers` 演示值。不要启用联网查询、系统提醒或自动上传历史语料。
4. 离线规则自测：`node "$ROUTER/tw-router.mjs" --self-test` 应输出 `self-test ok`；这不等于模型推理或真实听写通过。
5. 生成并加载 LaunchAgent（先检查 11436 端口归属与同名启动项）：

   ```sh
   LABEL=local.typewhisper.router
   python3 "$ROUTER/typewhisper_render_router_agent.py" "$ROUTER" "$STAGE/$LABEL.plist"
   plutil -lint "$STAGE/$LABEL.plist"
   mkdir -p "$HOME/Library/LaunchAgents"
   install -m 600 "$STAGE/$LABEL.plist" "$HOME/Library/LaunchAgents/$LABEL.plist"
   launchctl bootstrap "gui/$(id -u)" "$HOME/Library/LaunchAgents/$LABEL.plist"
   launchctl print "gui/$(id -u)/$LABEL"
   ```

6. 核对 `curl -fsS http://127.0.0.1:11436/api/version` 与 `.../v1/models`；再用空白文档做短句和明确改口验收。

## 4. 接上 Speechless 的 OpenAI Compatible 与仅复制工作流

`OpenAICompatiblePlugin` 和 `ClipboardOnlyPlugin` 已内置在 Speechless；不用重新拷贝 `.bundle`。

1. 设置 → OpenAI Compatible：添加或配置本地提供方，基础 URL 指向 `http://127.0.0.1:11436`（端口与第 3 节一致），LLM API 模式选择 Chat Completions，基础 URL 不带 `/v1`，API Key 留空。
2. 打开/导入「转写校对（仅复制）」工作流：全局触发、提供方为 OpenAI Compatible、输出为仅复制、关闭自动回车；界面可显示 `qwen3.5:9b-4k`，但普通听写语义校对实际走 `dictationModel`。
3. 短句验收：说一句通顺的话，结束后手动 Command+V 粘贴，文字应干净；明确改口验收：「文件名用 report-final，我说错了，应该是 report-preview，其他保持原样」，应保留 report-preview 且其余约束不变。

## 5. 语音指令与 15 秒修复边界

路由按句首/句尾触发短语分发；动作包含原样输入、润色、整理、总结、翻译、问答、查询（默认关闭）、待办清单和提醒事项（默认关闭，开启需授权）。

| 用途 | 说法示例 | 说明 |
| --- | --- | --- |
| 原样输入 | 「原样输入，npm run build」 | 保留传入路由的文字 |
| 润色 | 「帮我优化语言表达，……」 | 改写表达 |
| 整理 | 「帮我整理一下，先确认字段，再跑测试」 | 结构化整理 |
| 总结 | 「帮我总结一下，……」 | 摘要 |
| 翻译 | 「翻译一下，……用英文」 | 按指定语言翻译 |
| 问答 | 「语音指令，回答，CSV 怎么表示包含逗号的字段」 | 直接回答；可能含 Markdown 反引号或列表 |
| 查询 | 「帮我查一下……」 | 默认关闭，开启前说明联网 |
| 待办清单 | 「记一下待办，……」 | 输出 Markdown 勾选项 |
| 提醒事项 | 「添加待办，明天下午三点提醒我检查导出」 | 默认关闭，写入前需用户授权 |

**验证边界（必须保留）**：回答问答 15 秒修复只在隔离副本（端口 11437、指回实际 Ollama）验证过。源码对 `answer` 放行反引号/代码格式并给 answer 单独 15 秒预算；普通转写、翻译等仍保持原 6.5 秒逻辑。生产/主路由仍是 6.5 秒基线，尚未替换为修复版；部署前必须核对当前路由文件与端口，不要把隔离验证写成主服务已通过。看到 HTTP 200 仍要检查 `x-typewhisper-router-fallback` 或事件 `status`；`upstream_timeout` 的兜底可能只返回问题文本。

## 6. Local Vector Memory（可选）

1. `LocalVectorMemoryPlugin` 已内置；升级时保留旧版 1.0.0 记忆数据，先备份 `PluginData/com.frank.typewhisper.memory.local-vector/`。
2. 在插件设置选择本地向量存储，使用 Ollama `qwen3-embedding:0.6b`；提取提供方可选本地 OpenAI Compatible 档案，模型选路由 `memoryModel`（默认 `mimo-v2.6:9b-mxfp8`）。
3. 检索先过滤相似度 `>= 0.45`，再乘记忆可信度排序。旧机 1.0.0 无设置表单，源码/新包 1.0.0 有管理表单；不要把旧机状态当作新版 UI。
4. 隐私：只使用新建演示条目（如「样例项目的导出默认使用 UTF-8」），不浏览或导出已有记忆。修改正文会重新生成向量；向量库旧数组格式迁移前先另存 `vectors-legacy.json`。
5. 验收边界：目前仅验证源码和 Ollama embedding 通路，**Local Vector Memory 在主界面中的实际注入仍需目标机验收**。

## 7. 故障排查与回退

| 现象 | 排查顺序 |
| --- | --- |
| 工作流不触发 | 路由进程 → OpenAI Compatible 地址 → 工作流提供方/输出 → 日志 |
| 改口未保留 | 核对 `dictationModel`、提示词路径、事件中的 `warningReason`/`fallbackReason` |
| 指令不生效 | 触发短语与位置、`router-settings.json`、是否重载进程 |
| 记忆未带入 | 插件启用 → embedding 模型 → 路由/Ollama → 实际注入路径 |
| 端口冲突 | `lsof -nP -iTCP:11436 -sTCP:LISTEN`，改端口并同步插件 URL |

回退：`launchctl bootout "gui/$(id -u)/$LABEL"`，移除本次生成的 plist 与资源副本，恢复 OpenAI Compatible 原有配置。
