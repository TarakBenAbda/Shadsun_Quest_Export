-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Json.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : Lecteur JSON strict et écrivain canonique, sans aucune évaluation de
--      code. Refuse : clés dupliquées, UTF-8 invalide, caractères de contrôle
--      dans les chaînes, NaN/Infinity, virgules finales, profondeur excessive.
--      Les erreurs donnent le chemin JSON ($.guides[2].steps[5].id) et la
--      position. `null` est représenté par Json.null (distinct d'un champ
--      absent). Tableaux et objets sont marqués (Json.ARRAY / Json.OBJECT)
--      pour que l'écriture canonique distingue [] et {}.
--      Forme canonique (identique à tools/sqe_pack.py) : clés triées par
--      octets, aucun espace, UTF-8 brut, échappements \" \\ \b \f \n \r \t et
--      \u00xx pour les autres contrôles, entiers sans décimale, autres
--      nombres au format %.{p}g le plus court qui redonne la même valeur.
-- EN : Strict JSON reader and canonical writer; never evaluates code.
--      Canonical form matches tools/sqe_pack.py (byte-sorted keys, no
--      whitespace, raw UTF-8, shortest round-trip %g numbers).
-- =============================================================================

local _, addon = ...
local Json = {}
addon.Json = Json

local byte, sub, find, char, format = string.byte, string.sub, string.find, string.char, string.format
local concat, floor = table.concat, math.floor

Json.null = setmetatable({}, {__tostring = function() return "null" end})
Json.ARRAY = {__jsontype = "array"}
Json.OBJECT = {__jsontype = "object"}

Json.LIMITS = {maxDepth = 64, maxString = 65536, maxBytes = 33554432}

function Json.IsArray(value)
    if type(value) ~= "table" then return false end
    local mt = getmetatable(value)
    if mt == Json.ARRAY then return true end
    if mt == Json.OBJECT then return false end
    local count = 0
    for key in pairs(value) do
        if type(key) ~= "number" then return false end
        count = count + 1
    end
    return count > 0 and count == #value
end

function Json.NewArray(t) return setmetatable(t or {}, Json.ARRAY) end
function Json.NewObject(t) return setmetatable(t or {}, Json.OBJECT) end

-- -----------------------------------------------------------------------------
-- UTF-8 : validation stricte (pas de surlongueur, pas de demi-paire).
-- Strict UTF-8 validation (no overlong forms, no surrogates).
-- -----------------------------------------------------------------------------
function Json.ValidUTF8(text)
    local position, length = 1, #text
    while true do
        local start = find(text, "[\128-\255]", position)
        if not start then return true end
        local c = byte(text, start)
        local need, low, high
        if c >= 0xC2 and c <= 0xDF then need = 1
        elseif c >= 0xE0 and c <= 0xEF then need = 2
        elseif c >= 0xF0 and c <= 0xF4 then need = 3
        else return false, start end
        if start + need > length then return false, start end
        local c2 = byte(text, start + 1)
        low, high = 0x80, 0xBF
        if c == 0xE0 then low = 0xA0 elseif c == 0xED then high = 0x9F
        elseif c == 0xF0 then low = 0x90 elseif c == 0xF4 then high = 0x8F end
        if c2 < low or c2 > high then return false, start end
        for index = 2, need do
            local cn = byte(text, start + index)
            if cn < 0x80 or cn > 0xBF then return false, start end
        end
        position = start + need + 1
    end
end

local function utf8char(code)
    if code < 0x80 then return char(code) end
    if code < 0x800 then return char(0xC0 + floor(code / 64), 0x80 + code % 64) end
    if code < 0x10000 then
        return char(0xE0 + floor(code / 4096), 0x80 + floor(code / 64) % 64, 0x80 + code % 64)
    end
    return char(0xF0 + floor(code / 262144), 0x80 + floor(code / 4096) % 64, 0x80 + floor(code / 64) % 64, 0x80 + code % 64)
end
Json.utf8char = utf8char

-- -----------------------------------------------------------------------------
-- Lecture / decoding
-- -----------------------------------------------------------------------------
local Decoder = {}
Decoder.__index = Decoder

local function pathString(stack)
    local parts = {"$"}
    for _, key in ipairs(stack) do
        if type(key) == "number" then parts[#parts + 1] = "[" .. (key - 1) .. "]"
        else parts[#parts + 1] = "." .. tostring(key) end
    end
    return concat(parts)
end
Json.PathString = pathString

function Decoder:fail(code, message)
    error({json = true, code = code, message = message, position = self.pos, path = pathString(self.stack)}, 0)
end

function Decoder:skip()
    local _, finish = find(self.s, "^[ \t\r\n]*", self.pos)
    self.pos = finish + 1
end

function Decoder:tick()
    self.count = self.count + 1
    if self.yield and self.count % 2000 == 0 and coroutine.running() then coroutine.yield() end
end

local escapes = {["\""] = "\"", ["\\"] = "\\", ["/"] = "/", b = "\b", f = "\f", n = "\n", r = "\r", t = "\t"}

function Decoder:string()
    local s, pos = self.s, self.pos + 1
    local parts, start = {}, pos
    while true do
        local at = find(s, "[%z\1-\31\\\"]", pos)
        if not at then self.pos = #s + 1; self:fail("unterminated_string", "chaîne non terminée") end
        local c = sub(s, at, at)
        if c == "\"" then
            parts[#parts + 1] = sub(s, start, at - 1)
            self.pos = at + 1
            local value = concat(parts)
            if #value > self.limits.maxString then self:fail("string_too_long", "chaîne trop longue") end
            return value
        elseif c == "\\" then
            parts[#parts + 1] = sub(s, start, at - 1)
            local e = sub(s, at + 1, at + 1)
            if escapes[e] then
                parts[#parts + 1] = escapes[e]
                pos = at + 2
            elseif e == "u" then
                local hex = sub(s, at + 2, at + 5)
                if not find(hex, "^%x%x%x%x$") then self.pos = at; self:fail("bad_escape", "échappement \\u invalide") end
                local code = tonumber(hex, 16)
                pos = at + 6
                if code >= 0xD800 and code <= 0xDBFF then
                    local low = sub(s, pos, pos + 5)
                    if not find(low, "^\\u[dD][c-fC-F]%x%x$") then self.pos = at; self:fail("lone_surrogate", "demi-paire UTF-16 isolée") end
                    code = 0x10000 + (code - 0xD800) * 1024 + (tonumber(sub(low, 3), 16) - 0xDC00)
                    pos = pos + 6
                elseif code >= 0xDC00 and code <= 0xDFFF then
                    self.pos = at; self:fail("lone_surrogate", "demi-paire UTF-16 isolée")
                end
                parts[#parts + 1] = utf8char(code)
            else
                self.pos = at; self:fail("bad_escape", "échappement invalide")
            end
            start = pos
        else
            self.pos = at
            self:fail("control_character", "caractère de contrôle dans une chaîne")
        end
    end
end

function Decoder:number()
    local s, pos = self.s, self.pos
    local _, finish = find(s, "^-?", pos)
    local p = finish + 1
    local digits, digitsEnd = find(s, "^0", p)
    if not digits then digits, digitsEnd = find(s, "^[1-9]%d*", p) end
    if not digits then self:fail("bad_number", "nombre invalide") end
    p = digitsEnd + 1
    local fracStart, fracEnd = find(s, "^%.%d+", p)
    if find(s, "^%.", p) and not fracStart then self:fail("bad_number", "nombre invalide") end
    if fracStart then p = fracEnd + 1 end
    local expStart, expEnd = find(s, "^[eE][-+]?%d+", p)
    if find(s, "^[eE]", p) and not expStart then self:fail("bad_number", "nombre invalide") end
    if expStart then p = expEnd + 1 end
    local text = sub(s, pos, p - 1)
    local value = tonumber(text)
    if not value or value ~= value or value == math.huge or value == -math.huge then self:fail("bad_number", "nombre invalide") end
    self.pos = p
    return value
end

function Decoder:value(depth)
    if depth > self.limits.maxDepth then self:fail("too_deep", "profondeur maximale dépassée") end
    self:skip()
    self:tick()
    local s, pos = self.s, self.pos
    local c = sub(s, pos, pos)
    if c == "{" then
        local object = setmetatable({}, Json.OBJECT)
        self.pos = pos + 1
        self:skip()
        if sub(s, self.pos, self.pos) == "}" then self.pos = self.pos + 1; return object end
        while true do
            self:skip()
            if sub(s, self.pos, self.pos) ~= "\"" then self:fail("expected_key", "clé attendue") end
            local key = self:string()
            if object[key] ~= nil then
                self.stack[#self.stack + 1] = key
                self:fail("duplicate_key", "clé dupliquée")
            end
            self:skip()
            if sub(s, self.pos, self.pos) ~= ":" then self:fail("expected_colon", "« : » attendu") end
            self.pos = self.pos + 1
            self.stack[#self.stack + 1] = key
            object[key] = self:value(depth + 1)
            self.stack[#self.stack] = nil
            self:skip()
            local d = sub(s, self.pos, self.pos)
            self.pos = self.pos + 1
            if d == "}" then return object end
            if d ~= "," then self.pos = self.pos - 1; self:fail("expected_comma", "« , » ou « } » attendu") end
        end
    elseif c == "[" then
        local array = setmetatable({}, Json.ARRAY)
        self.pos = pos + 1
        self:skip()
        if sub(s, self.pos, self.pos) == "]" then self.pos = self.pos + 1; return array end
        local index = 0
        while true do
            index = index + 1
            self.stack[#self.stack + 1] = index
            array[index] = self:value(depth + 1)
            self.stack[#self.stack] = nil
            self:skip()
            local d = sub(s, self.pos, self.pos)
            self.pos = self.pos + 1
            if d == "]" then return array end
            if d ~= "," then self.pos = self.pos - 1; self:fail("expected_comma", "« , » ou « ] » attendu") end
        end
    elseif c == "\"" then
        return self:string()
    elseif c == "-" or find(c, "^%d$") then
        return self:number()
    elseif sub(s, pos, pos + 3) == "true" then self.pos = pos + 4; return true
    elseif sub(s, pos, pos + 4) == "false" then self.pos = pos + 5; return false
    elseif sub(s, pos, pos + 3) == "null" then self.pos = pos + 4; return Json.null
    elseif c == "" then self:fail("unexpected_end", "fin du texte inattendue")
    end
    self:fail("unexpected_character", "caractère inattendu")
end

-- Json.Decode(text, opts) → valeur, positionDeFin | nil, erreur
-- opts.partial : autorise du texte après la valeur (renvoie sa position).
-- opts.yield   : rend la main (coroutine) régulièrement.
function Json.Decode(text, opts)
    opts = opts or {}
    if type(text) ~= "string" then
        return nil, {code = "not_text", message = "texte attendu", path = "$", position = 0}
    end
    local limits = opts.limits or Json.LIMITS
    if #text > (limits.maxBytes or Json.LIMITS.maxBytes) then
        return nil, {code = "too_large", message = "texte trop volumineux pour une transaction", path = "$", position = 0}
    end
    local start = opts.start or 1
    if start == 1 and sub(text, 1, 3) == "\239\187\191" then start = 4 end -- BOM
    local ok, bad = Json.ValidUTF8(text)
    if not ok then
        return nil, {code = "invalid_utf8", message = "UTF-8 invalide", path = "$", position = bad}
    end
    local decoder = setmetatable({s = text, pos = start, stack = {}, count = 0, yield = opts.yield,
        limits = {maxDepth = limits.maxDepth or 64, maxString = limits.maxString or 65536}}, Decoder)
    local function body()
        local value = decoder:value(1)
        decoder:skip()
        if not opts.partial and decoder.pos <= #text then decoder:fail("trailing_data", "texte en trop après le JSON") end
        return value
    end
    local success, result
    if opts.yield and coroutine.running() then
        -- Lua 5.1 ne peut pas rendre la main à travers pcall : le décodage
        -- tourne dans sa propre coroutine (une erreur y est capturée comme
        -- par pcall) et chaque pause est relayée à la coroutine appelante.
        -- Lua 5.1 cannot yield across pcall: decoding runs in its own
        -- coroutine and each pause is relayed to the calling coroutine.
        local co = coroutine.create(body)
        success, result = coroutine.resume(co)
        while success and coroutine.status(co) ~= "dead" do
            coroutine.yield()
            success, result = coroutine.resume(co)
        end
    else
        success, result = pcall(body)
    end
    if success then return result, decoder.pos end
    if type(result) == "table" and result.json then return nil, result end
    return nil, {code = "internal", message = tostring(result), path = pathString(decoder.stack), position = decoder.pos}
end

-- -----------------------------------------------------------------------------
-- Écriture canonique / canonical encoding
-- -----------------------------------------------------------------------------
-- Comparaison par octets, indépendante de la langue du système.
-- Byte-wise comparison, independent of the system locale.
local function byteLess(a, b)
    local la, lb = #a, #b
    for index = 1, math.min(la, lb) do
        local x, y = byte(a, index), byte(b, index)
        if x ~= y then return x < y end
    end
    return la < lb
end
Json.ByteLess = byteLess

local escapeMap = {["\""] = "\\\"", ["\\"] = "\\\\", ["\b"] = "\\b", ["\f"] = "\\f",
    ["\n"] = "\\n", ["\r"] = "\\r", ["\t"] = "\\t"}
for code = 0, 31 do
    local c = char(code)
    if not escapeMap[c] then escapeMap[c] = format("\\u%04x", code) end
end

local function encodeString(value)
    return "\"" .. value:gsub("[%z\1-\31\\\"]", escapeMap) .. "\""
end
Json.EncodeString = encodeString

function Json.FormatNumber(value)
    if value ~= value or value == math.huge or value == -math.huge then error("nombre non représentable", 0) end
    if value == floor(value) and value > -9007199254740992 and value < 9007199254740992 then
        return format("%d", value)
    end
    for precision = 1, 17 do
        local text = format("%." .. precision .. "g", value)
        if tonumber(text) == value then return text end
    end
    return format("%.17g", value)
end

local encodeYield -- nombre d'éléments entre deux pauses / items between pauses
local encodeCount = 0
local function encode(value, out, depth)
    if depth > 200 then error("structure trop profonde", 0) end
    if encodeYield then
        encodeCount = encodeCount + 1
        if encodeCount % encodeYield == 0 then coroutine.yield() end
    end
    local kind = type(value)
    if value == Json.null or value == nil then out[#out + 1] = "null"
    elseif kind == "boolean" then out[#out + 1] = value and "true" or "false"
    elseif kind == "number" then out[#out + 1] = Json.FormatNumber(value)
    elseif kind == "string" then out[#out + 1] = encodeString(value)
    elseif kind == "table" then
        if Json.IsArray(value) then
            out[#out + 1] = "["
            for index = 1, #value do
                if index > 1 then out[#out + 1] = "," end
                encode(value[index], out, depth + 1)
            end
            out[#out + 1] = "]"
        else
            local keys = {}
            for key in pairs(value) do
                if type(key) ~= "string" then error("clé non textuelle", 0) end
                keys[#keys + 1] = key
            end
            table.sort(keys, byteLess)
            out[#out + 1] = "{"
            for index, key in ipairs(keys) do
                if index > 1 then out[#out + 1] = "," end
                out[#out + 1] = encodeString(key)
                out[#out + 1] = ":"
                encode(value[key], out, depth + 1)
            end
            out[#out + 1] = "}"
        end
    else
        error("type non représentable : " .. kind, 0)
    end
end

-- Json.Encode(value, omit) : texte canonique. omit = {clé = true} retire des
-- clés du niveau supérieur (empreintes). / omit drops top-level keys.
-- yieldEvery : rend la main tous les N éléments (dans une coroutine), comme
-- Json.Decode. / yieldEvery: pauses every N items inside a coroutine.
function Json.Encode(value, omit, yieldEvery)
    if omit and type(value) == "table" and not Json.IsArray(value) then
        local copy = setmetatable({}, Json.OBJECT)
        for key, item in pairs(value) do
            if not omit[key] then copy[key] = item end
        end
        value = copy
    end
    local out = {}
    local ok, err
    if yieldEvery and coroutine.running() then
        local co = coroutine.create(function()
            encodeYield, encodeCount = yieldEvery, 0
            encode(value, out, 1)
        end)
        ok, err = coroutine.resume(co)
        while ok and coroutine.status(co) ~= "dead" do
            encodeYield = nil
            coroutine.yield()
            encodeYield = yieldEvery
            ok, err = coroutine.resume(co)
        end
        encodeYield = nil
    else
        local saved = encodeYield
        encodeYield = nil
        ok, err = pcall(encode, value, out, 1)
        encodeYield = saved
    end
    if not ok then return nil, err end
    return concat(out)
end

-- Copie profonde en conservant les marqueurs. / Deep copy keeping markers.
function Json.Copy(value)
    if type(value) ~= "table" or value == Json.null then return value end
    local copy = setmetatable({}, getmetatable(value))
    for key, item in pairs(value) do copy[key] = Json.Copy(item) end
    return copy
end
