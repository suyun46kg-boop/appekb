"""One-shot: print public.listings columns from VDS. Password from SSH_PASS."""
import os
import sys

import paramiko

password = os.environ.get("SSH_PASS")
if not password:
    print("SSH_PASS is not set", file=sys.stderr)
    raise SystemExit(1)

client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect("139.100.232.15", username="root", password=password, timeout=20)

sql = (
    "SELECT column_name, data_type, udt_name, is_nullable "
    "FROM information_schema.columns "
    "WHERE table_schema='public' AND table_name='listings' "
    "ORDER BY ordinal_position;"
)
cmd = (
    "docker exec -i supabase-db psql -U postgres -d postgres "
    f"-c \"{sql}\""
)
_stdin, stdout, stderr = client.exec_command(cmd, timeout=40)
out = stdout.read().decode("utf-8", "replace")
err = stderr.read().decode("utf-8", "replace")
client.close()
print(out)
if err.strip():
    print(err, file=sys.stderr)
