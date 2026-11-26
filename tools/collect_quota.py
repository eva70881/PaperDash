"""Read Codex quota via stdio and deliver a minimal snapshot over existing SSH."""
import argparse
import hashlib
import json
from pathlib import PurePosixPath
import shlex
import subprocess
import time


def request(server, ident, method, params):
    send(server, {"id": ident, "method": method, "params": params})
    for line in server.stdout:
        reply = json.loads(line)
        if reply.get("id") == ident:
            if "error" in reply:
                raise RuntimeError(f"{method} failed")
            return reply["result"]
    raise RuntimeError("Codex closed its response stream")


def send(server, message):
    server.stdin.write(json.dumps(message) + "\n")
    server.stdin.flush()


def workspace(server, ident, expected):
    account = request(server, ident, "account/read", {"refreshToken": False})["account"]
    if account.get("type") != "chatgpt" or account.get("workspaceName") != expected:
        raise ValueError("Unexpected Codex workspace")
    return account


def snapshot(executable, expected):
    server = subprocess.Popen([executable, "app-server", "--stdio"], text=True,
                              encoding="utf-8", stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                              stderr=subprocess.DEVNULL)
    try:
        request(server, 1, "initialize", {"clientInfo": {"name": "paperdash", "version": "1"}})
        send(server, {"method": "initialized"})
        first = workspace(server, 2, expected)
        result = request(server, 3, "account/rateLimits/read", {})
        limits = result["rateLimitsByLimitId"]["codex"]
        if first != workspace(server, 4, expected):
            raise ValueError("Workspace changed during quota read")
        now = int(time.time())
        windows = []
        for key, minutes in (("primary", 300), ("secondary", 10080)):
            row = limits[key]
            used, reset = row["usedPercent"], row["resetsAt"]
            if (type(used) not in (float, int) or not 0 <= used <= 100
                    or type(reset) != int or reset <= now or row["windowDurationMins"] != minutes):
                raise ValueError("Incomplete quota window")
            windows.append(dict(minutes=minutes, remaining=100-used, reset=reset))
        return json.dumps(dict(updated=now, windows=windows)).encode()
    finally:
        server.kill()
        server.wait()


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--workspace", required=True)
    parser.add_argument("--host", required=True, help="Configured SSH host alias")
    parser.add_argument("--directory", required=True, help="Absolute PaperDash directory on target")
    parser.add_argument("--codex", default="codex")
    parser.add_argument("--wsl", help="Optional WSL distribution for SSH")
    args = parser.parse_args()
    if not PurePosixPath(args.directory).is_absolute() or args.host.startswith("-"):
        parser.error("Supply an absolute target directory and an SSH host")
    data = snapshot(args.codex, args.workspace)
    digest = hashlib.sha256(data).hexdigest()
    remote = (
        "set -eu; cd " + shlex.quote(args.directory) + "; test -f paperdash.py; umask 077; "
        "t=$(mktemp .codex-quota.XXXXXX); trap 'rm -f \"$t\"' EXIT; cat > \"$t\"; "
        f"echo '{digest}  '\"$t\" | sha256sum -c --status; mv \"$t\" codex-quota.json"
    )
    prefix = ["wsl.exe", "-d", args.wsl, "--exec"] if args.wsl else []
    subprocess.run(prefix + ["ssh", "-o", "BatchMode=yes", "-o", "StrictHostKeyChecking=yes",
                   "-o", "UpdateHostKeys=no", "-o", "ConnectTimeout=10", args.host, remote],
                   input=data, check=True, timeout=30)


if __name__ == "__main__":
    main()
