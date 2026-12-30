import os, sys
from pathlib import Path
import paramiko

password = os.environ.get("SSH_PASS")
if not password:
    print("SSH_PASS missing", file=sys.stderr)
    raise SystemExit(1)

ROOT = Path(__file__).resolve().parents[1]
LOCAL = ROOT / "supabase" / "functions"
SQL = ROOT / "supabase" / "sabr_ai_topic.sql"
REMOTE_FUNCS = "/root/supabase/docker/volumes/functions"
REMOTE_DOCKER = "/root/supabase/docker"

client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect("139.100.232.15", username="root", password=password, timeout=25)

def run(cmd, timeout=180):
    _i, out, err = client.exec_command(cmd, timeout=timeout)
    o = out.read().decode("utf-8", "replace")
    e = err.read().decode("utf-8", "replace")
    code = out.channel.recv_exit_status()
    if code != 0:
        raise RuntimeError(f"{cmd}\n{o}\n{e}")
    return o

sftp = client.open_sftp()
sftp.put(str(SQL), "/tmp/sabr_ai_topic.sql")
for name in ("sabr-parse", "sabr-chat", "_shared"):
    remote = f"{REMOTE_FUNCS}/{name}"
    run(f"mkdir -p {remote}")
    for f in (LOCAL / name).glob("*.ts"):
        sftp.put(str(f), f"{remote}/{f.name}")
        print("uploaded", name, f.name)
sftp.close()

print(run("docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f - < /tmp/sabr_ai_topic.sql")[-500:])
run("rm -f /tmp/sabr_ai_topic.sql")
print(run("docker restart supabase-edge-functions").strip())
print(run("bash -lc 'for i in $(seq 1 30); do s=$(docker inspect -f {{.State.Health.Status}} supabase-edge-functions 2>/dev/null || echo starting); echo wait_$i:$s; [ \"$s\" = healthy ] && exit 0; sleep 2; done; exit 0'"))

# service role from env for internal curl
env_text = run(f"grep -E '^(SERVICE_ROLE_KEY|ANON_KEY|JWT_SECRET)=' {REMOTE_DOCKER}/.env || true")
service = ""
for line in env_text.splitlines():
    if line.startswith("SERVICE_ROLE_KEY="):
        service = line.split("=", 1)[1].strip().strip('"').strip("'")
if not service:
    # fallback name used by some stacks
    env_text2 = run(f"grep -E 'SERVICE_ROLE' {REMOTE_DOCKER}/.env | head -n 5 || true")
    print("env_hint", env_text2[:300])
    raise SystemExit("no SERVICE_ROLE_KEY")

net = run(
    "docker inspect -f '{{range $k,$v := .NetworkSettings.Networks}}{{$k}}{{end}}' supabase-kong"
).strip() or "supabase_default"
print("docker_net", net)

# Kong не на host:8000 — бьём через docker-сеть или nginx.
def call_parse() -> str:
    body = "{\"limit\":100}"
    auth = f"Authorization: Bearer {service}"
    candidates = [
        (
            f"docker run --rm --network {net} curlimages/curl:8.5.0 "
            f"-sS -m 600 -X POST http://kong:8000/functions/v1/sabr-parse "
            f"-H '{auth}' -H 'Content-Type: application/json' -d '{body}'"
        ),
        (
            "docker exec supabase-kong curl -sS -m 600 "
            "-X POST http://127.0.0.1:8000/functions/v1/sabr-parse "
            f"-H '{auth}' -H 'Content-Type: application/json' -d '{body}'"
        ),
        (
            "curl -skS -m 600 -X POST https://ekbkyrgyz.site/functions/v1/sabr-parse "
            f"-H '{auth}' -H 'Content-Type: application/json' -d '{body}'"
        ),
        (
            "curl -sS -m 600 -X POST http://127.0.0.1/functions/v1/sabr-parse "
            f"-H '{auth}' -H 'Content-Type: application/json' -d '{body}'"
        ),
    ]
    last_err = None
    for cmd in candidates:
        try:
            out = run(cmd, timeout=900)
            if out.strip().startswith("{"):
                return out
            print("non_json", cmd[:80], out[:200])
        except Exception as ex:
            last_err = ex
            print("parse_try_fail", str(ex)[:240])
    raise RuntimeError(f"sabr-parse unreachable: {last_err}")

total_ok = 0
for i in range(3):
    out = call_parse()
    print(f"batch{i+1}", out[:400])
    try:
        import json
        data = json.loads(out)
        total_ok += int(data.get("processed") or 0)
        print(f"batch{i+1}_processed", data.get("processed"), "skipped", data.get("skipped"))
    except Exception as ex:
        print("parse_json_fail", ex)

print("total_processed_approx", total_ok)
stats = run(
    "docker exec -i supabase-db psql -U postgres -d postgres -c "
    "\"SELECT count(*) FILTER (WHERE ai_processed_at IS NOT NULL) AS tagged, "
    "count(*) FILTER (WHERE ai_topic IS NOT NULL) AS with_topic, "
    "count(*) FILTER (WHERE ai_processed_at IS NULL) AS pending "
    "FROM public.listings;\""
)
print(stats)
topics = run(
    "docker exec -i supabase-db psql -U postgres -d postgres -c "
    "\"SELECT ai_topic, count(*) FROM public.listings WHERE ai_topic IS NOT NULL "
    "GROUP BY 1 ORDER BY 2 DESC;\""
)
print(topics)
client.close()
print("done")
