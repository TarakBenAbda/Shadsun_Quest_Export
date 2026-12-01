-- =============================================================================
-- Shadsun Quest Export — AI/PatchParser.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Lecture d'un patch #SQE-GUIDE-PATCH v1 dans une réponse d'IA.
--      - La réponse peut commencer par une explication : seul le bloc entre
--        l'en-tête et #END (ou #FIN) est lu ; le texte autour est ignoré.
--      - JSON strict (clés en double, UTF-8, profondeur, taille bornées).
--      - Un patch est une donnée déclarative : rien n'est exécuté. Une
--        tentative de code (Lua, macro, commande, lien) est refusée.
-- EN : Reads a declarative patch block from an AI answer; strict JSON;
--      never executed; code attempts rejected.
-- =============================================================================

local _, addon = ...
local T = addon.T
local Json = addon.Json
local Parser = {}
addon.PatchParser = Parser

Parser.HEADER = "#SQE-GUIDE-PATCH v1"

-- Motifs de code refusés dans toute chaîne du patch.
-- Code patterns rejected in any patch string.
local CODE_PATTERNS = {
    "/run[%s%(]", "/script[%s%(]", "/console[%s]", "/dump[%s]", "loadstring", "RunScript", "RunMacro",
    "CreateFrame", "getglobal", "setglobal", "_G%s*%[", "function%s*%(", "<script", "|H[^|]*|h", "|K[^|]*|k",
    "require%s*%(", "dofile", "pcall%s*%(", "setmetatable", "os%.execute", "io%.open",
}
local CODE_KEYS = {lua = true, code = true, script = true, macro = true, command = true, exec = true, eval = true}

local function scan(value, path, found, depth)
    if #found > 0 or depth > 64 then return end
    if type(value) == "string" then
        for _, pattern in ipairs(CODE_PATTERNS) do
            if value:find(pattern) then
                found[#found + 1] = {path = path, code = "code_attempt",
                    message = T("Tentative de code refusée (%s) : un patch ne contient que des données.", (pattern:gsub("%%", "")))}
                return
            end
        end
    elseif type(value) == "table" and value ~= Json.null then
        for key, item in pairs(value) do
            local sub = type(key) == "number" and (path .. "[" .. (key - 1) .. "]") or (path .. "." .. tostring(key))
            if type(key) == "string" and CODE_KEYS[key:lower()] then
                found[#found + 1] = {path = sub, code = "code_attempt", message = T("Champ de code refusé : « %s ».", key)}
                return
            end
            scan(item, sub, found, depth + 1)
        end
    end
end
Parser.ScanCode = function(value) local found = {}; scan(value, "$", found, 0); return found[1] end

-- Repère le bloc patch dans un texte libre. / Finds the patch block.
function Parser.Extract(text)
    text = addon.Import.FromEditBox(text or "")
    local start
    if text:sub(1, #Parser.HEADER) == Parser.HEADER then start = 1
    else
        local at = text:find("\n" .. Parser.HEADER, 1, true)
        start = at and at + 1
    end
    if not start then
        local trimmed = text:match("^%s*(.-)%s*$")
        if trimmed:sub(1, 1) == "{" then return trimmed, false end
        return nil
    end
    return text:sub(start), start > 1
end

-- Texte → patch (table JSON) | nil, erreur {code, message, path}
function Parser.Parse(text)
    local block, preamble = Parser.Extract(text)
    if not block then
        return nil, {code = "no_patch", message = T("Aucun bloc #SQE-GUIDE-PATCH v1 trouvé dans le texte.")}
    end
    local items = addon.Import.ParseAll(block)
    local item = items[1]
    if not item then return nil, {code = "no_patch", message = T("Aucun bloc #SQE-GUIDE-PATCH v1 trouvé dans le texte.")} end
    -- Le texte après #END (suite de la réponse de l'IA) est un autre élément, ignoré.
    -- Text after #END (rest of the AI answer) is a separate item, ignored.
    if item.error then
        return nil, {code = item.error.code or "invalid_json", message = addon.Import.ErrorText(item.error), path = item.error.path}
    end
    if item.kind ~= "patch" then
        return nil, {code = "not_a_patch", message = T("Ce bloc n'est pas un patch (#SQE-GUIDE-PATCH v1 attendu).")}
    end
    local value = item.value
    local limit = addon.REGISTRY.limits.maxTransactionBytes
    if #(item.text or "") > limit then
        return nil, {code = "too_large", message = T("Patch trop volumineux (%d octets, limite %d).", #item.text, limit)}
    end
    local code = Parser.ScanCode(value)
    if code then return nil, code end
    return value, nil, {preamble = preamble, bytes = #(item.text or ""), text = item.text}
end
