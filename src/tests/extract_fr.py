# Relève les textes à traduire : T("...") + libellés passés par variable.
import re, glob, sys, json
root = sys.argv[1]
strings = []
def add(s):
    if s not in strings: strings.append(s)
for f in sorted(glob.glob(root + "/**/*.lua", recursive=True)):
    if "Locale/" in f: continue
    src = open(f, encoding="utf-8").read()
    for m in re.finditer(r'\bT\(\s*"((?:[^"\\]|\\.)*)"', src): add(m.group(1))
    for m in re.finditer(r'issue\(step,\s*"\w+",\s*"((?:[^"\\]|\\.)*)"', src): add(m.group(1))
    for m in re.finditer(r'RegisterTab\("\w+",\s*"([^"]+)"', src): add(m.group(1))
    for m in re.finditer(r'RegisterGuidesView\("\w+",\s*"([^"]+)"', src): add(m.group(1))
# Catégories, emplacements, stats, actions, groupes du diagnostic
src = open(root + "/QuestLog.lua", encoding="utf-8").read()
for m in re.finditer(r'\{"\w+", "([^"]+)", [^,]+, (?:true|false), "([^"]+)"\}', src): add(m.group(1)); add(m.group(2))
src = open(root + "/Equipment.lua", encoding="utf-8").read()
m = re.search(r'local slots = \{(.*?)\}', src, re.S)
for s in re.findall(r'"([^"]+)"', m.group(1)): add(s)
for s in re.findall(r'\{"([^"]+\(%\))"', src): add(s)
for s in re.findall(r'\{"(Agilité|Intelligence|Esprit|Armure)"', src): add(s)
add("Buffs actifs"); add("Effets négatifs")
src = open(root + "/Route/Parser.lua", encoding="utf-8").read()
m = re.search(r'R.actionLabels = \{(.*?)\}', src, re.S)
for s in re.findall(r'= "([^"]+)"', m.group(1)): add(s)
src = open(root + "/Diagnostics.lua", encoding="utf-8").read()
for s in re.findall(r'\{"([^"]+)", "C_|\{"([^"]+)", "Get', src):
    for x in s:
        if x: add(x)
src = open(root + "/Route/Tracker.lua", encoding="utf-8").read()
m = re.search(r'local navLabels = \{(.*?)\}', src, re.S)
for s in re.findall(r'= "([^"]+)"', m.group(1)): add(s)
add("Continent indéterminé")
# Moteur 2.0 : états des étapes, demandes et niveaux d'export IA
src = open(root + "/GuideEngine/Runtime.lua", encoding="utf-8").read()
m = re.search(r'local STATE_LABELS = \{(.*?)\}', src, re.S)
for s in re.findall(r'= "([^"]+)"', m.group(1)): add(s)
src = open(root + "/GuideEngine/Resync.lua", encoding="utf-8").read()
for name in ("Resync.GAP_LABELS", "local MODE_LABELS"):
    m = re.search(re.escape(name) + r' = \{(.*?)\}', src, re.S)
    for s in re.findall(r'= "([^"]+)"', m.group(1)): add(s)
src = open(root + "/AI/ContextBuilder.lua", encoding="utf-8").read()
for name in ("AI.REQUESTS", "AI.MODES"):
    m = re.search(re.escape(name) + r' = \{(.*?)\n\}', src, re.S) or re.search(re.escape(name) + r' = \{(.*?)\}\}', src, re.S)
    for s in re.findall(r'\{"\w+", "([^"]+)"\}', m.group(0)): add(s)
json.dump(strings, open(sys.argv[2], "w", encoding="utf-8"), ensure_ascii=False, indent=0)
print(len(strings))
