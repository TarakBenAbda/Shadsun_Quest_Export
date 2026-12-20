#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/build_pack.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Construit un pack natif à partir d'itinéraires au format v1
#      (#SQE-ITINERAIRE v1 / #SQE-ROUTE v1), un guide par bloc. Même
#      correspondance que Import.RouteToPack côté jeu. Une zone sans numéro de
#      carte (#1234) ne reçoit pas de coordonnées (aucune conversion devinée) ;
#      les coordonnées v1 sont marquées « unverified ».
#      Pour une autre source autorisée : produire un JSON conforme au contrat
#      (docs/CONTRAT-GUIDE-PACK-v1.md), puis validate_pack.py / prepare_pack.py.
# EN : Builds a native pack from v1 route blocks (one guide per block).
# Usage : python3 tools/build_pack.py ITINERAIRES.txt --pack-id mon.pack --out pack.sqe.json [--title T] [--locale frFR]
# =============================================================================
import argparse
import re
import sys

import sqe_pack as S

ACTIONS = {
    "aller": "go", "go": "go", "parler": "talk", "talk": "talk", "tuer": "kill", "kill": "kill",
    "ramasser": "loot", "loot": "loot", "utiliser": "use", "use": "use", "accepter": "accept", "accept": "accept",
    "rendre": "turnin", "turnin": "turnin", "vol": "fly", "fly": "fly", "bateau": "boat", "boat": "boat",
    "foyer": "hearth", "hearth": "hearth", "entraîner": "train", "entrainer": "train", "train": "train",
    "marchand": "shop", "vendor": "shop", "note": "note",
}
V1_TO_NATIVE = {"go": "navigate", "talk": "interact", "kill": "questObjective", "loot": "questObjective",
                "use": "useItem", "accept": "acceptQuest", "turnin": "turnInQuest", "fly": "fly", "boat": "transport",
                "hearth": "useHearthstone", "train": "trainSkill", "shop": "vendorHint", "note": "note"}


def parse_blocks(text):
    blocks, current = [], None
    for raw in text.splitlines():
        line = raw.strip()
        if re.match(r"^#SQE-(ITINERAIRE|ROUTE) v1", line):
            current = {"title": None, "steps": []}
            blocks.append(current)
        elif line in ("#FIN", "#END"):
            current = None
        elif current is not None:
            m = re.match(r"^(titre|title)\s*:\s*(.+)$", line, re.I)
            if m:
                current["title"] = m.group(2).strip()
            elif "|" in line:
                current["steps"].append(line)
    return blocks


def parse_step(line):
    cols = [c.strip() for c in line.split("|")]
    while len(cols) < 4:
        cols.append("")
    step = {"action": ACTIONS.get(cols[1].lower(), "note"), "text": "", "fields": {}}
    zone = re.search(r"#(\d+)", cols[2])
    step["mapId"] = int(zone.group(1)) if zone else None
    coords = re.match(r"^([\d.]+)[ ,;]+([\d.]+)$", cols[3])
    if coords:
        step["x"], step["y"] = float(coords.group(1)), float(coords.group(2))
    texts = []
    for col in cols[4:]:
        m = re.match(r"^(niv|lvl|quete|quest|cible|target|source|etat|state|desc|description|details|detail)\s*:\s*(.*)$", col, re.I)
        if m:
            key = m.group(1).lower()
            if key in ("desc", "description", "details", "detail"):
                previous = step["fields"].get("desc")
                step["fields"]["desc"] = (previous + " " if previous else "") + m.group(2).strip()
            else:
                step["fields"][key] = m.group(2).strip()
        elif col:
            texts.append(col)
    step["text"] = " ".join(texts)
    return step


def route_to_guide(block, index, locale, texts):
    gid = "g%d" % index
    texts["%s.title" % gid] = block["title"] or ("Guide %d" % index)
    steps = []
    for n, line in enumerate(block["steps"], 1):
        v1 = parse_step(line)
        kind = V1_TO_NATIVE[v1["action"]]
        key = "%s.s%d" % (gid, n)
        texts[key] = v1["text"] or v1["action"]
        action = {"id": "%s.a%d" % (gid, n), "type": kind, "textKey": key}
        quest = v1["fields"].get("quete") or v1["fields"].get("quest")
        if v1.get("mapId") and "x" in v1 and kind not in ("fly", "transport", "useHearthstone"):
            action["coords"] = {"kind": "map_percent", "mapId": v1["mapId"], "x": v1["x"], "y": v1["y"],
                                "verification": "unverified", "source": v1["fields"].get("source", "v1")}
        if kind in ("questObjective", "acceptQuest", "turnInQuest"):
            if quest and quest.isdigit():
                action["questId"] = int(quest)
            else:
                action["type"] = "note"
        if kind == "useItem":
            action["type"] = "manual"
        if kind in ("fly", "transport", "useHearthstone"):
            if v1.get("mapId"):
                action["toMapId"] = v1["mapId"]
            elif kind != "useHearthstone":
                action["type"] = "note"
            if kind == "transport" and action["type"] == "transport":
                action["mode"] = "boat"
        target = v1["fields"].get("cible") or v1["fields"].get("target")
        if target and action["type"] in ("questObjective", "note"):
            names = [t.strip() for t in target.split(",") if t.strip()]
            if names:
                if action["type"] == "note":
                    action["type"] = "target"
                action["targets"] = [{"names": {locale: name}} for name in names[:8]]
        step = {"id": "%s.s%d" % (gid, n), "order": n, "actions": [action]}
        if v1["fields"].get("desc"):
            texts[key + ".details"] = v1["fields"]["desc"]
            step["detailsKey"] = key + ".details"
        if v1.get("mapId"):
            step["zoneMapId"] = v1["mapId"]
        steps.append(step)
    return {"guideId": gid, "titleKey": "%s.title" % gid, "steps": steps}


def build(text, pack_id, title=None, locale="frFR", revision="1"):
    blocks = parse_blocks(text)
    texts = {}
    guides = [route_to_guide(b, i, locale, texts) for i, b in enumerate(blocks, 1) if b["steps"]]
    return {"schemaVersion": 1, "packId": pack_id, "revision": revision, "game": "FOREVER", "sourceLocale": locale,
            "metadata": {"title": title or pack_id, "provenance": "Itinéraires v1 convertis par build_pack.py"},
            "texts": {locale: texts}, "guides": guides}


def main(argv=None):
    parser = argparse.ArgumentParser(description="Construit un pack natif depuis des itinéraires v1")
    parser.add_argument("file")
    parser.add_argument("--pack-id", required=True)
    parser.add_argument("--out", required=True)
    parser.add_argument("--title")
    parser.add_argument("--locale", default="frFR")
    parser.add_argument("--revision", default="1")
    args = parser.parse_args(argv)
    with open(args.file, "rb") as handle:
        text = S.decode_bytes(handle.read())
    pack = build(text, args.pack_id, args.title, args.locale, args.revision)
    report = S.validate(pack)
    print(S.report_text(report))
    if not report.ok:
        return 1
    with open(args.out, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(S.canonical(pack))
    print("Écrit : " + args.out)
    return 0


if __name__ == "__main__":
    sys.exit(main())
