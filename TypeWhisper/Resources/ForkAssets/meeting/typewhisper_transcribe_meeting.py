import argparse
from collections import defaultdict
import json
import math
from pathlib import Path
import subprocess
import tempfile
from urllib.error import HTTPError, URLError
from urllib.request import Request, build_opener, ProxyHandler, HTTPRedirectHandler


ROOT = Path(__file__).resolve().parent
DISCOVERY = Path.home() / "Library/Application Support/TypeWhisper/api-discovery.json"
HY_LIMIT = 300
MAX_CLIP = 290
JOIN_GAP = 0.45
LEAD_IN = 0.35
TAIL_OUT = 0.65
ENGINES = {"local": ("qwen3", "qwen3-asr-1.7b-8bit"), "cloud": ("tencent-cloud-asr", "Hy-ASR")}


class NoRedirect(HTTPRedirectHandler):
    def redirect_request(self, req, fp, code, msg, headers, newurl):
        raise ValueError("TypeWhisper 本机接口意外返回了重定向")


def resolve_engine(mode, duration):
    if mode == "cloud" and duration > HY_LIMIT:
        print("录音超过五分钟，将使用本机 Qwen3，音频不会发到腾讯云。", flush=True)
        return ENGINES["local"]
    return ENGINES[mode]


def open_local_api(discovery_path):
    discovery = json.loads(discovery_path.read_text(encoding="utf-8"))
    port = discovery.get("port")
    token = discovery.get("token")
    if type(port) is not int or not 1 <= port <= 65535:
        raise ValueError("TypeWhisper 本机 API 发现文件缺少有效端口")
    if discovery.get("token_required") and not token:
        raise ValueError("TypeWhisper 本机 API 要求令牌，请在应用里检查设置")
    headers = {"Content-Type": "application/json"}
    if token:
        headers["Authorization"] = f"Bearer {token}"
    opener = build_opener(ProxyHandler({}), NoRedirect())

    def transcribe(payload, timeout):
        url = f"http://127.0.0.1:{port}/v1/transcribe/local-file?await_download=1"
        request = Request(url, data=json.dumps(payload).encode(), headers=headers)
        with opener.open(request, timeout=timeout) as response:
            return json.load(response)

    return transcribe


def speaker_intervals(turns, duration):
    events = defaultdict(list)
    names = {}
    for turn in sorted(turns, key=lambda item: item["start"]):
        start, end = turn["start"], turn["end"]
        if not (math.isfinite(start) and math.isfinite(end) and 0 <= start < end <= duration + 0.1):
            raise ValueError("说话人分离返回了超出录音范围的时间")
        if start >= duration:
            continue
        name = names.setdefault(turn["speaker"], f"说话人 {len(names) + 1}")
        events[start].append((name, 1))
        events[min(end, duration)].append((name, -1))
    active = defaultdict(int)
    intervals = []
    previous = 0
    for moment in sorted(events):
        labels = [label for label, count in active.items() if count > 0]
        if labels and moment > previous:
            label = labels[0] if len(labels) == 1 else "多人同时说话"
            if intervals and intervals[-1][2] == label and previous - intervals[-1][1] <= JOIN_GAP:
                intervals[-1] = (intervals[-1][0], moment, label)
            else:
                intervals.append((previous, moment, label))
        for label, change in events[moment]:
            active[label] += change
        previous = moment
    return intervals


def limited_intervals(intervals):
    for start, end, label in intervals:
        while end - start > MAX_CLIP:
            yield start, start + MAX_CLIP, label
            start += MAX_CLIP
        yield start, end, label


def clip_ranges(intervals, duration):
    for index, (start, end, label) in enumerate(intervals):
        previous_end = intervals[index - 1][1] if index else 0
        next_start = intervals[index + 1][0] if index + 1 < len(intervals) else duration
        yield start, end, label, max(previous_end, start - LEAD_IN), min(next_start, end + TAIL_OUT)


def audio_duration(audio):
    probe = ["ffprobe", "-v", "error", "-show_entries", "format=duration",
             "-of", "csv=p=0", str(audio)]
    duration = float(subprocess.check_output(probe, text=True).strip())
    if not math.isfinite(duration) or duration <= 0:
        raise ValueError("无法确定录音时长")
    return duration


def transcribe_intervals(audio, intervals, duration, work, engine, model, api):
    lines = [f"# 说话人转录\n\n识别引擎：{engine}\n\n识别模型：{model}\n"]
    with tempfile.TemporaryDirectory(prefix="speaker-audio-", dir=work) as directory:
        clip = Path(directory) / "turn.wav"
        for start, end, label, clip_start, clip_end in clip_ranges(list(limited_intervals(intervals)), duration):
            subprocess.run([
                "ffmpeg", "-v", "error", "-nostdin", "-y", "-ss", str(clip_start), "-i", str(audio),
                "-t", str(clip_end - clip_start), "-ac", "1", "-ar", "16000", "-c:a", "pcm_s16le",
                str(clip),
            ], check=True)
            reply = api({
                "path": str(clip), "engine": engine, "model": model,
                "apply_corrections": True, "response_format": "verbose_json",
            }, timeout=max(90, end - start + 60))
            if reply.get("engine") != engine or reply.get("model") != model:
                raise ValueError("TypeWhisper 返回的识别模型与指定值不符")
            text = reply.get("text", "").strip() or "（该段未返回文字）"
            lines.append(f"[{start:.2f}–{end:.2f} 秒] **{label}** {text}")
    return lines


def run(args):
    if args.output.exists():
        raise FileExistsError("输出文件已存在，请选择新名称")
    audio = args.audio.resolve(strict=True)
    duration = audio_duration(audio)
    engine, model = resolve_engine(args.engine, duration)
    api = open_local_api(args.discovery)
    command = [str(args.diarizer.resolve(strict=True)), str(audio), str(args.models.resolve(strict=True))]
    if args.speakers is not None:
        command.append(str(args.speakers))
    turns = json.loads(subprocess.check_output(command, text=True))
    intervals = speaker_intervals(turns, duration)
    if not intervals:
        raise ValueError("未找到可用的说话人片段")
    lines = transcribe_intervals(audio, intervals, duration, args.work, engine, model, api)
    with args.output.open("x", encoding="utf-8") as output:
        output.write("\n\n".join(lines) + "\n")
    print(args.output)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("audio", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("--engine", required=True, choices=ENGINES,
                        help="cloud 会上传不超过五分钟的录音片段")
    parser.add_argument("--speakers", type=int, choices=range(2, 9))
    parser.add_argument("--diarizer", type=Path, default=ROOT / "TWLocalSpeakers")
    parser.add_argument("--models", type=Path, default=ROOT / "speaker-models")
    parser.add_argument("--work", type=Path, required=True)
    parser.add_argument("--discovery", type=Path, default=DISCOVERY)
    args = parser.parse_args()
    try:
        run(args)
    except HTTPError as error:
        parser.exit(1, f"TypeWhisper 本机接口返回 HTTP {error.code}，请检查服务与指定模型。\n")
    except URLError:
        parser.exit(1, "无法连接 TypeWhisper 本机接口。\n")
    except subprocess.CalledProcessError as error:
        parser.exit(1, f"本机工具运行失败，退出码 {error.returncode}。\n")
    except (OSError, ValueError) as error:
        parser.exit(1, f"{error}\n")


if __name__ == "__main__":
    main()
