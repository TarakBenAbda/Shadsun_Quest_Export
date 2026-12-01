#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/validate_pack.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Valide un pack natif (#SQE-GUIDE-PACK v1, avec ou sans enveloppe) et
#      affiche le rapport (erreurs par chemin JSON, avertissements, statut des
#      guides, couverture des textes, empreintes). Code de sortie 1 si invalide.
#      Une validation réussie ne prouve pas qu'un parcours a été vérifié en jeu.
# EN : Validates a native pack and prints the report; exit code 1 if invalid.
# Usage : python3 tools/validate_pack.py FICHIER [--lang fr|en] [--json]
# =============================================================================
import argparse
import json
import sys

import sqe_pack as S


def main(argv=None):
    parser = argparse.ArgumentParser(description="Valide un pack Shadsun Quest Export / validates a pack")
    parser.add_argument("file")
    parser.add_argument("--lang", choices=["fr", "en"], default="fr")
    parser.add_argument("--json", action="store_true", help="rapport JSON / JSON report")
    args = parser.parse_args(argv)
    try:
        with open(args.file, "rb") as handle:
            text = S.decode_bytes(handle.read())
        pack = S.read_pack_text(text)
    except (OSError, S.PackError) as exc:
        print(("Lecture impossible : %s" if args.lang == "fr" else "Cannot read: %s") % exc)
        return 1
    report = S.validate(pack)
    digest = None
    if report.ok:
        digest = S.hashes(pack)
        S.check_integrity(pack, digest, report)
    if args.json:
        out = report.as_dict()
        out["hashes"] = digest
        print(json.dumps(out, ensure_ascii=False, indent=1))
    else:
        print("Pack : %s · révision %s" % (pack.get("packId"), pack.get("revision")) if args.lang == "fr"
              else "Pack: %s · revision %s" % (pack.get("packId"), pack.get("revision")))
        print(S.report_text(report, args.lang))
        if digest:
            print("topologyHash %s\ntextsHash    %s" % (digest["topology"], digest["texts"]))
    return 0 if report.ok else 1


if __name__ == "__main__":
    sys.exit(main())
