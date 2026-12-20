#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/gen_schemas.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Produit les schémas JSON publiés (draft 2020-12) et les tableaux du
#      registre (docs/REGISTRE-v1.md, docs/REGISTRY-v1.md) à partir de la
#      source unique schemas/registry-v1.json. Les opérations de patch sont
#      relues dans AI/Validator.lua pour rester identiques à l'add-on.
#      --check : échoue si un fichier publié n'est pas à jour.
# EN : Builds the published JSON schemas and registry tables from the single
#      source schemas/registry-v1.json; patch operations are read from
#      AI/Validator.lua. --check fails when a published file is stale.
# Usage : python3 tools/gen_schemas.py [--check]
# =============================================================================
import json
import os
import re
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
REG = json.load(open(os.path.join(ROOT, "schemas", "registry-v1.json"), encoding="utf-8"))
BASE = "https://github.com/TarakBenAbda/Shadsun_Quest_Export/schemas/"
ID = "^[A-Za-z0-9][A-Za-z0-9._-]*$"
LOCALE = "^[a-z]{2}[A-Z]{2}$"


def ref(name):
    return {"$ref": "#/$defs/" + name}


PARAM = {
    "string": {"type": "string"}, "textKey": ref("textKey"), "int": {"type": "integer"}, "number": {"type": "number"},
    "bool": {"type": "boolean"}, "mapId": ref("positiveId"), "questId": ref("positiveId"), "itemId": ref("positiveId"),
    "coords": ref("coords"), "coordsList": {"type": "array", "items": ref("coords")}, "npc": ref("npc"),
    "npcList": {"type": "array", "minItems": 1, "items": ref("npc")}, "condition": ref("condition"),
    "conditionList": {"type": "array", "items": ref("condition")}, "stringList": {"type": "array", "items": {"type": "string"}},
    "faction": {"enum": REG["factions"]}, "transportMode": {"enum": REG["transportModes"]}, "ref": ref("reference"),
    "object": {"type": "object"}, "completion": {"oneOf": [{"enum": REG["completionModes"]}, ref("condition")]},
}


def param(kind):
    return PARAM.get(kind, {})


def common_defs():
    coords_variants = []
    for kind, spec in REG["coordinateKinds"].items():
        props = {"kind": {"const": kind}}
        if spec.get("range"):
            lo, hi = spec["range"]
            props["x"] = {"type": "number", "minimum": lo, "maximum": hi}
            props["y"] = {"type": "number", "minimum": lo, "maximum": hi}
            props["mapId"] = ref("positiveId")
        coords_variants.append({"if": {"properties": {"kind": {"const": kind}}},
                                "then": {"required": ["kind"] + spec.get("requires", []), "properties": props}})
    conditions = []
    for op, spec in sorted(REG["conditions"].items()):
        props = {"op": {"const": op}}
        for name, kind in spec["params"].items():
            props[name] = param(kind)
        conditions.append({"if": {"properties": {"op": {"const": op}}, "required": ["op"]},
                           "then": {"required": ["op"] + spec["required"], "properties": props}})
    actions = []
    for name, spec in sorted(REG["actions"].items()):
        props = {"type": {"const": name}}
        for p, kind in spec["params"].items():
            props[p] = param(kind)
        actions.append({"if": {"properties": {"type": {"const": name}}, "required": ["type"]},
                        "then": {"required": ["id", "type"] + spec["required"], "properties": props}})
    action_common = {k: param(v) for k, v in REG["actionCommon"].items() if k not in ("id", "type")}
    return {
        "id": {"type": "string", "pattern": ID, "maxLength": 128},
        "positiveId": {"type": "integer", "minimum": 1},
        "locale": {"type": "string", "pattern": LOCALE},
        "textKey": {"type": "string", "minLength": 1},
        "coords": {"type": "object", "required": ["kind"],
                   "properties": {"kind": {"enum": list(REG["coordinateKinds"])}, "radius": {"type": "number", "exclusiveMinimum": 0},
                                  "radiusUnit": {"enum": REG["radiusUnits"]}, "verification": {"enum": REG["verification"]},
                                  "source": {"type": "string"}, "landmarkKey": ref("textKey"), "system": {"type": "string"},
                                  "unit": {"type": "string"}},
                   "allOf": coords_variants, "dependentRequired": {"radius": ["radiusUnit"]}},
        "npc": {"type": "object", "anyOf": [{"required": ["npcId"]}, {"required": ["nameKey"]}, {"required": ["names"]}],
                "properties": {"npcId": ref("positiveId"), "nameKey": ref("textKey"),
                               "names": {"type": "object", "propertyNames": {"pattern": LOCALE}, "additionalProperties": {"type": "string"}}}},
        "reference": {"oneOf": [{"type": "string", "description": "stepId ou label:nom"},
                                {"type": "object", "required": ["guideId"],
                                 "properties": {"packId": ref("id"), "guideId": ref("id"), "stepId": ref("id"), "label": {"type": "string"}}}]},
        "condition": {"type": "object", "required": ["op"], "properties": {"op": {"type": "string"}}, "allOf": conditions,
                      "description": "Condition ternaire (vrai, faux, inconnu). Un opérateur inconnu est conservé et évalué « inconnu »."},
        "action": {"type": "object", "required": ["id", "type"],
                   "properties": dict({"id": ref("id"), "type": {"type": "string"}}, **action_common), "allOf": actions,
                   "description": "Un type inconnu est conservé (avertissement) et bloque jusqu'à confirmation manuelle."},
        "step": {"type": "object", "required": ["id", "order", "actions"],
                 "properties": {"id": ref("id"), "order": {"type": "integer", "minimum": 1},
                                "actions": {"type": "array", "minItems": 1, "items": ref("action")},
                                "eligibility": ref("condition"),
                                "prerequisites": {"type": "array", "maxItems": REG["limits"]["maxPrerequisites"], "items": ref("reference")},
                                "labels": {"type": "array", "items": {"type": "string"}},
                                "parallel": {"type": "object", "required": ["kind"],
                                             "properties": {"kind": {"enum": REG["parallelKinds"]}, "group": {"type": "string"},
                                                            "until": ref("condition")}},
                                "optional": {"type": "boolean"},
                                "completion": {"type": "object", "required": ["op"],
                                               "properties": {"op": {"enum": ["all", "any", "condition"]},
                                                              "actionIds": {"type": "array", "items": ref("id")},
                                                              "condition": ref("condition")}},
                                "loop": {"type": "object", "required": ["backTo", "maxIterations"],
                                         "properties": {"backTo": ref("id"), "while": ref("condition"),
                                                        "maxIterations": {"type": "integer", "minimum": 1,
                                                                          "maximum": REG["limits"]["maxLoopIterations"]}}},
                                "textKey": ref("textKey"), "text": {"type": "string"},
                                "detailsKey": ref("textKey"), "details": {"type": "string",
                                                                          "description": "Description détaillée affichée sous l'étape (l'étape reste courte)."},
                                "zoneMapId": ref("positiveId"),
                                "level": ref("level"), "extensions": {"type": "object"}}},
        "level": {"type": "object", "properties": {"min": {"type": "integer", "minimum": 1, "maximum": 200},
                                                   "max": {"type": "integer", "minimum": 1, "maximum": 200},
                                                   "recommended": {"type": "integer", "minimum": 1, "maximum": 200}}},
    }


def pack_schema():
    defs = common_defs()
    defs["guide"] = {"type": "object", "required": ["guideId", "titleKey", "steps"],
                     "properties": {"guideId": ref("id"), "titleKey": ref("textKey"), "descriptionKey": ref("textKey"),
                                    "categories": {"type": "array", "items": {"type": "string"}},
                                    "tags": {"type": "array", "items": {"type": "string"}},
                                    "folder": {"type": "array", "items": {"type": "string"}},
                                    "factions": {"type": "array", "items": {"enum": REG["factions"]}},
                                    "classes": {"type": "array", "items": {"type": "string"}},
                                    "races": {"type": "array", "items": {"type": "string"}},
                                    "level": ref("level"), "eligibility": ref("condition"), "internal": {"type": "boolean"},
                                    "transitions": {"type": "array", "items": {"type": "object", "required": ["to"],
                                                    "properties": {"to": {"type": "object", "required": ["guideId"],
                                                                          "properties": {"packId": ref("id"), "guideId": ref("id"), "stepId": ref("id")}},
                                                                   "when": ref("condition"), "labelKey": ref("textKey")}}},
                                    "steps": {"type": "array", "minItems": 1, "items": ref("step")},
                                    "extensions": {"type": "object"}}}
    defs["transportLink"] = {"type": "object", "required": ["id", "fromMapId", "toMapId", "mode"],
                             "properties": {"id": {"type": "string"}, "fromMapId": ref("positiveId"), "toMapId": ref("positiveId"),
                                            "mode": {"enum": REG["transportModes"] + ["walk", "flight"]},
                                            "verification": {"enum": REG["verification"]}, "faction": {"enum": REG["factions"]},
                                            "durationSeconds": {"type": "integer", "minimum": 0}, "bidirectional": {"type": "boolean"},
                                            "source": {"type": "string"}},
                             "description": "Seules les liaisons « verified » servent au réalignement local."}
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema", "$id": BASE + "guide-pack-v1.schema.json",
        "title": "SQE Guide Pack v1", "description": "Contrat natif #SQE-GUIDE-PACK v1 (registre " + str(REG["registryVersion"]) + "). "
        "Les contrôles sémantiques (doublons, références, cycles, boucles bornées) sont décrits dans docs/CONTRAT-v1.md.",
        "type": "object", "required": ["schemaVersion", "packId", "revision", "game", "sourceLocale", "texts", "guides"],
        "properties": {
            "schemaVersion": {"const": 1}, "packId": ref("id"), "revision": {"type": "string", "minLength": 1, "maxLength": 64},
            "localizationRevision": {"type": "string"}, "game": {"type": "string", "description": "FOREVER attendu"},
            "sourceLocale": ref("locale"),
            "metadata": {"type": "object", "properties": {"title": {"type": "string"}, "author": {"type": "string"},
                                                          "rights": {"type": "string"}, "license": {"type": "string"},
                                                          "provenance": {"type": "string"}, "allowExport": {"type": "boolean"},
                                                          "testOnly": {"type": "boolean"}}},
            "texts": {"type": "object", "propertyNames": {"pattern": LOCALE},
                      "additionalProperties": {"type": "object", "additionalProperties": {"type": "string"}}},
            "guides": {"type": "array", "minItems": 1, "items": ref("guide")},
            "transport": {"type": "array", "items": ref("transportLink")},
            "integrity": {"type": "object", "description": "Empreintes SHA-256 de la forme canonique (topologie sans texts, "
                          "integrity ni localizationRevision ; textes). Vérifiées à l'import.",
                          "properties": {"topologyHash": {"type": "string", "pattern": "^[0-9a-f]{64}$"},
                                         "textsHash": {"type": "string", "pattern": "^[0-9a-f]{64}$"}}},
            "extensions": {"type": "object"}},
        "$defs": defs,
    }


def patch_ops():
    src = open(os.path.join(ROOT, "ShadsunQuestExport", "AI", "Validator.lua"), encoding="utf-8").read()
    block = re.search(r"local OPS = \{(.*?)\n\}", src, re.S).group(1)
    ops = {}
    for name, fields in re.findall(r"(\w+) = \{fields = \{(.*?)\}\}", block):
        ops[name] = {k.strip('[]"'): v for k, v in re.findall(r'(\[?"?\w+"?\]?) = "([\w?]+)"', fields)}
    return ops


FIELD = {"step": ref("id"), "string": {"type": "string", "minLength": 1}, "condition": {"$ref": "guide-pack-v1.schema.json#/$defs/condition"},
         "coords": {"$ref": "guide-pack-v1.schema.json#/$defs/coords"}, "newId": ref("id"),
         "steps": {"type": "array", "minItems": 1, "items": {"$ref": "guide-pack-v1.schema.json#/$defs/step"}},
         "stepSpec": {"$ref": "guide-pack-v1.schema.json#/$defs/step"}, "action": ref("id"),
         "actionSpec": {"$ref": "guide-pack-v1.schema.json#/$defs/action"}, "position": {"enum": ["before", "after"]},
         "onUnknown": {"enum": ["block", "warn", "manual"]}}


def patch_schema():
    variants = []
    for name, fields in sorted(patch_ops().items()):
        props = {"op": {"const": name}}
        required = ["op"]
        for field, kind in fields.items():
            props[field] = FIELD[kind.rstrip("?")]
            if not kind.endswith("?"):
                required.append(field)
        variants.append({"type": "object", "required": required, "properties": props, "additionalProperties": False})
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema", "$id": BASE + "guide-patch-v1.schema.json",
        "title": "SQE Guide Patch v1", "description": "Plan déclaratif #SQE-GUIDE-PATCH v1 : jamais du code. Tout champ ou toute "
        "opération inconnus sont refusés. La validation locale (références, dépendances, faction, empreinte) fait autorité.",
        "type": "object", "required": ["schemaVersion", "patchId", "base", "operations"], "additionalProperties": False,
        "patternProperties": {"^x-": {}},
        "properties": {"schemaVersion": {"const": 1}, "patchId": ref("id"),
                       "base": {"type": "object", "required": ["packId", "guideId", "revision"], "additionalProperties": False,
                                "properties": {"packId": ref("id"), "guideId": ref("id"), "revision": {"type": "string"},
                                               "contentHash": {"type": "string", "pattern": "^[0-9a-f]{64}$"},
                                               "snapshotId": {"type": "string"}, "stepId": ref("id")}},
                       "title": {"type": "string"}, "reason": {"type": "string"}, "author": {"type": "string"},
                       "createdAt": {"type": "string"}, "warnings": {"type": "array", "items": {"type": "string"}},
                       "sources": {"type": "array"}, "extensions": {"type": "object"},
                       "operations": {"type": "array", "minItems": 1, "maxItems": 200, "items": {"oneOf": variants}}},
        "$defs": {"id": {"type": "string", "pattern": ID, "maxLength": 128}},
    }


def nullable(schema):
    return {"oneOf": [schema, {"type": "null"}]}


def export_schema():
    step = {"type": "object", "required": ["id", "position", "actions"],
            "properties": {"id": {"type": "string"}, "position": {"type": "integer"}, "state": nullable({"enum": REG["stepStates"]}),
                           "reason": nullable({"type": "string"}), "actions": {"type": "array"}, "outsideWindow": {"type": "boolean"}}}
    return {
        "$schema": "https://json-schema.org/draft/2020-12/schema", "$id": BASE + "export-v2.schema.json",
        "title": "SQE Export v2", "description": "Export contextualisé #SQE-EXPORT v2. null = inconnu, [] = liste vide observée, "
        "false = observé faux ; chaque inconnue figure dans coverage.unknownFields.",
        "type": "object",
        "required": ["schemaVersion", "snapshotId", "capturedAt", "addonVersion", "game", "request", "character", "world", "quests",
                     "inventory", "guide", "context", "diagnostics", "preferences", "coverage"],
        "properties": {
            "schemaVersion": {"const": 2}, "snapshotId": {"type": "string"}, "capturedAt": nullable({"type": "string"}),
            "addonVersion": {"type": "string"}, "game": {"const": "FOREVER"}, "gameBuild": nullable({"type": "string"}),
            "clientLocale": nullable({"type": "string"}), "displayLocale": nullable({"type": "string"}),
            "request": {"type": "object", "required": ["type", "mode"],
                        "properties": {"type": {"enum": ["whereAmI", "resync", "optimize", "enrich", "chooseGuide", "explain", "createGuide"]},
                                       "mode": {"enum": ["quick", "extended", "full"]}, "question": nullable({"type": "string"})}},
            "character": {"type": "object"}, "world": {"type": "object"}, "quests": {"type": "object"}, "inventory": {"type": "object"},
            "guide": nullable({"type": "object", "required": ["kind"], "properties": {"kind": {"enum": ["pack", "personal"]}}}),
            "context": {"type": "object", "required": ["previousSteps", "upcomingSteps", "dependencyClosure"],
                        "properties": {"previousSteps": {"type": "array", "items": step}, "upcomingSteps": {"type": "array", "items": step},
                                       "dependencyClosure": {"type": "array"}, "parallelObjectives": {"type": "array"},
                                       "transitions": {"type": "array"}, "relatedGuides": {"type": "array"}}},
            "catalogue": nullable({"type": "array"}),
            "diagnostics": {"type": "array", "items": {"type": "object", "required": ["code", "verificationStatus"],
                                                        "properties": {"code": {"enum": ["wrong_hearth", "wrong_zone", "missing_quest",
                                                                                         "already_done", "level_mismatch", "unavailable_flight",
                                                                                         "unknown_data", "inapplicable", "missing_item",
                                                                                         "dependency_blocked"]},
                                                                       "verificationStatus": {"enum": ["verified", "unknown"]}}}},
            "preferences": {"type": "object"},
            "coverage": {"type": "object", "required": ["unknownFields"], "properties": {"unknownFields": {"type": "array", "items": {"type": "string"}}}},
            "outputContract": {"type": "object"}},
    }


def part_schema():
    return {"$schema": "https://json-schema.org/draft/2020-12/schema", "$id": BASE + "pack-part-v1.schema.json",
            "title": "SQE Pack Part v1", "description": "Fragment #SQE-PACK-PART v1 d'un texte plus long (pack, traduction). "
            "Ordre quelconque ; doublon identique toléré ; doublon divergent, empreinte fausse ou fragment manquant : rien n'est importé.",
            "type": "object", "required": ["tx", "part", "total", "sha256", "encoding", "data"],
            "properties": {"tx": {"type": "string", "pattern": ID}, "part": {"type": "integer", "minimum": 1},
                           "total": {"type": "integer", "minimum": 1}, "sha256": {"type": "string", "pattern": "^[0-9a-f]{64}$"},
                           "partSha256": {"type": "string", "pattern": "^[0-9a-f]{64}$"}, "encoding": {"const": "text"},
                           "data": {"type": "string", "maxLength": REG["limits"]["maxFragmentBytes"]}}}


def texts_schema():
    return {"$schema": "https://json-schema.org/draft/2020-12/schema", "$id": BASE + "pack-texts-v1.schema.json",
            "title": "SQE Pack Texts v1", "description": "Traduction #SQE-PACK-TEXTS v1 ajoutée à un pack importé, sans changer sa "
            "topologie, ses identifiants ni la progression. Refusée si topologyHash diffère.",
            "type": "object", "required": ["schemaVersion", "packId", "revision", "topologyHash", "locale", "texts"],
            "properties": {"schemaVersion": {"const": 1}, "packId": {"type": "string", "pattern": ID}, "revision": {"type": "string"},
                           "topologyHash": {"type": "string", "pattern": "^[0-9a-f]{64}$"}, "locale": {"type": "string", "pattern": LOCALE},
                           "localizationRevision": {"type": "string"},
                           "texts": {"type": "object", "additionalProperties": {"type": "string"}}}}


def registry_doc(lang):
    fr = lang == "fr"
    out = ["<!-- Généré par tools/gen_schemas.py depuis schemas/registry-v1.json : ne pas modifier à la main. -->",
           ("# Registre v1 (version %s)" if fr else "# Registry v1 (version %s)") % REG["registryVersion"], ""]
    out.append("## Actions" if fr else "## Actions")
    out.append("")
    out.append("| Type | Paramètres (obligatoires en gras) | Fin par défaut | Équivalent v1 |" if fr else
               "| Type | Parameters (required in bold) | Default completion | v1 equivalent |")
    out.append("|---|---|---|---|")
    for name, spec in sorted(REG["actions"].items()):
        params = ", ".join(("**%s**" % p if p in spec["required"] else p) + " (" + k + ")" for p, k in spec["params"].items()) or "—"
        out.append("| `%s` | %s | %s | %s |" % (name, params, spec["completion"], spec.get("v1", "—")))
    out += ["", "## Conditions", "",
            "| Opérateur | Paramètres (obligatoires en gras) |" if fr else "| Operator | Parameters (required in bold) |", "|---|---|"]
    for op, spec in sorted(REG["conditions"].items()):
        params = ", ".join(("**%s**" % p if p in spec["required"] else p) + " (" + k + ")" for p, k in spec["params"].items()) or "—"
        out.append("| `%s` | %s |" % (op, params))
    out += ["", "## Coordonnées" if fr else "## Coordinates", ""]
    for kind, spec in REG["coordinateKinds"].items():
        rng = ("%s à %s" if fr else "%s to %s") % tuple(spec["range"]) if spec.get("range") else "—"
        out.append("- `%s` : %s ; %s %s" % (kind, ", ".join(spec.get("requires", [])) or "—", "intervalle" if fr else "range", rng))
    out += ["", ("Unités de rayon : " if fr else "Radius units: ") + ", ".join(REG["radiusUnits"]),
            ("Vérification : " if fr else "Verification: ") + ", ".join(REG["verification"]),
            ("États d'étape : " if fr else "Step states: ") + ", ".join(REG["stepStates"]),
            ("Opérations de patch : " if fr else "Patch operations: ") + ", ".join(REG["patchOps"]), "",
            "## Limites" if fr else "## Limits", ""]
    for k, v in REG["limits"].items():
        out.append("- `%s` : %s" % (k, v))
    return "\n".join(out) + "\n"


def outputs():
    dump = lambda d: json.dumps(d, ensure_ascii=False, indent=1) + "\n"
    return {
        "schemas/guide-pack-v1.schema.json": dump(pack_schema()),
        "schemas/guide-patch-v1.schema.json": dump(patch_schema()),
        "schemas/export-v2.schema.json": dump(export_schema()),
        "schemas/pack-part-v1.schema.json": dump(part_schema()),
        "schemas/pack-texts-v1.schema.json": dump(texts_schema()),
        "docs/REGISTRE-v1.md": registry_doc("fr"),
        "docs/REGISTRY-v1.md": registry_doc("en"),
    }


def main():
    check = "--check" in sys.argv
    stale = []
    for rel, content in outputs().items():
        path = os.path.join(ROOT, rel)
        current = open(path, encoding="utf-8").read() if os.path.exists(path) else None
        if current != content:
            if check:
                stale.append(rel)
            else:
                os.makedirs(os.path.dirname(path), exist_ok=True)
                open(path, "w", encoding="utf-8").write(content)
                print("Écrit : " + rel)
    if check:
        for rel in stale:
            print("PAS À JOUR : " + rel)
        print("Résultat :", "schémas et registre publiés à jour." if not stale else "lancer python3 tools/gen_schemas.py.")
        return 1 if stale else 0
    return 0


if __name__ == "__main__":
    sys.exit(main())
