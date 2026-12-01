#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/check_zip.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Contrôle du zip installable : moteur seul. Refuse les packs, fixtures,
#      fichiers préparés (.sqe.json, .paste.txt, .part-NNN.txt), tests,
#      outils hors jeu, clés et secrets ; vérifie que chaque fichier du .toc
#      est présent et que la bibliothèque n'embarque aucun guide.
# EN : Installable zip check: engine only; no packs, fixtures, prepared
#      files, tests, offline tools, keys or secrets; every .toc file present.
# Usage : python3 tools/check_zip.py <zip>
# =============================================================================
import re
import sys
import zipfile

FORBIDDEN_NAMES = [
    (re.compile(r"\.sqe\.json$", re.I), "pack préparé"),
    (re.compile(r"\.paste\.txt$", re.I), "pack à coller"),
    (re.compile(r"\.part-\d+\.txt$", re.I), "fragment de pack"),
    (re.compile(r"(^|/)fixtures?/", re.I), "fixtures de test"),
    (re.compile(r"(^|/)tests?/", re.I), "tests"),
    (re.compile(r"(^|/)tools/", re.I), "outils hors jeu"),
    (re.compile(r"\.(py|sh|key|pem|p12|pfx|env)$", re.I), "script ou clé"),
    (re.compile(r"(^|/)demo_pack", re.I), "pack de démonstration"),
]
SECRET_PATTERNS = [
    (re.compile(rb"-----BEGIN [A-Z ]*PRIVATE KEY-----"), "clé privée"),
    (re.compile(rb"\"(passphrase|password|secretKey|apiKey)\"\s*:", re.I), "secret en clair"),
    (re.compile(rb"#SQE-GUIDE-PACK v1"), "pack embarqué"),
    (re.compile(rb"\"schemaVersion\"\s*:\s*1\s*,\s*\"packId\""), "pack embarqué"),
]


def main(path):
    problems = []
    with zipfile.ZipFile(path) as archive:
        names = archive.namelist()
        roots = {name.split("/")[0] for name in names if name.strip("/")}
        if roots != {"ShadsunQuestExport"}:
            problems.append(f"dossier racine inattendu : {sorted(roots)}")
        for name in names:
            for pattern, label in FORBIDDEN_NAMES:
                if pattern.search(name):
                    problems.append(f"{label} : {name}")
            if name.endswith((".lua", ".toc", ".xml", ".md", ".txt", ".json")):
                data = archive.read(name)
                for pattern, label in SECRET_PATTERNS:
                    # Les en-têtes cités comme texte dans le code ou l'aide sont permis ;
                    # un pack embarqué serait un fichier de données.
                    if label == "pack embarqué" and name.endswith((".lua", ".md", ".txt")):
                        continue
                    if pattern.search(data):
                        problems.append(f"{label} : {name}")
        toc = archive.read("ShadsunQuestExport/ShadsunQuestExport.toc").decode("utf-8")
        for line in toc.splitlines():
            line = line.strip()
            if line and not line.startswith("#"):
                wanted = "ShadsunQuestExport/" + line.replace("\\", "/")
                if wanted not in names:
                    problems.append(f"fichier du .toc absent : {line}")
        lua = b"\n".join(archive.read(n) for n in names if n.endswith(".lua"))
        # Aucun guide dans la bibliothèque par défaut. / No default guide.
        if re.search(rb"packs\s*=\s*\{\s*\[", lua):
            problems.append("bibliothèque pré-remplie dans le code")
    print(f"Zip : {path} ({len(names)} entrées)")
    for problem in problems:
        print("PROBLÈME :", problem)
    print("Résultat :", "moteur seul, aucun pack, aucune fixture, aucun secret." if not problems else "à corriger.")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
