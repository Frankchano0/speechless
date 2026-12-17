#!/bin/zsh
set -euo pipefail
# LaunchServices uses a minimal PATH. Add Homebrew locations only when they exist.
[[ -d /opt/homebrew/bin ]] && export PATH="/opt/homebrew/bin:$PATH"
[[ -d /usr/local/bin ]] && export PATH="/usr/local/bin:$PATH"
export PATH="$PATH:/usr/bin:/bin:/usr/sbin:/sbin"

root=${0:A:h}
if (( $# > 0 )); then
    audio=$1
else
    audio=$(/usr/bin/osascript -e 'POSIX path of (choose file with prompt "选择会议录音或视频")')
fi
choice=$(/usr/bin/osascript -e 'button returned of (display dialog "请选择这次会议转录用的模型。云端模式会发送五分钟以内的录音片段。" buttons {"取消", "腾讯云混元", "本地 Qwen3"} default button "本地 Qwen3" cancel button "取消")')
engine=local
if [[ "$choice" == "腾讯云混元" ]]; then
    engine=cloud
fi
output="${audio:r}-说话人.md"
mkdir -p "$root/work"
python3 "$root/typewhisper_transcribe_meeting.py" "$audio" "$output" --engine "$engine" --work "$root/work"
open -R "$output"
