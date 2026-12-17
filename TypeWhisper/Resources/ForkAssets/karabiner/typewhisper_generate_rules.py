import argparse
import json
from pathlib import Path
import re


RUNNING = "typewhisper_skill_active_until > system.now.milliseconds"
CLICK_WINDOW_MS = 200
HOTKEY = {"key_code": "fn", "modifiers": ["left_control", "left_option"],
          "hold_down_milliseconds": 120, "repeat": False}
OPTION_COMMAND_V = {"key_code": "v", "modifiers": ["left_option", "left_command"]}


def manipulator(source_type, source_code, actions, condition=None):
    tests = [{"type": "expression_if", "expression": RUNNING}]
    if condition:
        tests.append(condition)
    return {
        "type": "basic",
        "from": {source_type: source_code, "modifiers": {"optional": ["any"]}},
        "to": actions,
        "conditions": tests,
    }


def click_pair(source_type, source_code, device, double_actions):
    expires = f"typewhisper_skill_{device}_click_until"
    window = f"{expires} > system.now.milliseconds"
    clear = {"set_variable": {"name": expires, "value": 0}}
    arm = {"set_variable": {"name": expires, "expression": f"system.now.milliseconds + {CLICK_WINDOW_MS}"}}
    return [
        manipulator(source_type, source_code, [*double_actions, clear],
                    {"type": "expression_if", "expression": window}),
        manipulator(source_type, source_code, [HOTKEY, arm],
                    {"type": "expression_unless", "expression": window}),
    ]


def generate(mouse, headset, volume_buttons):
    rules = [
        {"description": "TypeWhisper portable: mouse",
         "manipulators": click_pair("pointing_button", mouse, "mouse", [OPTION_COMMAND_V])},
        {"description": "TypeWhisper portable: headset",
         "manipulators": click_pair("consumer_key_code", headset, "headset",
                                    [{"key_code": "escape"}, {"key_code": "escape"}])},
    ]
    if volume_buttons:
        rules.append({
            "description": "TypeWhisper portable: headset volume buttons",
            "manipulators": [
                manipulator("consumer_key_code", "volume_increment", [{"key_code": "return_or_enter"}]),
                manipulator("consumer_key_code", "volume_decrement", [OPTION_COMMAND_V]),
            ],
        })
    return {"title": "TypeWhisper portable controls", "rules": rules}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("output", type=Path)
    parser.add_argument("--mouse", default="button6")
    parser.add_argument("--headset", default="play_or_pause")
    parser.add_argument("--include-volume-buttons", action="store_true")
    args = parser.parse_args()
    if not re.fullmatch(r"button(?:[1-9]|[12][0-9]|3[0-2])", args.mouse):
        parser.error("鼠标事件应为 button1 到 button32，请核对 EventViewer")
    if not re.fullmatch(r"[a-z0-9_]+", args.headset):
        parser.error("耳机事件应为 EventViewer 的 consumer_key_code")
    with args.output.open("x", encoding="utf-8") as output:
        json.dump(generate(args.mouse, args.headset, args.include_volume_buttons), output, indent=2)
        output.write("\n")


if __name__ == "__main__":
    main()
