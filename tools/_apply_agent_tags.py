import json
import os
import sys

import paramiko

password = os.environ.get("SSH_PASS")
if not password:
    print("SSH_PASS missing", file=sys.stderr)
    raise SystemExit(1)

tags = []
for line in open(r"C:\Users\suyun\AppData\Local\Temp\agent_tags.jsonl", encoding="utf-8"):
    if line.strip():
        tags.append(json.loads(line))


def q(value):
    if value is None:
        return "NULL"
    return "'" + str(value).replace("'", "''") + "'"


client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect("139.100.232.15", username="root", password=password, timeout=25)


def run(cmd, timeout=180):
    _i, out, err = client.exec_command(cmd, timeout=timeout)
    text = out.read().decode("utf-8", "replace")
    error = err.read().decode("utf-8", "replace")
    code = out.channel.recv_exit_status()
    if code != 0:
        raise RuntimeError(error[-500:] or text[-500:])
    return text


sftp = client.open_sftp()
chunk = 150
for index in range(0, len(tags), chunk):
    part = tags[index : index + chunk]
    values = []
    for row in part:
        values.append(
            "("
            + ", ".join(
                [
                    q(row["id"]),
                    q(row["ai_topic"]),
                    q(row["ai_subtype"]),
                    q(row["ai_offer_or_seek"]),
                    q(row["ai_for_whom"]),
                    q(row["ai_district"]),
                    q(row["ai_confidence"]),
                ]
            )
            + ")"
        )
    sql = (
        "UPDATE public.listings AS l SET "
        "ai_topic = v.ai_topic, ai_subtype = v.ai_subtype, "
        "ai_offer_or_seek = v.ai_offer_or_seek, ai_for_whom = v.ai_for_whom, "
        "ai_district = v.ai_district, ai_confidence = v.ai_confidence, "
        "ai_processed_at = now() "
        "FROM (VALUES "
        + ",".join(values)
        + ") AS v(id, ai_topic, ai_subtype, ai_offer_or_seek, ai_for_whom, ai_district, ai_confidence) "
        "WHERE l.id::text = v.id AND l.ai_manual IS NOT TRUE AND l.ai_processed_at IS NULL;"
    )
    with sftp.file("/tmp/agent_tags.sql", "w") as handle:
        handle.write(sql)
    run("docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f - < /tmp/agent_tags.sql")
    print("wrote", index + len(part), flush=True)

run("rm -f /tmp/agent_tags.sql")
sftp.close()
print(
    run(
        "docker exec supabase-db psql -U postgres -d postgres -c "
        "\"SELECT count(*) FILTER (WHERE ai_processed_at IS NOT NULL) AS tagged, "
        "count(*) FILTER (WHERE ai_processed_at IS NULL) AS pending, "
        "count(*) AS total FROM public.listings;\""
    )
)
client.close()
