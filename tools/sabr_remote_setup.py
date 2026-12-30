"""Выкладка Sabr AI на VDS. Пароль и ключи только из окружения, в вывод не попадают.

    $env:SSH_PASS = '...'
    $env:CLOUDRU_API_KEY = '...'
    # опционально запасной:
    $env:GROK_API_KEY = '...'
    python tools/sabr_remote_setup.py
"""
import os
import sys
from pathlib import Path

import paramiko

HOST = "139.100.232.15"
REMOTE_DOCKER = "/root/supabase/docker"
REMOTE_FUNCS = "/root/supabase/docker/volumes/functions"
ROOT = Path(__file__).resolve().parents[1]
LOCAL_FUNCS = ROOT / "supabase" / "functions"
SQL_FILE = ROOT / "supabase" / "sabr_ai.sql"
SQL_PATCH = ROOT / "supabase" / "sabr_ai_gigachat.sql"

ENV_KEYS = (
    "CLOUDRU_API_KEY",
    "GIGACHAT_MODEL",
    "GROK_API_KEY",
    "SABR_LLM",
)

COMPOSE_PASSTHROUGH = (
    "CLOUDRU_API_KEY",
    "GIGACHAT_MODEL",
    "GROK_API_KEY",
    "SABR_LLM",
)


def main() -> int:
    password = os.environ.get("SSH_PASS")
    cloudru = os.environ.get("CLOUDRU_API_KEY")
    grok = os.environ.get("GROK_API_KEY")
    if not password:
        print("SSH_PASS is not set", file=sys.stderr)
        return 1
    if not cloudru and not grok:
        print("Set CLOUDRU_API_KEY and/or GROK_API_KEY", file=sys.stderr)
        return 1

    secrets = {k: os.environ.get(k) for k in ENV_KEYS if os.environ.get(k)}

    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect(HOST, username="root", password=password, timeout=25)

    def run(cmd: str, timeout: int = 180) -> str:
        _stdin, stdout, stderr = client.exec_command(cmd, timeout=timeout)
        out = stdout.read().decode("utf-8", "replace")
        err = stderr.read().decode("utf-8", "replace")
        code = stdout.channel.recv_exit_status()
        if code != 0:
            raise RuntimeError(f"failed ({code}): {cmd}\n{out}\n{err}")
        return out

    print("connected")
    return _finish(client, run, secrets)


def _insert_env_passthrough(compose: str, key: str) -> str:
    needle = f"{key}:"
    if needle in compose:
        return compose
    lines = compose.splitlines()
    start = next((i for i, ln in enumerate(lines) if ln.startswith("  functions:")), None)
    if start is None:
        raise RuntimeError("functions service not found")
    end = len(lines)
    env_i = None
    for i in range(start + 1, len(lines)):
        if lines[i].startswith("  ") and not lines[i].startswith("   "):
            end = i
            break
        if lines[i].strip() == "environment:":
            env_i = i
    if env_i is None or env_i >= end:
        raise RuntimeError("functions service has no environment")
    lines.insert(env_i + 1, f"      {key}: ${{{key}}}")
    return "\n".join(lines) + ("\n" if compose.endswith("\n") else "")


def _finish(client, run, secrets: dict[str, str]) -> int:
    env_path = f"{REMOTE_DOCKER}/.env"
    sftp = client.open_sftp()
    try:
        with sftp.open(env_path, "r") as f:
            text = f.read().decode("utf-8", "replace")
    except IOError:
        text = ""

    # Убрать старые Studio/OAuth-секреты, если остались.
    obsolete = (
        "GIGACHAT_AUTH_KEY=",
        "GIGACHAT_CREDENTIALS=",
        "GIGACHAT_CLIENT_ID=",
        "GIGACHAT_CLIENT_SECRET=",
        "GIGACHAT_SCOPE=",
    )
    skip_prefixes = tuple(f"{k}=" for k in secrets) + obsolete
    lines = [
        ln
        for ln in text.splitlines()
        if not any(ln.startswith(p) for p in skip_prefixes)
    ]
    for key, value in secrets.items():
        lines.append(f"{key}={value}")
    with sftp.open(env_path, "w") as f:
        f.write(("\n".join(lines) + "\n").encode())
    print("env keys written:", ", ".join(secrets.keys()))

    compose_path = f"{REMOTE_DOCKER}/docker-compose.yml"
    with sftp.open(compose_path, "r") as f:
        compose = f.read().decode("utf-8", "replace")
    updated = compose
    for key in COMPOSE_PASSTHROUGH:
        if key in secrets:
            updated = _insert_env_passthrough(updated, key)
    if updated != compose:
        with sftp.open(compose_path, "w") as f:
            f.write(updated.encode())
        print("compose env passthrough updated")
    else:
        print("compose already has needed keys")

    for name in ("sabr-parse", "sabr-chat", "admin-content", "_shared"):
        local_dir = LOCAL_FUNCS / name
        remote_dir = f"{REMOTE_FUNCS}/{name}"
        run(f"mkdir -p {remote_dir}")
        for local in local_dir.glob("*.ts"):
            sftp.put(str(local), f"{remote_dir}/{local.name}")
            print(f"uploaded {name}/{local.name}")

    for local_sql, remote_name in (
        (SQL_FILE, "/tmp/sabr_ai.sql"),
        (SQL_PATCH, "/tmp/sabr_ai_gigachat.sql"),
    ):
        sftp.put(str(local_sql), remote_name)
    sftp.close()

    db = run("docker ps --format '{{.Names}}'").split()
    db_name = next((c for c in db if c.endswith("-db") or c == "supabase-db"), None)
    if db_name is None:
        print("db container not found:", db)
        return 1
    print("db container:", db_name)
    for remote_sql in ("/tmp/sabr_ai.sql", "/tmp/sabr_ai_gigachat.sql"):
        sql_out = run(
            f"docker exec -i {db_name} psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f - < {remote_sql}"
        )
        print(sql_out.strip()[-800:])
        run(f"rm -f {remote_sql}")

    up = run(
        f"cd {REMOTE_DOCKER} && docker compose up -d --force-recreate --no-deps functions"
    )
    print(up.strip()[-400:])
    client.close()
    print("setup ok")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except Exception as e:
        print(type(e).__name__, str(e)[:500], file=sys.stderr)
        raise SystemExit(1)
