#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — src/tools/build_ai_files.py
# Auteur : Tarak Ben Abda – novembre 2026
# FR : Fabrique, à partir du skill Claude (IA/wow-forever-coach/SKILL.md) :
#        - IA/wow-forever-coach.skill : le skill empaqueté pour Claude (zip) ;
#        - IA/Consigne-IA-Shadsun-Quest-Export.md : la même consigne pour
#          n'importe quelle IA (sans l'en-tête propre aux skills).
#      Le SKILL.md est la source unique : on le modifie, puis on relance ce
#      script. « --check » échoue si les fichiers ne sont plus à jour (utilisé
#      par les tests sur GitHub). Les instructions ChatGPT
#      (IA/Instructions-ChatGPT-Shadsun-Quest-Export.txt) sont écrites à part :
#      un projet ChatGPT limite la longueur de ses instructions.
# EN : Builds the packaged Claude skill and the generic AI prompt from
#      IA/wow-forever-coach/SKILL.md (single source). "--check" fails when
#      they are out of date (used by the GitHub tests).
# Usage : python3 src/tools/build_ai_files.py [--check]
# =============================================================================
import io
import os
import sys
import zipfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IA = os.path.join(ROOT, "IA")
SKILL_DIR = "wow-forever-coach"
SKILL_MD = os.path.join(IA, SKILL_DIR, "SKILL.md")
SKILL_FILE = os.path.join(IA, SKILL_DIR + ".skill")
GENERIC_MD = os.path.join(IA, "Consigne-IA-Shadsun-Quest-Export.md")

GENERIC_HEADER = """<!--
Shadsun Quest Export — consigne pour toute IA / prompt for any AI
Auteur : Tarak Ben Abda – novembre 2026
Fichier généré à partir de IA/wow-forever-coach/SKILL.md (ne pas modifier à la main).
Generated from IA/wow-forever-coach/SKILL.md (do not edit by hand).
-->

> **Mode d'emploi.** Colle ce texte au début d'une conversation avec n'importe quelle IA
> (Gemini, Copilot, Mistral, une IA locale…), ou dans ses instructions personnalisées,
> puis colle l'export de l'add-on et pose ta question. Pour Claude, utilise plutôt le
> skill `wow-forever-coach.skill` ; pour un projet ChatGPT, le fichier
> `Instructions-ChatGPT-Shadsun-Quest-Export.txt`.
>
> **How to use.** Paste this text at the start of a conversation with any AI, or into its
> custom instructions, then paste the add-on export and ask your question. The AI answers
> in your language; the add-on reads routes in French (`#SQE-ITINERAIRE v1`) and English
> (`#SQE-ROUTE v1`).

"""


def read_skill():
    with open(SKILL_MD, encoding="utf-8") as handle:
        return handle.read()


def skill_body(text):
    """Texte du skill sans l'en-tête YAML. / Skill text without the YAML header."""
    if text.startswith("---"):
        end = text.find("\n---", 3)
        if end != -1:
            text = text[end + 4:]
    return text.lstrip("\n")


def skill_zip(text):
    """Zip reproductible : wow-forever-coach/SKILL.md, date fixe.
    Reproducible zip with a fixed timestamp."""
    buffer = io.BytesIO()
    with zipfile.ZipFile(buffer, "w", zipfile.ZIP_DEFLATED) as archive:
        info = zipfile.ZipInfo(SKILL_DIR + "/SKILL.md", date_time=(2026, 1, 1, 0, 0, 0))
        info.compress_type = zipfile.ZIP_DEFLATED
        info.external_attr = 0o644 << 16
        archive.writestr(info, text.encode("utf-8"))
    return buffer.getvalue()


def skill_in_zip(path):
    with zipfile.ZipFile(path) as archive:
        return archive.read(SKILL_DIR + "/SKILL.md").decode("utf-8")


def main():
    check = "--check" in sys.argv
    text = read_skill()
    generic = GENERIC_HEADER + skill_body(text)
    if check:
        problems = []
        if not os.path.exists(SKILL_FILE) or skill_in_zip(SKILL_FILE) != text:
            problems.append("IA/wow-forever-coach.skill")
        if not os.path.exists(GENERIC_MD) or open(GENERIC_MD, encoding="utf-8").read() != generic:
            problems.append("IA/Consigne-IA-Shadsun-Quest-Export.md")
        if problems:
            print("Pas à jour par rapport à SKILL.md : " + ", ".join(problems))
            print("Relancer : python3 src/tools/build_ai_files.py")
            return 1
        print("Résultat : fichiers pour les IA à jour (skill Claude et consigne générique).")
        return 0
    with open(SKILL_FILE, "wb") as handle:
        handle.write(skill_zip(text))
    with open(GENERIC_MD, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(generic)
    print("Écrits : IA/wow-forever-coach.skill, IA/Consigne-IA-Shadsun-Quest-Export.md")
    return 0


if __name__ == "__main__":
    sys.exit(main())
