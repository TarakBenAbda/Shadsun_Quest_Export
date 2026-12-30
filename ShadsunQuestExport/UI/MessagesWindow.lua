-- =============================================================================
-- Shadsun Quest Export — UI/MessagesWindow.lua
-- Auteur : Tarak Ben Abda – décembre 2026
-- FR : Fenêtre « Messages de groupe » : recrutement, une fois groupé, message
--      au chef. Chaque message est modifiable (jetons {{quest:ID}} et
--      {{item:ID}} transformés en vrais liens), avec aperçu, avertissements
--      (lien impossible), découpage en parties de 255 caractères, copie et
--      insertion dans la zone de saisie du chat sur le canal choisi. Le joueur
--      appuie lui-même sur Entrée : aucun envoi automatique.
-- EN : "Group messages" window: recruit, grouped, whisper leader; editable,
--      live preview, warnings, 255-character parts, copy and chat insertion
--      on the chosen channel. The player presses Enter: never auto-sent.
-- =============================================================================

local _, addon = ...
local T, W = addon.T, addon.W
local frame

local KINDS = {
    {"recruit", "Recrutement"}, {"grouped", "Une fois groupé"}, {"whisper", "Message au chef"},
}
local DEFAULT_CHANNEL = {recruit = "lfg", grouped = "party", whisper = "whisper"}

local function context()
    local step, route = addon.Nav.Step()
    return step, route
end

local function create()
    frame = W.Window("ShadsunQuestExportMessages", 560, 520, T("Messages de groupe"), "messagesPoint",
        {resizable = true, minWidth = 460, minHeight = 420})
    frame.rows = {}
    local note = frame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    note:SetPoint("TOPLEFT", 14, -44)
    note:SetPoint("RIGHT", -14, 0)
    note:SetJustifyH("LEFT")
    note:SetWordWrap(true)
    note:SetText(T("Modifie le texte si besoin ({{quest:ID}} et {{item:ID}} deviennent de vrais liens), puis « Insérer dans le chat » : relis et appuie sur Entrée. Rien n'est envoyé tout seul."))
    local previous = note
    for _, kind in ipairs(KINDS) do
        local key = kind[1]
        local row = {}
        frame.rows[key] = row
        local title = W.Section(frame, T(kind[2]))
        title:SetPoint("TOPLEFT", previous, "BOTTOMLEFT", 0, -10)
        row.title = title
        local area = W.TextArea(frame, nil)
        area:SetPoint("TOPLEFT", title, "BOTTOMLEFT", -2, -4)
        area:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
        area:SetHeight(42)
        area.box:SetScript("OnTextChanged", function() frame.UpdatePreview(key) end)
        row.area = area
        local preview = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        preview:SetPoint("TOPLEFT", area, "BOTTOMLEFT", 2, -3)
        preview:SetPoint("RIGHT", frame, "RIGHT", -14, 0)
        preview:SetJustifyH("LEFT")
        preview:SetWordWrap(true)
        row.preview = preview
        row.channel = DEFAULT_CHANNEL[key]
        local channels = {}
        for _, option in ipairs(addon.Comm.CHANNELS) do channels[#channels + 1] = {option[1], T(option[2])} end
        local dropdown = W.Dropdown(frame, channels, function() return row.channel end,
            function(value) row.channel = value end, 150, T("Canal préparé dans le chat (/p, /raid, /w chef, numéro du canal Recherche de groupe)."))
        dropdown:SetPoint("TOPLEFT", preview, "BOTTOMLEFT", -2, -4)
        row.dropdown = dropdown
        local insert = W.Button(frame, T("Insérer dans le chat"), function() frame.Insert(key) end, 130,
            {small = true, primary = true, tooltip = T("Place le message dans la zone de saisie : tu le relis et tu appuies sur Entrée.")})
        insert:SetPoint("LEFT", dropdown, "RIGHT", 6, 0)
        row.insert = insert
        local copy = W.Button(frame, T("Copier le texte"), function() frame.Copy(key) end, 100,
            {small = true, tooltip = T("Sélectionne le texte simple (liens en [Nom]) : Ctrl+C pour le copier.")})
        copy:SetPoint("LEFT", insert, "RIGHT", 6, 0)
        local reset = W.Button(frame, T("Par défaut"), function() frame.Reset(key) end, 80,
            {small = true, tooltip = T("Revenir au message du guide ou au message composé automatiquement.")})
        reset:SetPoint("LEFT", copy, "RIGHT", 6, 0)
        previous = dropdown
    end
    local status = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    status:SetPoint("BOTTOMLEFT", 14, 14)
    status:SetPoint("RIGHT", -30, 0)
    status:SetJustifyH("LEFT")
    status:SetWordWrap(true)
    frame.status = status

    function frame.UpdatePreview(key)
        local row = frame.rows[key]
        local text, warnings = addon.Comm.Render(row.area.box:GetText() or "")
        local parts = addon.Comm.Split(text)
        row.text, row.parts = text, parts
        local info = {}
        if #parts > 1 then info[#info + 1] = "|cffffb347" .. T("%d parties de 255 caractères au plus (liens jamais coupés).", #parts) .. "|r" end
        for _, warning in ipairs(warnings) do info[#info + 1] = "|cffffb347" .. warning .. "|r" end
        row.preview:SetText(text .. (#info > 0 and ("\n" .. table.concat(info, "\n")) or ""))
    end
    function frame.Reset(key)
        local step, route = context()
        local template = addon.Comm.Template(key, step, route)
        frame.rows[key].part = 1
        frame.rows[key].area.box:SetText(template or "")
        frame.UpdatePreview(key)
    end
    function frame.Insert(key)
        local row = frame.rows[key]
        frame.UpdatePreview(key)
        local parts = row.parts or {}
        if #parts == 0 then return end
        local index = row.part or 1
        if index > #parts then index = 1 end
        local ok, message = addon.Comm.Insert(parts[index], row.channel)
        if ok and #parts > 1 then
            message = message .. " " .. T("Partie %d/%d : clique de nouveau pour la suivante.", index, #parts)
            row.part = index + 1
        end
        frame.status:SetText(message or "")
    end
    function frame.Copy(key)
        local row = frame.rows[key]
        frame.UpdatePreview(key)
        local box = row.area.box
        box:SetText(addon.Comm.Plain(row.text or ""))
        box:SetFocus()
        box:HighlightText()
        frame.status:SetText(T("Texte simple sélectionné : Ctrl+C pour le copier. « Par défaut » remet les liens."))
    end
end

function addon.ShowMessages(kind)
    if not frame then create() end
    for _, entry in ipairs(KINDS) do frame.Reset(entry[1]) end
    frame.status:SetText("")
    frame:Show()
    if kind and frame.rows[kind] then frame.rows[kind].area.box:SetFocus() end
end

function addon.MessagesFrame() return frame end
