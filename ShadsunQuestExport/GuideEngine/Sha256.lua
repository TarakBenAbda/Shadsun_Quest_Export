-- =============================================================================
-- Shadsun Quest Export — GuideEngine/Sha256.lua
-- Created by Tarak Ben Abda – décembre 2026
-- FR : SHA-256 (FIPS 180-4) en Lua 5.1, pour les empreintes de packs et de
--      fragments. Utilise la bibliothèque `bit` du client quand elle est
--      complète (résultats normalisés sur 32 bits non signés), sinon un repli
--      arithmétique plus lent. Calcul découpable : Sha256.New() / :Update()
--      / :Final() rendent la main entre deux morceaux. Une empreinte prouve
--      l'intégrité, pas l'authenticité.
-- EN : SHA-256 in Lua 5.1 for pack and fragment fingerprints. Uses the
--      client's `bit` library when complete, else an arithmetic fallback.
--      Integrity only, not authenticity.
-- =============================================================================

local _, addon = ...
local Sha = {}
addon.Sha256 = Sha

local byte, format, floor, concat = string.byte, string.format, math.floor, table.concat
local MOD = 4294967296

local band, bxor, bnot, rshift, lshift
local native = rawget(_G, "bit")
if type(native) == "table" and type(native.band) == "function" and type(native.bxor) == "function"
    and type(native.bnot) == "function" and type(native.rshift) == "function" and type(native.lshift) == "function"
    and native.bxor(0xF0F0F0F0, 0x0F0F0F0F) % MOD == 0xFFFFFFFF then
    band = function(a, b) return native.band(a, b) % MOD end
    bxor = function(a, b) return native.bxor(a, b) % MOD end
    bnot = function(a) return native.bnot(a) % MOD end
    rshift = function(a, n) return native.rshift(a, n) % MOD end
    lshift = function(a, n) return native.lshift(a, n) % MOD end
    Sha.backend = "bit"
else
    -- Repli arithmétique par quartets. / Nibble-wise arithmetic fallback.
    local XOR, AND = {}, {}
    for a = 0, 15 do
        XOR[a], AND[a] = {}, {}
        for b = 0, 15 do
            local x, y, r1, r2, p = a, b, 0, 0, 1
            for _ = 1, 4 do
                local abit, bbit = x % 2, y % 2
                if abit ~= bbit then r1 = r1 + p end
                if abit == 1 and bbit == 1 then r2 = r2 + p end
                x, y, p = floor(x / 2), floor(y / 2), p * 2
            end
            XOR[a][b], AND[a][b] = r1, r2
        end
    end
    local function op(t, a, b)
        local result, p = 0, 1
        for _ = 1, 8 do
            result = result + t[a % 16][b % 16] * p
            a, b, p = floor(a / 16), floor(b / 16), p * 16
        end
        return result
    end
    band = function(a, b) return op(AND, a, b) end
    bxor = function(a, b) return op(XOR, a, b) end
    bnot = function(a) return MOD - 1 - a end
    rshift = function(a, n) return floor(a / 2 ^ n) end
    lshift = function(a, n) return (a * 2 ^ n) % MOD end
    Sha.backend = "arithmetic"
end

local function rotr(x, n) return (rshift(x, n) + lshift(x, 32 - n)) % MOD end

local K = {
    0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1, 0x923f82a4, 0xab1c5ed5,
    0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3, 0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174,
    0xe49b69c1, 0xefbe4786, 0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
    0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147, 0x06ca6351, 0x14292967,
    0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13, 0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85,
    0xa2bfe8a1, 0xa81a664b, 0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
    0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a, 0x5b9cca4f, 0x682e6ff3,
    0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208, 0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
}

local function block(H, s, offset, w)
    for i = 0, 15 do
        local a, b, c, d = byte(s, offset + i * 4 + 1, offset + i * 4 + 4)
        w[i] = ((a * 256 + b) * 256 + c) * 256 + d
    end
    for i = 16, 63 do
        local x, y = w[i - 15], w[i - 2]
        local s0 = bxor(bxor(rotr(x, 7), rotr(x, 18)), rshift(x, 3))
        local s1 = bxor(bxor(rotr(y, 17), rotr(y, 19)), rshift(y, 10))
        w[i] = (w[i - 16] + s0 + w[i - 7] + s1) % MOD
    end
    local a, b, c, d, e, f, g, h = H[1], H[2], H[3], H[4], H[5], H[6], H[7], H[8]
    for i = 0, 63 do
        local S1 = bxor(bxor(rotr(e, 6), rotr(e, 11)), rotr(e, 25))
        local ch = bxor(band(e, f), band(bnot(e), g))
        local t1 = (h + S1 + ch + K[i + 1] + w[i]) % MOD
        local S0 = bxor(bxor(rotr(a, 2), rotr(a, 13)), rotr(a, 22))
        local maj = bxor(bxor(band(a, b), band(a, c)), band(b, c))
        local t2 = (S0 + maj) % MOD
        h, g, f, e, d, c, b, a = g, f, e, (d + t1) % MOD, c, b, a, (t1 + t2) % MOD
    end
    H[1], H[2], H[3], H[4] = (H[1] + a) % MOD, (H[2] + b) % MOD, (H[3] + c) % MOD, (H[4] + d) % MOD
    H[5], H[6], H[7], H[8] = (H[5] + e) % MOD, (H[6] + f) % MOD, (H[7] + g) % MOD, (H[8] + h) % MOD
end

local State = {}
State.__index = State

function Sha.New()
    return setmetatable({H = {0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a, 0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19},
        buffer = "", length = 0, w = {}}, State)
end

function State:Update(data)
    self.length = self.length + #data
    local s = self.buffer .. data
    local full = floor(#s / 64) * 64
    for offset = 0, full - 64, 64 do block(self.H, s, offset, self.w) end
    self.buffer = s:sub(full + 1)
    return self
end

function State:Final()
    local bits = self.length * 8
    local tail = self.buffer .. "\128" .. string.rep("\0", (55 - #self.buffer) % 64)
    local lengthBytes = {}
    for i = 8, 1, -1 do
        lengthBytes[i] = string.char(bits % 256)
        bits = floor(bits / 256)
    end
    tail = tail .. concat(lengthBytes)
    for offset = 0, #tail - 64, 64 do block(self.H, tail, offset, self.w) end
    local out = {}
    for i = 1, 8 do out[i] = format("%08x", self.H[i]) end
    return concat(out)
end

-- Sha.Hex(texte) : empreinte hexadécimale (64 caractères minuscules).
-- yieldEvery : rend la main (coroutine) tous les N octets.
function Sha.Hex(text, yieldEvery)
    local state = Sha.New()
    local chunk = yieldEvery or 65536
    for start = 1, #text, chunk do
        state:Update(text:sub(start, start + chunk - 1))
        if yieldEvery and coroutine.running() then coroutine.yield() end
    end
    return state:Final()
end
