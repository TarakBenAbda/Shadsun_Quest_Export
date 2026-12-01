#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/prepare_pack.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Prépare un pack natif pour l'import en jeu : validation, forme
#      canonique, bloc integrity (empreintes de topologie et de textes),
#      puis écriture dans un dossier de sortie (jamais par-dessus la source) :
#        <packId>-<revision>.sqe.json   pack canonique (JSON pur)
#        <packId>-<revision>.paste.txt  texte à coller (enveloppe complète)
#        <packId>-<revision>.part-NNN.txt + .parts.txt  fragments si trop gros
#        <packId>-<revision>.report.txt rapport
#      Flux : fichier → cet outil → copier le texte → Guides > Importer.
# EN : Prepares a pack for in-game import: validate, canonicalise, add
#      integrity hashes, write paste text and fragments.
# Usage : python3 tools/prepare_pack.py FICHIER --out DOSSIER [--fragment-size 200000] [--lang fr|en]
# =============================================================================
import argparse
import os
import sys

import sqe_pack as S


def prepare(pack, out_dir, fragment_size=200000, lang="fr", source_path=None):
    report = S.validate(pack)
    if not report.ok:
        return report, []
    pack = dict(pack)
    pack.pop("integrity", None)
    digest = S.hashes(pack)
    pack["integrity"] = {"topologyHash": digest["topology"], "textsHash": digest["texts"]}
    canonical = S.canonical(pack)
    os.makedirs(out_dir, exist_ok=True)
    base = os.path.join(out_dir, "%s-%s" % (pack["packId"], pack["revision"]))
    written = []

    def write(path, text):
        if source_path and os.path.abspath(path) == os.path.abspath(source_path):
            raise SystemExit("Refus : la source ne doit pas être écrasée / refusing to overwrite the source")
        with open(path, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(text)
        written.append(path)

    write(base + ".sqe.json", canonical)
    paste = "#SQE-GUIDE-PACK v1\n" + canonical + "\n#END"
    write(base + ".paste.txt", paste)
    if len(paste.encode("utf-8")) > fragment_size:
        parts = S.fragments(paste, fragment_size)
        for index, part in enumerate(parts, 1):
            write("%s.part-%03d.txt" % (base, index), part)
        write(base + ".parts.txt", "\n".join(parts))
    lines = [S.report_text(report, lang), "topologyHash " + digest["topology"], "textsHash " + digest["texts"],
             "contentHash " + digest["content"]]
    write(base + ".report.txt", "\n".join(lines) + "\n")
    return report, written


def main(argv=None):
    parser = argparse.ArgumentParser(description="Prépare un pack pour l'import en jeu / prepares a pack")
    parser.add_argument("file")
    parser.add_argument("--out", required=True)
    parser.add_argument("--fragment-size", type=int, default=200000)
    parser.add_argument("--lang", choices=["fr", "en"], default="fr")
    args = parser.parse_args(argv)
    try:
        with open(args.file, "rb") as handle:
            pack = S.read_pack_text(S.decode_bytes(handle.read()))
    except (OSError, S.PackError) as exc:
        print("Lecture impossible : %s" % exc)
        return 1
    report, written = prepare(pack, args.out, args.fragment_size, args.lang, args.file)
    print(S.report_text(report, args.lang))
    for path in written:
        print(("Écrit : " if args.lang == "fr" else "Written: ") + path)
    return 0 if report.ok else 1


if __name__ == "__main__":
    sys.exit(main())
