import argparse
import plistlib
from pathlib import Path
import os
import shutil


LABEL = 'local.typewhisper.router'


def main():
    parser = argparse.ArgumentParser(description='生成本机路由 LaunchAgent，不安装启动项。')
    parser.add_argument('router_directory', type=Path)
    parser.add_argument('output', type=Path)
    parser.add_argument('--port', type=int, default=11436)
    parser.add_argument('--ollama-url', default='http://127.0.0.1:11434',
                        help='Plain http(s) origin of the local Ollama service')
    args = parser.parse_args()
    if not 1024 <= args.port <= 65535:
        parser.error('port must be between 1024 and 65535')
    from urllib.parse import urlsplit
    upstream = urlsplit(args.ollama_url)
    if upstream.scheme not in ('http', 'https') or upstream.hostname not in ('127.0.0.1', 'localhost') or upstream.username or upstream.password or upstream.query or upstream.fragment or upstream.path not in ('', '/'):
        parser.error('--ollama-url must be a plain local http(s) origin')
    node = shutil.which('node')
    router = args.router_directory.resolve(strict=True)
    if not node or not (router / 'tw-router.mjs').is_file():
        parser.error('node and tw-router.mjs must exist')
    config = {
        'Label': LABEL,
        'ProgramArguments': [str(Path(node).resolve()), str(router / 'tw-router.mjs')],
        'WorkingDirectory': str(router),
        'EnvironmentVariables': {
            'TYPEWHISPER_ROUTER_PORT': str(args.port),
            'TYPEWHISPER_OLLAMA_URL': args.ollama_url.rstrip('/'),
            'TYPEWHISPER_ROUTER_EVENT_LOG': str(router / 'events.jsonl'),
        },
        'RunAtLoad': True,
        'KeepAlive': True,
        'ThrottleInterval': 10,
        'Umask': 0o077,
        'StandardOutPath': str(router / 'stdout.log'),
        'StandardErrorPath': str(router / 'stderr.log'),
    }
    descriptor = os.open(args.output, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600)
    with os.fdopen(descriptor, 'wb') as handle:
        plistlib.dump(config, handle, sort_keys=True)


if __name__ == '__main__':
    main()
