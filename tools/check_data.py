"""data/ の検査。使い方: python3 tools/check_data.py"""
import json, pathlib, sys
D = pathlib.Path(__file__).resolve().parent.parent / "data"
data = {p.stem: json.loads(p.read_text(encoding="utf-8")) for p in D.glob("*.json")}
errors = []
def check(ok, text):
    if not ok: errors.append(text)
expect = {"enemies": 100, "fish": 60, "gathering": 60, "fields": 12, "lost_items": 48, "notices": 60, "titles": 40, "heads": 30, "keys": 24, "radio_stories": 10, "legendaries": 6, "affixes": 12, "residents": 8}
for name, n in expect.items():
    check(len(data[name]) == n, f"{name}: {n}件のはずが{len(data[name])}件")
ids = [x["id"] for k in data for x in (data[k] if isinstance(data[k], list) else []) if "id" in x]
check(len(ids) == len(set(ids)), "idが重なっています")
fields = {f["id"] for f in data["fields"]}
types = set(data["enemy_types"])
for e in data["enemies"]:
    if e["class"] != "special":
        check(e["field"] in fields, f"{e['name']}: フィールドがありません")
        check(set(e["types"]) <= types, f"{e['name']}: 動きの型がありません")
for kind in ("enemies", "fish", "gathering"):
    for x in data[kind]:
        check(x["times"] and x["weathers"] and x["description"], f"{x['name']}: 出る条件か説明がありません")
check(abs(sum(data["balance"]["loot"]["rarity_pct"].values()) - 100) < 1e-6, "珍しさの合計が100%ではありません")
# 素材を余さず使うための検査
mats = {m["id"]: m for m in data["materials"]}
check(len(mats) == 99, f"素材: 99件のはずが{len(mats)}件(「見なかったもの」だけは戦わないので落とさない)")
for e in data["enemies"]:
    if e["name"] != "見なかったもの":
        check(e.get("material_id") in mats, f"{e['name']}: 落とす素材がありません")
    for key in ("attack_text", "signal", "behavior", "weakness"):
        check(e.get(key), f"{e['name']}: {key}がありません")
known = set(mats) | {g["id"] for g in data["gathering"]}
spent = set()
for r in data["recipes"]["recipes"]:
    spent |= {i["id"] for i in r["ingredients"]}
for g in data["tailoring"]["gear"]:
    for step in g["steps"]:
        spent |= {i["id"] for i in step["ingredients"]}
check(spent <= known, f"存在しない材料: {spent - known}")
for m in mats.values():
    fixed = [u for u in m["uses"] if u["what"] != "余った分。上限なし"]
    endless = [u for u in m["uses"] if u["what"] == "余った分。上限なし"]
    check(fixed, f"{m['name']}: 決まった使い道がありません")
    check(len(endless) >= 2, f"{m['name']}: 余った分の行き先が足りません")
    check(m["class"] == "special" or m["id"] in spent, f"{m['name']}: どの作り方にも使われていません")
for g in data["gathering"]:
    check(g["id"] in spent, f"{g['name']}: どの作り方にも使われていません")
# 追加の14要素
for name in ("rebirth", "buttons", "arena", "factions", "reputation", "garden", "treasure_maps", "emotes", "partners", "storage", "character", "daily_requests", "idle"):
    check(name in data and 1 <= data[name]["stage"] <= 11, f"{name}: データか段階がありません")
check({b["stat"] for b in data["buttons"]["buttons"]} == {a["stat"] for a in data["affixes"]}, "ボタンと追加性能がそろっていません")
bases = {c["id"]: {s if isinstance(s, str) else s["name"] for s in c["skills"]} for c in data["classes"]["classes"]}
check(len(data["classes"]["advanced"]["classes"]) == 6, "上級職が6つではありません")
for a in data["classes"]["advanced"]["classes"]:
    check(all(s["replaces"] in bases[a["base"]] for s in a["skills"]), f"{a['name']}: 置き換える技がありません")
gathers = {g["id"] for g in data["gathering"]}
check({c["field"] for c in data["garden"]["crops"]} == fields, "花壇の種がフィールドとそろっていません")
for c in data["garden"]["crops"]:
    check({h["id"] for h in c["harvest"]} | {c["rare"]["id"]} <= gathers, f"{c['name']}: 収穫物がありません")
check({t["field"] for t in data["treasure_maps"]["treasures"]} == fields, "宝がフィールドとそろっていません")
people = {r["name"] for r in data["residents"]}
check({p["name"] for p in data["partners"]["partners"]} == people - {"初心者"}, "届け出の相手が住人とそろっていません")
check(len(data["reputation"]["groups"]) == 6 and all(len(g["lines"]) == 5 for g in data["reputation"]["groups"]), "評判の集まりか言葉が足りません")
check(set(data["character"]["choices"]) and len(data["character"]["default"]) == len(data["character"]["choices"]), "見た目の最初の値がそろっていません")
check(len(data["achievements"]) == 38, "実績が38個ではありません")
# 街と、サイドストーリー
folk = {f["id"] for t in data["towns"] for f in t["folks"]} | {r["id"] for r in data["residents"]}
town_ids = {t["id"] for t in data["towns"]}
enemy_ids = {e["id"] for e in data["enemies"]}
gestures = {g["id"] for g in data["emotes"]["gestures"]}
for t in data["towns"]:
    f = next((f for f in data["fields"] if f["id"] == t["field"]), None)
    check(f and f["center_px"] == t["center"], f"{t['name']}: 場所の中心とそろっていません")
    check(len([q for q in data["quests"] if q.get("town") == t["id"]]) >= 3, f"{t['name']}: 依頼が3件ありません")
names = {e["name"] for e in data["enemies"]} | {m["name"] for m in data["materials"]}
for q in data["quests"]:
    check(q["target"] in names and q.get("town", "") in town_ids | {""}, f"{q['name']}: 相手か街がありません")
for s in data["side_stories"]:
    check(s["giver"] in folk, f"{s['title']}: 話す人がいません")
    for e in s["episodes"]:
        t = e["task"]
        ok = {"kill": lambda: t["target"] in enemy_ids, "mat": lambda: t["target"] in mats, "talk": lambda: t["target"] in folk and t["lines"], "gesture": lambda: t["target"] in folk and t["gesture"] in gestures, "visit": lambda: set(t["targets"]) <= town_ids, "spot": lambda: t["field"] in fields and t["lines"], "path": lambda: t["target"] == "any", "word": lambda: t["target"] == "any", "maze": lambda: t["target"] in ("room", "rest"), "cards": lambda: t["target"] in ("any", "win"), "part": lambda: t["target"] in ("朝", "昼", "夕", "夜")}.get(t["type"], lambda: False)
        check(ok(), f"{s['title']} {e['title']}: 頼みごとの相手がありません")
        check(e["intro"] and e["done"] and e["wait"] and t["text"], f"{s['title']} {e['title']}: 文が足りません")
import os
# 自動更新で届くのは .gd / .tscn / .tres だけの時がある。それ以外の部品を、プログラムから直接読まない
import glob, re
_root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
for f in glob.glob(os.path.join(_root, "scripts", "**", "*.gd"), recursive=True):
    with open(f, encoding="utf-8") as fh:
        check(not re.search(r'load\("res://[^"]+\.gdshader"', fh.read()), f"{os.path.basename(f)}: .gdshader は自動更新で届きません。文字で持ってください")
print("\n".join(errors) if errors else f"問題ありません({len(data)}個のファイル)")
sys.exit(bool(errors))
