-- =============================================================================
-- Shadsun Quest Export — tests/lua_hash.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Imprime l'empreinte canonique et les empreintes de pack calculées par
--      le moteur Lua, pour comparer avec tools/sqe_pack.py (test_tools.py).
-- EN : Prints Lua canonical/pack hashes for the Python parity test.
-- Usage : lua5.1 lua_hash.lua FICHIER.json
-- =============================================================================
local HERE = arg[0]:match("^(.*[/\\])") or "./"
local base = HERE .. "../../ShadsunQuestExport/GuideEngine/"
local ns = {}
_G.GetLocale = function() return "frFR" end
for _, f in ipairs({"Json", "Sha256", "RegistryData", "Schema"}) do assert(loadfile(base .. f .. ".lua"))("x", ns) end
local handle = assert(io.open(arg[1], "rb"))
local text = handle:read("*a")
handle:close()
local pack, err = ns.Json.Decode(text)
if not pack then print("ERR " .. err.code .. " " .. err.path) return end
local report = ns.Schema.ValidatePack(pack)
local h = ns.Schema.Hashes(pack) or {}
local codes = {}
for _, e in ipairs(report.errors) do codes[#codes + 1] = e.code .. "@" .. e.path end
table.sort(codes)
print(ns.Sha256.Hex(ns.Json.Encode(pack)), h.topology, h.texts, report.ok and "ok" or "ko", table.concat(codes, ","))
