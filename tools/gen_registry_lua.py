#!/usr/bin/env python3
# =============================================================================
# Shadsun Quest Export — tools/gen_registry_lua.py
# Created by Tarak Ben Abda – décembre 2026
# FR : Recopie schemas/registry-v1.json dans GuideEngine/RegistryData.lua (table
#      Lua), pour que le moteur et les outils Python partagent exactement le
#      même registre. « --check » échoue si les deux ne correspondent plus.
# EN : Copies schemas/registry-v1.json into GuideEngine/RegistryData.lua.
# Usage : python3 tools/gen_registry_lua.py [--check]
# =============================================================================
import json
import os
import sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
SOURCE = os.path.join(ROOT, "schemas", "registry-v1.json")
TARGET = os.path.join(ROOT, "ShadsunQuestExport", "GuideEngine", "RegistryData.lua")

HEADER = """-- =============================================================================
-- Shadsun Quest Export — GuideEngine/RegistryData.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Registre sémantique du contrat #SQE-GUIDE-PACK v1. FICHIER GÉNÉRÉ
--      depuis schemas/registry-v1.json par tools/gen_registry_lua.py : ne pas
--      le modifier à la main (les tests vérifient qu'il est identique).
-- EN : Semantic registry of the pack contract. GENERATED from
--      schemas/registry-v1.json; do not edit by hand.
-- =============================================================================

local _, addon = ...
local A = function(t) return setmetatable(t, addon.Json.ARRAY) end
local O = function(t) return setmetatable(t, addon.Json.OBJECT) end

addon.REGISTRY = """


def lua_string(text):
    out = ['"']
    for ch in text:
        code = ord(ch)
        if ch == '"':
            out.append('\\"')
        elif ch == "\\":
            out.append("\\\\")
        elif ch == "\n":
            out.append("\\n")
        elif code < 32:
            out.append("\\%03d" % code)
        else:
            out.append(ch)
    out.append('"')
    return "".join(out)


def lua_value(value, indent):
    pad = "    " * indent
    if isinstance(value, bool):
        return "true" if value else "false"
    if value is None:
        return "addon.Json.null"
    if isinstance(value, (int, float)):
        return repr(value)
    if isinstance(value, str):
        return lua_string(value)
    if isinstance(value, list):
        if not value:
            return "A{}"
        if all(not isinstance(v, (dict, list)) for v in value):
            return "A{" + ", ".join(lua_value(v, indent + 1) for v in value) + "}"
        inner = ",\n".join(pad + "    " + lua_value(v, indent + 1) for v in value)
        return "A{\n" + inner + ",\n" + pad + "}"
    if isinstance(value, dict):
        if not value:
            return "O{}"
        parts = []
        for key in sorted(value):
            name = key if key.isidentifier() and key not in ("true", "false", "not", "and", "or", "nil") else "[" + lua_string(key) + "]"
            parts.append(pad + "    " + name + " = " + lua_value(value[key], indent + 1))
        return "O{\n" + ",\n".join(parts) + ",\n" + pad + "}"
    raise TypeError(type(value))


def render():
    with open(SOURCE, encoding="utf-8") as handle:
        registry = json.load(handle)
    return HEADER + lua_value(registry, 0) + "\n"


def main():
    text = render()
    if "--check" in sys.argv:
        current = open(TARGET, encoding="utf-8").read() if os.path.exists(TARGET) else ""
        if current != text:
            print("GuideEngine/RegistryData.lua n'est pas à jour : relancer tools/gen_registry_lua.py")
            return 1
        print("Résultat : registre Lua identique à schemas/registry-v1.json.")
        return 0
    with open(TARGET, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)
    print("Écrit : " + os.path.relpath(TARGET, ROOT))
    return 0


if __name__ == "__main__":
    sys.exit(main())
