import json
import sys

pending = {}
for line in open(r"C:\Users\suyun\AppData\Local\Temp\pending_compact.txt", encoding="utf-8"):
    i, rest = line.split("|", 1)
    pending[int(i)] = rest.split("|", 1)[0]

out = open(r"C:\Users\suyun\AppData\Local\Temp\agent_tags.jsonl", "a", encoding="utf-8")
for raw in sys.stdin:
    raw = raw.strip()
    if not raw:
        continue
    parts = raw.split("|")
    idx = int(parts[0])
    topic, subtype, offer, whom, district, conf = parts[1:]
    rec = {
        "id": pending[idx],
        "ai_topic": topic,
        "ai_subtype": subtype,
        "ai_offer_or_seek": offer,
        "ai_for_whom": whom,
        "ai_district": None if district == "-" else district,
        "ai_confidence": conf,
    }
    out.write(json.dumps(rec, ensure_ascii=False) + "\n")
out.close()
print("appended")
