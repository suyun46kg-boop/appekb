import json

pending = []
for line in open(r"C:\Users\suyun\AppData\Local\Temp\pending_compact.txt", encoding="utf-8"):
    pending.append(line.split("|", 2)[1])

tags = []
for line in open(r"C:\Users\suyun\AppData\Local\Temp\agent_tags.jsonl", encoding="utf-8"):
    if line.strip():
        tags.append(json.loads(line)["id"])

print("pending", len(pending), "tags", len(tags), "unique", len(set(tags)))
missing = [i for i in pending if i not in set(tags)]
extra = [i for i in tags if i not in set(pending)]
print("missing", len(missing), "extra", len(extra))
if missing[:5]:
    print("missing sample", missing[:5])
