# =============================================================================
# Shadsun Quest Export — tests/check_traductions.py
# Auteur : Tarak Ben Abda – novembre 2026
# FR : Chaque texte affiché (T("…"), libellés, avertissements) doit avoir sa
#      traduction anglaise dans Locale/enUS.lua, avec les mêmes %s / %d.
# EN : Every displayed text must have an English translation with the same
#      format specifiers.
# Usage : python3 check_traductions.py <dossier ShadsunQuestExport>
# =============================================================================
import json, re, subprocess, sys, os
root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "ShadsunQuestExport")
here = os.path.dirname(os.path.abspath(__file__))
subprocess.run([sys.executable, os.path.join(here, "extract_fr.py"), root, "/tmp/sqe_fr.json"], check=True, capture_output=True)
fr = json.load(open("/tmp/sqe_fr.json", encoding="utf-8"))
en_src = open(os.path.join(root, "Locale", "enUS.lua"), encoding="utf-8").read()
def unq(s): return s.replace('\\"', '"').replace('\\\\', '\\')
en = {unq(k): unq(v) for k, v in re.findall(r'EN\["((?:[^"\\]|\\.)*)"\] = "((?:[^"\\]|\\.)*)"', en_src)}
fmt = lambda s: re.findall(r'%[\d\.]*[dsf]', s)
missing = [s for s in fr if s not in en]
bad = [s for s in fr if s in en and fmt(s) != fmt(en[s])]
print(f"Textes relevés : {len(fr)} | traduits : {len(fr) - len(missing)}")
for s in missing: print("SANS TRADUCTION :", s)
for s in bad: print("PARAMÈTRES DIFFÉRENTS :", s)
print("Résultat :", "toutes les traductions sont présentes et cohérentes." if not missing and not bad else "à corriger.")
sys.exit(1 if missing or bad else 0)
