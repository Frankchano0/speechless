import argparse
from pathlib import Path
import plistlib


LABEL = "local.typewhisper-setup.karabiner-state"


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("executable", type=Path)
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    executable = args.executable.resolve(strict=True)
    if not executable.is_file() or not executable.stat().st_mode & 0o111:
        parser.error("需要已编译且可执行的状态同步程序")
    with args.output.open("xb") as output:
        plistlib.dump({
            "Label": LABEL,
            "ProgramArguments": [str(executable)],
            "RunAtLoad": True,
            "KeepAlive": True,
            "ThrottleInterval": 10,
        }, output)


if __name__ == "__main__":
    main()
