"""Разметка объявлений правилами агента, без GigaChat."""
import json
import os
import re
import sys

import paramiko

password = os.environ.get("SSH_PASS")
if not password:
    print("SSH_PASS missing", file=sys.stderr)
    raise SystemExit(1)

DISTRICTS = [
    ("uralmash", r"уралмаш"),
    ("elmash", r"эль?маш"),
    ("himmash", r"химмаш"),
    ("botanika", r"ботани"),
    ("akadem", r"академ"),
    ("viz", r"(?<![а-я])виз(е|овск)?(?![а-я])"),
    ("vtorchermet", r"вторчермет|вторчик"),
    ("zhbi", r"(?<![а-я])жби(?![а-я])"),
    ("center", r"(?<![а-я])(центр\w{0,2}|борбор\w*)(?![а-я])"),
    ("uktus", r"уктус"),
    ("sortirovka", r"сортиров"),
    ("avtovokzal", r"автовокзал"),
    ("vokzal", r"(?<!авто)вокзал"),
    ("pionerka", r"пионер"),
    ("shartash", r"шарташ"),
    ("elizavet", r"елизавет"),
    ("yugo-zapad", r"юго[- ]?запад"),
    ("vtuzgorodok", r"втуз"),
    ("shirokaya", r"широк\w+ речк"),
    ("koltsovo", r"кольцов"),
    ("solnechny", r"солнечн"),
    ("zarechny", r"заречн"),
    ("parkovy", r"парков(ый|ого|ом)(?![а-я])"),
    ("7-klyuchey", r"(семь|7|семи) ключ"),
    ("sinie-kamni", r"син(ие|их) камн"),
    ("kompressorny", r"компрессорн"),
    ("nizhneisetsk", r"нижне[- ]?исетск"),
]

HOUSING_OFFER = {3, 301, 12}
HOUSING_SEEK = {302}
JOB = {2, 201, 5, 202}
AUTO = {1, 101, 102, 103, 104, 105, 106, 107}
TAXI = {1401, 1402}
SERVICES = {4, 6, 7, 8, 13}
SELL = {9, 11}


def norm(text: str) -> str:
    return re.sub(r"\s+", " ", (text or "").lower().replace("ё", "е")).strip()


def district_of(text: str):
    if re.search(r"(торгов|бизнес|миграц|тц|трц|бц).{0,12}центр|центр.{0,12}(торгов|тц)", text):
        text = re.sub(r"центр\w*", " ", text)
    for did, pattern in DISTRICTS:
        if re.search(pattern, text):
            return did
    return None


def classify(title: str, description: str, category_id, category_name: str) -> dict:
    text = norm(f"{title} {description} {category_name or ''}")
    cat = int(category_id) if str(category_id or "").isdigit() else None
    district = district_of(text)

    job_with_home = bool(
        re.search(r"(работ|жумуш|вакан).{0,24}(жиль|турак|батир|квартир)", text)
        or re.search(r"(жиль|турак).{0,24}(работ|жумуш)", text)
        or "турак жайы менен жумуш" in text
    )
    taxi = bool(re.search(r"такс|границ|манас|попутчик|байт[её]к|бишкек", text))
    auto_rent = bool(re.search(r"аренд\w*\s+авто|авто.{0,12}аренд|прокат авто|машина в аренд", text)) or cat == 105
    auto = bool(re.search(r"авто|машин|запчаст|легков|грузов|мото|тойота|хундай|bmw|киа", text)) or cat in AUTO
    housing = bool(re.search(r"квартир|батир|комнат|койк|жиль|бөлм|болм|орун|студи|хостел|шерик", text)) or cat in (HOUSING_OFFER | HOUSING_SEEK)
    job = job_with_home or bool(re.search(r"работ|вакан|жумуш|подработ|резюме|халтур", text)) or cat in JOB
    services = bool(re.search(r"услуг|ремонт|красот|макияж|сантех|электрик|няня|парикмах", text)) or cat in SERVICES
    sell = bool(re.search(r"сатылат|прода[ею]|куплю|айфон", text)) or cat in SELL

    if taxi and not auto_rent:
        topic = "taxi"
    elif job_with_home or (job and not housing):
        topic = "job"
    elif housing and not auto_rent:
        topic = "housing"
    elif auto or auto_rent:
        topic = "auto"
    elif sell:
        topic = "sell"
    elif services:
        topic = "services"
    elif cat in TAXI:
        topic = "taxi"
    else:
        topic = "other"

    subtype = "unrecognized"
    if topic == "housing":
        if re.search(r"койк|хостел|орун|шерик|подсел|бир бала|бир кыз|место в", text):
            subtype = "bed"
        elif re.search(r"студи", text):
            subtype = "studio"
        elif re.search(r"комнат|бөлм|болм", text) and not re.search(r"квартир|батир", text):
            subtype = "room"
        elif re.search(r"квартир|батир|однушк|двушк", text):
            subtype = "flat"

    seek_words = bool(re.search(r"ищу|ищем|нужн|керек|издеп|сниму|резюме", text))
    offer_words = bool(re.search(r"сдам|сдаю|сдается|сдаётся|берилет|алабыз|подселим|шерик|требуется|вакан", text))
    if topic == "housing":
        if cat in HOUSING_SEEK or (seek_words and not offer_words):
            offer = "seek"
        elif offer_words or cat in HOUSING_OFFER:
            offer = "offer"
        else:
            offer = "unclear"
    elif topic == "job":
        offer = "seek" if cat == 202 or (seek_words and not offer_words) else "offer"
    elif topic == "auto" and auto_rent:
        offer = "offer"
    elif topic in ("auto", "sell"):
        offer = "offer"
    else:
        offer = "unclear"

    whom = "unspecified"
    if re.search(r"девушк|женщин|кыз", text):
        whom = "female"
    elif re.search(r"парен|мужчин|эркек", text):
        whom = "male"
    elif re.search(r"семь|үй-бүл|семье", text):
        whom = "family"

    confidence = "low" if topic == "other" or (topic == "housing" and subtype == "unrecognized") else "high"
    return {
        "ai_topic": topic,
        "ai_subtype": subtype if topic == "housing" else "unrecognized",
        "ai_offer_or_seek": offer,
        "ai_for_whom": whom,
        "ai_district": district,
        "ai_confidence": confidence,
    }


def sql_quote(value):
    if value is None:
        return "NULL"
    return "'" + str(value).replace("'", "''") + "'"


def main() -> int:
    client = paramiko.SSHClient()
    client.set_missing_host_key_policy(paramiko.AutoAddPolicy())
    client.connect("139.100.232.15", username="root", password=password, timeout=25)

    def run(cmd: str, timeout: int = 180) -> str:
        _i, out, err = client.exec_command(cmd, timeout=timeout)
        text = out.read().decode("utf-8", "replace")
        error = err.read().decode("utf-8", "replace")
        if out.channel.recv_exit_status() != 0:
            raise RuntimeError(error[-400:] or text[-400:])
        return text

    raw = run(
        "docker exec supabase-db psql -U postgres -d postgres -tAc "
        "\"SELECT coalesce(json_agg(row_to_json(t)), '[]'::json) FROM ("
        "SELECT id::text, title, left(coalesce(description,''), 400) AS description, "
        "category_id, category_name FROM public.listings "
        "WHERE ai_processed_at IS NULL AND ai_manual IS NOT TRUE "
        "ORDER BY created_at DESC) t;\""
        ,
        timeout=120,
    )
    rows = json.loads(raw.strip() or "[]")
    print("pending", len(rows), flush=True)
    if not rows:
        client.close()
        return 0

    updates = []
    for row in rows:
        tags = classify(row.get("title") or "", row.get("description") or "", row.get("category_id"), row.get("category_name") or "")
        updates.append(
            "("
            + ", ".join(
                [
                    sql_quote(row["id"]),
                    sql_quote(tags["ai_topic"]),
                    sql_quote(tags["ai_subtype"]),
                    sql_quote(tags["ai_offer_or_seek"]),
                    sql_quote(tags["ai_for_whom"]),
                    sql_quote(tags["ai_district"]),
                    sql_quote(tags["ai_confidence"]),
                ]
            )
            + ")"
        )

    sftp = client.open_sftp()
    chunk = 200
    for index in range(0, len(updates), chunk):
        part = updates[index : index + chunk]
        sql = (
            "UPDATE public.listings AS l SET "
            "ai_topic = v.ai_topic, ai_subtype = v.ai_subtype, "
            "ai_offer_or_seek = v.ai_offer_or_seek, ai_for_whom = v.ai_for_whom, "
            "ai_district = v.ai_district, ai_confidence = v.ai_confidence, "
            "ai_processed_at = now() "
            "FROM (VALUES "
            + ",".join(part)
            + ") AS v(id, ai_topic, ai_subtype, ai_offer_or_seek, ai_for_whom, ai_district, ai_confidence) "
            "WHERE l.id::text = v.id AND l.ai_manual IS NOT TRUE AND l.ai_processed_at IS NULL;"
        )
        with sftp.file("/tmp/tag_agent.sql", "w") as handle:
            handle.write(sql)
        run("docker exec -i supabase-db psql -U postgres -d postgres -v ON_ERROR_STOP=1 -f - < /tmp/tag_agent.sql", timeout=180)
        print("wrote", index + len(part), flush=True)
    run("rm -f /tmp/tag_agent.sql")
    sftp.close()
    stats = run(
        "docker exec supabase-db psql -U postgres -d postgres -c "
        "\"SELECT count(*) FILTER (WHERE ai_processed_at IS NOT NULL) AS tagged, "
        "count(*) FILTER (WHERE ai_processed_at IS NULL) AS pending FROM public.listings;\""
    )
    print(stats, flush=True)
    client.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
