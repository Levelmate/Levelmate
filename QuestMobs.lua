-- Levelmate: Questgegner an den Namensplaketten markieren
-- Gegner, die du fuer eine Quest in deinem Log noch brauchst, bekommen ein
-- kleines Symbol mit dem Fortschritt (z. B. 3/8) ueber der Namensplakette:
-- Schwert = toeten, Rucksack = droppt ein Quest-Item. Hoechstens zwei Ziele je Gegner.

Levelmate = Levelmate or {}
local QM = {}
Levelmate.QuestMobs = QM

local needed = {}       -- [Gegnername] = { {kind = "kill"|"loot", text = "3/8"}, ... } (max. 2)
local marks = {}        -- [Namensplakette] = Symbol-Frame

local ICON = {
    kill = "Interface\\CURSOR\\Attack",
    loot = "Interface\\Buttons\\Button-Backpack-Up",
}

local function Enabled() return not (Levelmate_DB and Levelmate_DB.questPlates == false) end

local function Rebuild()
    needed = {}
    if not Enabled() then return end
    local Q, Targets = Levelmate.Quests, Levelmate._MobTargets
    if not (Q and Q.GetList and Targets) then return end
    for _, lq in ipairs(Q.GetList() or {}) do
        if lq.status ~= Q.STATUS_READY and lq.questID then
            local ok, mobs = pcall(Targets, lq.questID)
            if ok and mobs then
                -- Ziele frisch aus dem Spiel (der Questlog-Speicher wird im Kampf nicht erneuert)
                local objs = (Q.ReadObjectives and Q.ReadObjectives(lq.questID)) or lq.objectives or {}
                for mob, list in pairs(mobs) do
                    for _, t in ipairs(list) do
                        for i, o in ipairs(objs) do
                            local text = o.text or ""
                            if not o.done and text:find(t.key, 1, true) then
                                local l = needed[mob]
                                if not l then l = {}; needed[mob] = l end
                                local id = lq.questID .. ":" .. i
                                -- Art aus dem Spiel selbst (item/monster), sonst aus den Questdaten
                                local kind = (o.type == "item" and "loot") or (o.type == "monster" and "kill") or t.kind
                                local txt = (o.need and o.need > 1) and string.format("%d/%d", o.have or 0, o.need) or ""
                                -- doppelt: dasselbe Ziel, oder gleiches Ziel aus einer zweiten Quest
                                -- (gleiche Art, gleiches Wort, gleicher Stand) nur einmal zeigen
                                local dup = false
                                for _, e in ipairs(l) do
                                    if e.id == id or (e.kind == kind and e.key == t.key and e.text == txt) then dup = true end
                                end
                                if not dup then
                                    l[#l + 1] = { id = id, kind = kind, key = t.key, text = txt }
                                end
                                break
                            end
                        end
                    end
                end
            end
        end
    end
    -- Toeten vor Sammeln, hoechstens zwei Eintraege je Gegner
    for _, l in pairs(needed) do
        table.sort(l, function(x, y)
            if x.kind ~= y.kind then return x.kind == "kill" end
            return x.id < y.id
        end)
        for i = #l, 3, -1 do l[i] = nil end
    end
end

local function Slot(m, i)
    local s = m.slots[i]
    if not s then
        local t = m:CreateTexture(nil, "OVERLAY")
        t:SetSize(14, 14)
        local fs = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        fs:SetTextColor(1, 0.82, 0)
        fs:SetPoint("LEFT", t, "RIGHT", 1, 0)
        s = { icon = t, text = fs }
        m.slots[i] = s
    end
    return s
end

local function Mark(plate)
    local m = marks[plate]
    if not m then
        m = CreateFrame("Frame", nil, plate)
        m:SetSize(16, 16)
        m:SetPoint("BOTTOM", plate, "TOP", 0, -2)
        m.slots = {}
        marks[plate] = m
    end
    return m
end

local function Layout(m, list)
    local x = 0
    local widths = {}
    for i, e in ipairs(list) do
        local s = Slot(m, i)
        s.icon:SetTexture(ICON[e.kind] or ICON.kill)
        s.text:SetText(e.text)
        local w = 14 + ((e.text ~= "") and (1 + (s.text:GetStringWidth() or 20)) or 0)
        widths[i] = w
        x = x + w + ((i > 1) and 6 or 0)
    end
    -- mittig ueber der Plakette
    local left = -x / 2
    for i = 1, #list do
        local s = m.slots[i]
        s.icon:ClearAllPoints()
        s.icon:SetPoint("LEFT", m, "CENTER", left, 0)
        s.icon:Show(); s.text:Show()
        left = left + widths[i] + 6
    end
    for i = #list + 1, #m.slots do m.slots[i].icon:Hide(); m.slots[i].text:Hide() end
end

-- Gegnername sicher lesen: Das Spiel liefert Namen teils als "geheimen Wert"
-- (z. B. in Instanzen oder im Kampf). Damit darf kein Addon rechnen oder eine
-- Tabelle nachschlagen - sonst Lua-Fehler. Dann ueber die NPC-ID gehen.
local function Secret(v) return issecretvalue ~= nil and issecretvalue(v) end
local function SafeUnitName(unit)
    local ok, name = pcall(UnitName, unit)
    if ok and type(name) == "string" and not Secret(name) then return name end
    local ok2, guid = pcall(UnitGUID, unit)
    if ok2 and type(guid) == "string" and not Secret(guid) then
        local id = tonumber(guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
        local n = id and Levelmate.DB and Levelmate.DB.Npc(id)
        if n and n.name then return n.name end
    end
    return nil
end

local function UpdateUnit(unit)
    if not (C_NamePlate and C_NamePlate.GetNamePlateForUnit) then return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate then return end
    local name = SafeUnitName(unit)
    local need = Enabled() and name and needed[name]
    if need and #need == 0 then need = nil end
    local show = false
    if need then
        -- auch diese Abfragen koennen geheim sein: im Zweifel nicht anzeigen
        local ok, r = pcall(function()
            local pl, dead = UnitIsPlayer(unit), UnitIsDead(unit)
            local atk = UnitCanAttack and UnitCanAttack("player", unit)
            if Secret(pl) or Secret(dead) or Secret(atk) then return false end
            return (not pl) and (not dead) and atk and true or false
        end)
        show = ok and r
    end
    if show then
        local m = Mark(plate)
        Layout(m, need)
        m:Show()
    elseif marks[plate] then
        marks[plate]:Hide()
    end
end

local function UpdateAll()
    if not (C_NamePlate and C_NamePlate.GetNamePlates) then return end
    for _, plate in ipairs(C_NamePlate.GetNamePlates() or {}) do
        local unit = plate.namePlateUnitToken or (plate.UnitFrame and plate.UnitFrame.unit)
        if unit then pcall(UpdateUnit, unit) elseif marks[plate] then marks[plate]:Hide() end
    end
end

function QM.Refresh() Rebuild(); UpdateAll() end

local f = CreateFrame("Frame")
for _, ev in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "QUEST_LOG_UPDATE", "PLAYER_ENTERING_WORLD" }) do
    pcall(f.RegisterEvent, f, ev)
end
local pending = false
f:SetScript("OnEvent", function(_, event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        pcall(UpdateUnit, unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        local plate = C_NamePlate and C_NamePlate.GetNamePlateForUnit and C_NamePlate.GetNamePlateForUnit(unit)
        if plate and marks[plate] then marks[plate]:Hide() end
    else
        -- Questlog aendert sich oft in schneller Folge: gebuendelt neu aufbauen
        if pending then return end
        pending = true
        local function Go() pending = false; QM.Refresh() end
        if C_Timer and C_Timer.After then C_Timer.After(0.2, Go) else Go() end
    end
end)
