"""Upload edge functions (and _shared) to the VDS and restart the runtime.

Usage (PowerShell):
    $env:SSH_PASS = '...'
    python tools/deploy_functions.py notify-new-listing admin-content
"""
import os
import sys
from pathlib import Path

import paramiko

HOST = "139.100.232.15"
REMOTE_ROOT = "/root/supabase/docker/volumes/functions"
LOCAL_ROOT = Path(__file__).resolve().parents[1] / "supabase" / "functions"


def main(names: list[str]) -> int:
    password = os.environ.get("SSH_PASS")
    if not password:
        print("SSH_PASS is not set", file=sys.stderr)
        return 1
    if not names:
        print(__doc__, file=sys.stderr)
        return 1
    for name in names:
        if not (LOCAL_ROOT / name / "index.ts").is_file():
            print(f"missing {LOCAL_ROOT / name / 'index.ts'}", file=sys.stderr)
            return 1

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(HOST, username="root", password=password, timeout=20)

    def run(cmd: str) -> str:
        _stdin, stdout, stderr = client.exec_command(cmd, timeout=120)
        out = stdout.read().decode("utf-8", "replace")
        err = stderr.read().decode("utf-8", "replace")
        if stdout.channel.recv_exit_status() != 0:
            raise RuntimeError(f"cmd failed: {cmd}\n{out}\n{err}")
        return out

    sftp = client.open_sftp()
    for name in [*names, "_shared"]:
        local_dir = LOCAL_ROOT / name
        remote_dir = f"{REMOTE_ROOT}/{name}"
        run(f"mkdir -p {remote_dir}")
        for local in local_dir.glob("*.ts"):
            sftp.put(str(local), f"{remote_dir}/{local.name}")
            print(f"uploaded {name}/{local.name}")
    sftp.close()

    containers = run("docker ps --format '{{.Names}}'").split()
    runtime = next(
        (c for c in containers if "function" in c.lower() or "edge" in c.lower()),
        None,
    )
    if runtime is None:
        print("edge runtime container not found:", containers, file=sys.stderr)
        return 1
    print("restarted:", run(f"docker restart {runtime}").strip())
    client.close()
    print("deploy ok")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
