# 外设与会议转录（可选）

## Karabiner 外设

资源在 `Speechless.app/Contents/Resources/ForkAssets/karabiner/`。前提：已安装 [Karabiner-Elements](https://karabiner-elements.pqrs.org/docs/getting-started/installation/) 15.5.19+ 并完成系统权限。

1. 先在 Speechless 验证切换听写快捷键（作者使用 Fn + 左 Control + 左 Option）、提示音、媒体暂停、降低音量和两次 Esc 取消设置。
2. 在 Karabiner-EventViewer 识别目标设备事件。作者设备为 MX Master 3S `button6` 和耳机 `play_or_pause`；其他设备按实际事件调整。
3. 在独立暂存目录生成规则并校验：

   ```sh
   ASSETS="$APP/Contents/Resources/ForkAssets/karabiner"
   python3 "$ASSETS/typewhisper_generate_rules.py" "$STAGE/typewhisper-portable.json"
   xcrun swiftc -o "$STAGE/TypeWhisperStateSync" "$ASSETS/TypeWhisperStateSync.swift"
   KARABINER_CLI='/Library/Application Support/org.pqrs/Karabiner-Elements/bin/karabiner_cli'
   "$KARABINER_CLI" --lint-complex-modifications "$STAGE/typewhisper-portable.json"
   ```

   需要音量键时加 `--include-volume-buttons`；不同事件可传 `--mouse` / `--headset`。规则使用表达式和系统毫秒时钟。
4. 将校验通过 JSON 放到 `~/.config/karabiner/assets/complex_modifications/`，在 Complex Modifications → Add predefined rule 启用。将状态同步程序放入稳定目录，用 `typewhisper_render_state_agent.py` 生成 LaunchAgent，`plutil -lint` 检查后再安装并 `launchctl bootstrap`。
5. 在实体设备验收单击、双击、音量键和退出 Speechless 后原键恢复；若同步进程异常退出，12 秒内状态失效。EventViewer Variables 页用于看状态。
6. 回退：停用新增规则，移除本次 JSON，并 `launchctl bootout "gui/$(id -u)/$LABEL"` 后移除启动项和程序。保留用户旧规则。

作者映射：鼠标双击/耳机音量减为 `Option + Command + V`，耳机双击发两次 Esc，音量加输出回车；均需在目标应用复验，不替代用户自己的快捷键配置。

## 录音器与文件转录

在 Speechless「录音」页选择麦克风和 Qwen3 ASR 1.7B 8-bit，开启实时预览；在「文件转录」导入允许使用的音频，选择模型、语言和 Markdown 输出。云端混元单次实时上限 300 秒；长会议和超长录音用 Qwen3。

## 会议转录与说话人标签

内置脚本位于 `Speechless.app/Contents/Resources/ForkAssets/meeting/`。先用 FluidAudio 做本机说话人分离，再由 Speechless 本机 API 分段做 ASR；输出是本次录音中的声音分组，不认定真实身份，须由使用者回听。

1. 需要 Apple Silicon、macOS 14+、Swift 6 工具链、Python 3、FFmpeg，且 Speechless 设置 → 高级 → API Server 已开启并保留令牌认证。脚本只向 `127.0.0.1` 请求并禁用代理/重定向，从本机发现文件读令牌，不把密钥输出到终端。
2. 将 `meeting/` 复制到用户可写独立目录（`$MEETING`），先准备本机 Qwen3 模型。在首次有网络时准备 FluidAudio 模型，构建 `TWLocalSpeakers`：

   ```sh
   swift build --package-path "$MEETING" -c release --product TWLocalSpeakers
   BIN_DIR=$(swift build --package-path "$MEETING" -c release --show-bin-path)
   install -m 755 "$BIN_DIR/TWLocalSpeakers" "$MEETING/TWLocalSpeakers"
   if test -d "$BIN_DIR/FluidAudio_FluidAudio.bundle"; then
     ditto "$BIN_DIR/FluidAudio_FluidAudio.bundle" "$MEETING/FluidAudio_FluidAudio.bundle"
   fi
   mkdir -p "$MEETING/speaker-models" "$MEETING/work"
   "$MEETING/TWLocalSpeakers" --prepare-models "$MEETING/speaker-models"
   chmod u+x "$MEETING/会议说话人转录.command"
   ```

3. 用得到参与者允许的录音，明确选择本次模型：`--engine local` 每段只走本机 Qwen3；只有明确选择 `--engine cloud` 且不超过 300 秒时，才把分段音频发往腾讯云混元。说话人已知可传 `--speakers 2` 到 `--speakers 8`，省略则自动判断。

   ```sh
   python3 "$MEETING/typewhisper_transcribe_meeting.py" "$AUDIO" "$TRANSCRIPT" \
     --engine local --work "$MEETING/work"
   ```

4. 核对 Markdown 中的模型名、时间戳、说话人标签和超过 5 分钟样本的 05:00 后文本。脚本要求返回模型与请求一致；固定本机模型不可用时不会偷偷改送云端。
5. 目标机验收边界：真实双人会议、重叠说话、说话人身份回听、超过 300 秒的长会议仍需现场验收；公开双人 WAV 的脚本演示不等于会议产品流程全部通过。

回退时仅移除本次复制的会议工具和生成的模型/工作目录；不要删除用户原始录音。
