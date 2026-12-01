#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/localize_pack.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Localisation des packs, sans jamais toucher à leur topologie :
#        extract : fiche de traduction (clé, texte source, cible, jetons)
#        apply   : applique une fiche → pack mis à jour et/ou enveloppe
#                  #SQE-PACK-TEXTS v1 à coller en jeu (traduction ajoutée
#                  plus tard à un pack déjà importé, progression intacte)
#        check   : couverture par langue, clés manquantes et obsolètes,
#                  parité des jetons entre langues
#      Jetons protégés : %s %d %%, {nom}, |cAARRGGBB … |r, |T…|t, sauts de
#      ligne. Les traducteurs ne modifient ni identifiants, ni nombres
#      techniques, ni coordonnées, ni conditions : l'empreinte de topologie
#      est vérifiée avant et après. Les noms officiels (quêtes, PNJ, zones)
#      restent à résoudre par identifiant en jeu ; s'ils sont inconnus, le
#      texte source est gardé.
# EN : Pack localisation (extract / apply / check) with protected tokens and
#      topology-hash checks.
# Usage : python3 tools/localize_pack.py extract PACK --locale enUS --out fiche.json
#         python3 tools/localize_pack.py apply PACK fiche.json [--out pack.json] [--texts-envelope textes.txt]
#         python3 tools/localize_pack.py check PACK
# =============================================================================
import argparse
import json
import re
import sys
from collections import Counter

import sqe_pack as S

TOKEN_RE = re.compile(r"%%|%[sdif]|\{[A-Za-z0-9_]+\}|\|c[0-9a-fA-F]{8}|\|r|\|T[^|]*\|t|\n")


def tokens(text):
    return Counter(TOKEN_RE.findall(text or ""))


def read_pack(path):
    with open(path, "rb") as handle:
        return S.read_pack_text(S.decode_bytes(handle.read()))


def used_keys(pack):
    report = S.validate(pack)
    if not report.ok:
        raise SystemExit("Pack invalide : corriger d'abord (validate_pack.py).")
    return report.used_keys


def extract(pack, locale):
    keys = used_keys(pack)
    source_locale = pack["sourceLocale"]
    source = pack["texts"].get(source_locale, {})
    target = pack["texts"].get(locale, {})
    entries = []
    for key in sorted(keys, key=lambda k: k.encode()):
        text = source.get(key)
        if text is None:
            for loc, mapping in pack["texts"].items():
                if key in mapping:
                    text = mapping[key]
                    break
        entries.append({"key": key, "source": text or "", "target": target.get(key, ""),
                        "tokens": sorted(tokens(text).elements())})
    return {"format": "sqe-translation-sheet-v1", "packId": pack["packId"], "revision": pack["revision"],
            "topologyHash": S.hashes(pack)["topology"], "sourceLocale": source_locale, "targetLocale": locale,
            "entries": entries}


def check_entry(entry):
    """Problèmes d'une entrée traduite. / Issues of a translated entry."""
    problems = []
    if entry["target"] and tokens(entry["source"]) != tokens(entry["target"]):
        problems.append("jetons différents (%s ≠ %s)" % (sorted(tokens(entry["source"]).elements()),
                                                         sorted(tokens(entry["target"]).elements())))
    return problems


def apply(pack, sheet):
    if sheet.get("format") != "sqe-translation-sheet-v1":
        raise SystemExit("Fiche de traduction inconnue.")
    before = S.hashes(pack)
    if sheet["packId"] != pack["packId"] or sheet["topologyHash"] != before["topology"]:
        raise SystemExit("Fiche préparée pour un autre pack ou une autre topologie : refus.")
    keys = used_keys(pack)
    locale = sheet["targetLocale"]
    if not S.LOCALE_RE.match(locale):
        raise SystemExit("Locale cible invalide.")
    texts, problems, applied = {}, [], 0
    for entry in sheet["entries"]:
        if entry["key"] not in keys:
            problems.append("%s : clé obsolète ignorée" % entry["key"])
            continue
        issues = check_entry(entry)
        if issues:
            problems.extend("%s : %s" % (entry["key"], issue) for issue in issues)
            continue
        if entry["target"]:
            texts[entry["key"]] = entry["target"]
            applied += 1
    updated = json.loads(json.dumps(S.to_plain(pack)))
    merged = dict(updated["texts"].get(locale, {}))
    merged.update(texts)
    updated["texts"][locale] = merged
    after = S.hashes(updated)
    if after["topology"] != before["topology"]:
        raise SystemExit("Erreur interne : la topologie a changé. Rien n'est écrit.")
    envelope_value = {"schemaVersion": 1, "packId": pack["packId"], "revision": pack["revision"],
                      "topologyHash": before["topology"], "locale": locale, "texts": texts}
    return updated, envelope_value, applied, problems


def check(pack):
    keys = used_keys(pack)
    lines = []
    source = pack["texts"].get(pack["sourceLocale"], {})
    for locale in sorted(pack["texts"], key=lambda s: s.encode()):
        mapping = pack["texts"][locale]
        present = [k for k in keys if k in mapping]
        missing = [k for k in keys if k not in mapping]
        obsolete = [k for k in mapping if k not in keys]
        mismatched = [k for k in present if k in source and tokens(source[k]) != tokens(mapping[k])]
        lines.append("%s : %d/%d textes · manquants : %d · obsolètes : %d · jetons différents : %d"
                     % (locale, len(present), len(keys), len(missing), len(obsolete), len(mismatched)))
        for key in missing[:20]:
            lines.append("  manquant : " + key)
        for key in mismatched[:20]:
            lines.append("  jetons : " + key)
    return "\n".join(lines)


def main(argv=None):
    parser = argparse.ArgumentParser(description="Localisation des packs / pack localisation")
    sub = parser.add_subparsers(dest="command", required=True)
    p_extract = sub.add_parser("extract")
    p_extract.add_argument("pack")
    p_extract.add_argument("--locale", required=True)
    p_extract.add_argument("--out", required=True)
    p_apply = sub.add_parser("apply")
    p_apply.add_argument("pack")
    p_apply.add_argument("sheet")
    p_apply.add_argument("--out")
    p_apply.add_argument("--texts-envelope")
    p_check = sub.add_parser("check")
    p_check.add_argument("pack")
    args = parser.parse_args(argv)
    pack = read_pack(args.pack)
    if args.command == "extract":
        sheet = extract(pack, args.locale)
        with open(args.out, "w", encoding="utf-8", newline="\n") as handle:
            json.dump(sheet, handle, ensure_ascii=False, indent=1)
        todo = sum(1 for e in sheet["entries"] if not e["target"])
        print("Fiche écrite : %s (%d clés, %d à traduire)" % (args.out, len(sheet["entries"]), todo))
    elif args.command == "apply":
        with open(args.sheet, encoding="utf-8") as handle:
            sheet = json.load(handle)
        updated, envelope_value, applied, problems = apply(pack, sheet)
        for problem in problems:
            print("Refusé : " + problem)
        if args.out:
            with open(args.out, "w", encoding="utf-8", newline="\n") as handle:
                handle.write(S.canonical(updated))
            print("Pack écrit : %s (topologie inchangée)" % args.out)
        if args.texts_envelope:
            with open(args.texts_envelope, "w", encoding="utf-8", newline="\n") as handle:
                handle.write(S.envelope("#SQE-PACK-TEXTS v1", envelope_value))
            print("Traduction à coller en jeu : %s" % args.texts_envelope)
        print("%d texte(s) appliqué(s), %d refusé(s)" % (applied, len(problems)))
        return 1 if problems and not applied else 0
    else:
        print(check(pack))
    return 0


if __name__ == "__main__":
    sys.exit(main())
