-- =============================================================================
-- Shadsun Quest Export — Locale/Locale.lua
-- Auteur : Tarak Ben Abda – novembre 2026
-- FR : Langue de l'add-on. Le français est la langue de référence :
--      addon.T("texte français", ...) renvoie l'anglais quand la langue active
--      est l'anglais et qu'une traduction existe, sinon le français. Jamais
--      d'erreur. Langue : réglage « auto | fr | en » (auto : client frFR →
--      français, toute autre langue → anglais).
-- EN : Add-on language. French is the reference language: addon.T returns the
--      English text when English is active and a translation exists.
-- =============================================================================

local _, addon = ...

addon.EN = addon.EN or {}

-- Réglages communs au compte / account-wide settings.
function addon.settings()
    if type(ShadsunQuestExportSettings) ~= "table" then ShadsunQuestExportSettings = {} end
    local settings = ShadsunQuestExportSettings
    if settings.language ~= "auto" and settings.language ~= "fr" and settings.language ~= "en" then
        settings.language = "auto"
    end
    return settings
end

-- Langue effective : "fr" ou "en". Lue à chaque appel : les SavedVariables
-- ne sont chargées qu'après l'exécution des fichiers.
-- Effective language; read on each call because SavedVariables load late.
function addon.Lang()
    local choice = type(ShadsunQuestExportSettings) == "table" and ShadsunQuestExportSettings.language or "auto"
    if choice == "fr" or choice == "en" then return choice end
    local ok, locale = pcall(GetLocale)
    return (ok and locale == "frFR") and "fr" or "en"
end

function addon.T(text, ...)
    if type(text) ~= "string" then return tostring(text) end
    if addon.Lang() == "en" then text = addon.EN[text] or text end
    if select("#", ...) > 0 then
        local ok, formatted = pcall(string.format, text, ...)
        if ok then return formatted end
    end
    return text
end

-- Nombre décimal selon la langue : virgule en français, point en anglais.
-- Decimal number by language: comma in French, dot in English.
function addon.decimal(value, digits)
    local text = ("%." .. (digits or 1) .. "f"):format(value)
    if addon.Lang() == "fr" then text = text:gsub("%.", ",") end
    return text
end

-- Deux-points selon la typographie : « : » en français, « : » collé en anglais.
-- Colon by typography: spaced in French, attached in English.
function addon.colon()
    return addon.Lang() == "en" and ": " or " : "
end
