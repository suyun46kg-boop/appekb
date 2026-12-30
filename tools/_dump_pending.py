import json

rows = json.load(open(r"C:\Users\suyun\AppData\Local\Temp\pending_listings.json", encoding="utf-8"))
with open(r"C:\Users\suyun\AppData\Local\Temp\pending_compact.txt", "w", encoding="utf-8") as out:
    for i, r in enumerate(rows):
        title = (r.get("title") or "").replace("\n", " ").strip()
        desc = (r.get("description") or "").replace("\n", " ").strip()[:180]
        cat = r.get("category_id")
        out.write(f"{i}|{r['id']}|{cat}|{title}|{desc}\n")
print(len(rows))
