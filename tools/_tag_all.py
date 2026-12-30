"""Разметить все объявления без ai_processed_at через sabr-parse на VDS."""
import json
import os
import sys

import paramiko

password = os.environ.get("SSH_PASS")
if not password:
    print("SSH_PASS missing", file=sys.stderr)
    raise SystemExit(1)

client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect("139.100.232.15", username="root", password=password, timeout=25)


def run(cmd: str, timeout: int = 180) -> str:
    _i, out, err = client.exec_command(cmd, timeout=timeout)
    text = out.read().decode("utf-8", "replace")
    error = err.read().decode("utf-8", "replace")
    code = out.channel.recv_exit_status()
    if code != 0:
        raise RuntimeError(f"cmd failed\n{text[-400:]}\n{error[-400:]}")
    return text


env_text = run("grep -E '^SERVICE_ROLE_KEY=' /root/supabase/docker/.env")
service = ""
for line in env_text.splitlines():
    if line.startswith("SERVICE_ROLE_KEY="):
        service = line.split("=", 1)[1].strip().strip('"').strip("'")
if not service:
    raise SystemExit("no SERVICE_ROLE_KEY")

net = run(
    "docker inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}} {{end}}' supabase-kong"
).split()[0]


def pending() -> str:
    return run(
        "docker exec supabase-db psql -U postgres -d postgres -tAc "
        "\"SELECT count(*) FILTER (WHERE ai_processed_at IS NULL AND ai_manual IS NOT TRUE), "
        "count(*) FILTER (WHERE ai_processed_at IS NOT NULL) FROM public.listings;\""
    ).strip()


def call_parse() -> dict:
    body = '{"limit":8}'
    cmd = (
        f"docker run --rm --network {net} curlimages/curl:8.5.0 "
        "-sS -m 180 -X POST http://kong:8000/functions/v1/sabr-parse "
        f"-H 'Authorization: Bearer {service}' -H 'Content-Type: application/json' "
        f"-d '{body}'"
    )
    raw = run(cmd, timeout=220).strip()
    start = raw.find("{")
    if start < 0:
        raise RuntimeError(raw[-300:])
    data = json.loads(raw[start:])
    if "processed" not in data:
        print("unexpected_keys", list(data)[:8], "error", str(data.get("error") or "")[:180], flush=True)
    return data


print("start", pending(), flush=True)
total_ok = 0
stalls = 0
previous_left = None
for i in range(1, 160):
    before = pending()
    data = call_parse()
    ok = int(data.get("processed") or 0)
    skipped = int(data.get("skipped") or 0)
    total_ok += ok
    after = pending()
    print(
        f"batch {i} ok={ok} skipped={skipped} provider={data.get('provider')} left={after}",
        flush=True,
    )
    left = int(after.split("|", 1)[0])
    if left == 0:
        break
    if previous_left == left and ok == 0:
        stalls += 1
        if stalls >= 3:
            break
    else:
        stalls = 0
    previous_left = left
    if before == after and ok == 0 and skipped == 0:
        stalls += 1

print("done_ok", total_ok, "final", pending(), flush=True)
client.close()
