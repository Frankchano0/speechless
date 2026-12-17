# 内置插件、资源与本地文件安装

## Speechless App 已内置的资源

`Speechless.app/Contents/PlugIns/` 已随包嵌入：

| Bundle | 标识 | 说明 |
| --- | --- | --- |
| `TencentASRPlugin.bundle` | `local.tencentcloud.asr` | 腾讯云混元实时识别，1.1.0 |
| `ClipboardOnlyPlugin.bundle` | `com.frank.typewhisper.clipboard-only` | 输出仅复制到剪贴板 |
| `LocalVectorMemoryPlugin.bundle` | `com.frank.typewhisper.memory.local-vector` | 本机 Ollama 向量记忆，1.0.0 |
| `Qwen3Plugin.bundle` | `com.typewhisper.qwen3` | 本机 Qwen3 ASR |
| `OpenAICompatiblePlugin.bundle` | `com.typewhisper.openai-compatible` | 连接本机 Ollama/路由 |

`Contents/Resources/ForkAssets/` 内置 `router/`、`karabiner/`、`meeting/`、`settings-backup/`（脱敏模板 `typewhisper-demo-backup.json`）。可在 Finder 中“显示包内容”查看或复制到用户可写目录；不要修改应用签名的内容后宣称原包仍有效。

## 社区插件与本地安装

Speechless 保留在线社区插件目录、本地 `.bundle`/ZIP 安装、详情、安装、更新和卸载。除了上面五个内置插件，其他功能由使用者在设置或插件页自行查找、下载并确认授权；不得在首次引导外默认安装第三方插件。

## 官方 1.9.0 直装版手工复刻

如果用户没有 Speechless App，需要在官方 TypeWhisper 1.9.0 手动复刻时，才从源码构建并安装三个自建插件；源码位于 `TypeWhisperPluginSDK/Plugins/`。Qwen3 ASR 与 OpenAI Compatible 是官方 1.9.0 已自带的插件，无须重复安装；Speechless 为方便首次引导和本地路由，把它们与三个自建插件一并嵌入。

### 构建前提

- Apple Silicon Mac；Xcode 命令行工具 `xcrun swiftc --version` 可用。
- 官方直装版已安装，构建脚本从应用包读取 `Contents/Frameworks/TypeWhisperPluginSDK.framework`。
- 提供匹配版本的 SDK 源码或 module 目录；SDK 源码位于 `TypeWhisperPluginSDK/Sources/TypeWhisperPluginSDK`。

### 构建与安装

在独立暂存目录编译，先核对 `manifest.json` 与 `Info.plist` 的标识一致：

```sh
APP="${APP:-/Applications/TypeWhisper.app}"
SKILL="$PWD/skill/typewhisper-setup"
zsh "$SKILL/assets/tencent/build-bundle.zsh" \
  "$APP" "TypeWhisperPluginSDK/Sources/TypeWhisperPluginSDK" \
  "TypeWhisperPluginSDK/Plugins/TencentASRPlugin" "$STAGE"
```

参数顺序为应用路径、SDK 源码/模块目录、插件源码目录、输出目录。对 Clipboard Only、Local Vector Memory 按同样方式替换源码目录。`build-bundle.zsh` 随本 Skill 的 `assets/tencent/` 发布；它只读取应用包内框架并在暂存目录编译，不修改已安装应用的 SDK。

构建成功后，在官方 TypeWhisper 菜单栏 → 设置 → 插件/发现插件 → **Install Plugin**，选择 `.bundle` 或压缩后的 ZIP。已有同标识插件时先备份并核对版本、签名和兼容性；只保留一个生效包。

## Local Vector Memory 说明

- 插件调用本机 Ollama `qwen3-embedding:0.6b`，默认 `http://127.0.0.1:11434/api/embed`。
- 检索先要求相似度 `>= 0.45`，再以 `score * confidence` 排序；主界面记忆注入与真实 Ollama 通路仍需目标机验收。
- 旧机 1.0.0 只有存储逻辑、无设置表单；源码/新包 1.0.0 带管理表单。升级前备份 `PluginData/com.frank.typewhisper.memory.local-vector/`，不要用新版覆盖旧数据后直接宣称通过。
- 如需排查，可只读检查版本、manifest、插件目录和错误日志；不要读取个人记忆正文或密钥。
- 插件包只从本仓库当前源码或应用内置资源取得；不要把作者机器上的旧 1.0.0 二进制复制到新环境后假定与当前源码行为相同。

## 回退

在插件管理停用并卸载本次新增的外部 `.bundle`；Speechless 内置插件保留原位。卸载 `ClipboardOnlyPlugin` 前先把依赖它的工作流输出改回插入模式。
