import json, os, sys
from collections import Counter
from pathlib import Path
import paramiko

password = os.environ.get("SSH_PASS")
if not password:
    print("SSH_PASS is not set", file=sys.stderr)
    raise SystemExit(1)

out = Path(__file__).resolve().parents[1] / "tools" / "_tmp_listings_sample.json"
client = paramiko.SSHClient()
client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
client.connect("139.100.232.15", username="root", password=password, timeout=25)

sql = (
    "SELECT json_agg(row_to_json(t)) FROM ("
    " SELECT id::text, title, left(coalesce(description,''), 180) AS description,"
    " price, city, category_id, category_name,"
    " ai_subtype, ai_district, ai_offer_or_seek, ai_for_whom, origin"
    " FROM public.listings"
    " ORDER BY created_at DESC NULLS LAST"
    " LIMIT 300) t;"
)
cmd = "docker exec -i supabase-db psql -U postgres -d postgres -At -c " + repr(sql)
_i, stdout, stderr = client.exec_command(cmd, timeout=120)
raw = stdout.read().decode("utf-8", "replace").strip()
err = stderr.read().decode("utf-8", "replace")
client.close()
if err.strip():
    print(err[:500], file=sys.stderr)
if not raw:
    print("empty", file=sys.stderr)
    raise SystemExit(2)
rows = json.loads(raw.splitlines()[-1])
out.write_text(json.dumps(rows, ensure_ascii=False, indent=1), encoding="utf-8")
print("saved", out, "n", len(rows))
cats = Counter((r.get("category_id"), r.get("category_name")) for r in rows)
print("categories_top:")
for (cid, name), n in cats.most_common(25):
    print(f"  {cid}\t{n}\t{name}")
print("ai_subtype:", dict(Counter(r.get("ai_subtype") or "null" for r in rows)))
print("ai_offer:", dict(Counter(r.get("ai_offer_or_seek") or "null" for r in rows)))
print("ai_district_top:", Counter(r.get("ai_district") or "null" for r in rows).most_common(12))
seen = set()
print("title_samples:")
for (cid, name), _ in cats.most_common(12):
    for r in rows:
        if r.get("category_id") == cid and cid not in seen:
            t = (r.get("title") or "")[:80]
            print(f"  [{cid}] {name}: {t}")
            seen.add(cid)
            break
