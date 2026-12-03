-- Levelmate: Buff-Erinnerung
--  * Warnt, wenn ein eigener Klassen-Buff gleich ausläuft (< 60 s) oder fehlt
--    (z. B. Priester: Machtwort: Seelenstärke, Inneres Feuer; Magier: Arkane Intelligenz, Rüstung)
--  * Gruppen-Buffs (Seelenstärke, Arkane Intelligenz, Mal der Wildnis, Göttlicher Willen):
--    meldet, bei wem in der Gruppe der Buff fehlt
--  * Optional (Standard aus): Waffen-Gifte, Wetzsteine, Öle – Warnung, wenn sie gleich
--    auslaufen. Nicht für Schamanen (Waffenzauber halten nur 5 Minuten).
-- Nur außerhalb des Kampfes, nicht tot, nicht auf dem Flugpfad. Abschaltbar: /lm buffs

Levelmate = Levelmate or {}
local L = Levelmate.L or function(s) return s end
local B = {}
Levelmate.Buffs = B

local SOON = 60          -- Sekunden: "läuft gleich aus"
local REMIND = 600       -- fehlender Buff: höchstens alle 10 Minuten erneut erinnern
local GRACE = 20         -- nach dem Einloggen kurz warten

-- ids: Zauber (Rang 1), die du kennen musst – irgendeiner davon reicht.
-- also: weitere Auren, die als "vorhanden" zählen (z. B. Gebet der Seelenstärke).
-- party: auch bei Gruppenmitgliedern prüfen.
local LIST = {
    PRIEST  = { { ids = { 1243 }, also = { 21562 }, party = true },          -- Machtwort: Seelenstärke
                { ids = { 588 } },                                          -- Inneres Feuer
                { ids = { 14752 }, also = { 27681 }, party = true } },      -- Göttlicher Willen
    MAGE    = { { ids = { 1459 }, also = { 23028 }, party = true },          -- Arkane Intelligenz
                { ids = { 168, 7302, 6117 } } },                            -- Frost-/Eis-/Magische Rüstung
    DRUID   = { { ids = { 1126 }, also = { 21849 }, party = true } },        -- Mal der Wildnis
    WARLOCK = { { ids = { 687, 706 } } },                                   -- Dämonenhaut/-rüstung
    PALADIN = { { ids = { 19740, 19742, 20217, 19977, 20911, 1038 },        -- irgendein Segen
                  also = { 25782, 25894, 25898, 25890, 25899, 25895 } } },
    HUNTER  = { { ids = { 13165, 13163, 5118, 13159, 20043, 13161 }, noTimer = true } },  -- ein Aspekt
}

local function DB() return Levelmate_DB or {} end
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function Now() return GetTime and GetTime() or 0 end
local function Print(msg)
    if DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffLevelmate|r: " .. msg) end
end
local function Alert(msg)
    Print(msg)
    if DB().buffSound ~= false and PlaySound and SOUNDKIT then
        local snd = SOUNDKIT.RAID_WARNING or SOUNDKIT.READY_CHECK
        if snd then pcall(PlaySound, snd) end
    end
    if RaidNotice_AddMessage and RaidWarningFrame and ChatTypeInfo and ChatTypeInfo.RAID_WARNING then
        pcall(RaidNotice_AddMessage, RaidWarningFrame, "Levelmate: " .. msg, ChatTypeInfo.RAID_WARNING)
    end
end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellInfo then
        local i = C_Spell.GetSpellInfo(id)
        if i and i.name then return i.name end
    end
    if GetSpellInfo then return (GetSpellInfo(id)) end
end
local function Known(id)
    if IsPlayerSpell and IsPlayerSpell(id) then return true end
    if IsSpellKnown and IsSpellKnown(id) then return true end
    return false
end

-- Buffs einer Einheit: name -> Restzeit (Sekunden; math.huge ohne Ablauf). nil = nicht lesbar
local function Auras(unit)
    local t, now = {}, Now()
    for i = 1, 40 do
        local name, dur, exp
        if C_UnitAuras and C_UnitAuras.GetAuraDataByIndex then
            local a = C_UnitAuras.GetAuraDataByIndex(unit, i, "HELPFUL")
            if not a then break end
            name, dur, exp = a.name, a.duration, a.expirationTime
        elseif UnitBuff then
            local n, _, _, _, d, e = UnitBuff(unit, i)
            if not n then break end
            name, dur, exp = n, d, e
        else
            return nil
        end
        if Secret(name) or Secret(dur) or Secret(exp) then return nil end
        local left = (dur and dur > 0 and exp and exp > 0) and (exp - now) or math.huge
        if not t[name] or left > t[name] then t[name] = left end
    end
    return t
end

-- Namen pro Eintrag einmal auflösen (lokalisiert)
local entries
local function Entries()
    if entries then return entries end
    local cls = UnitClass and select(2, UnitClass("player"))
    entries = {}
    for _, e in ipairs(LIST[cls] or {}) do
        local x = { ids = e.ids, party = e.party, noTimer = e.noTimer, names = {} }
        for _, id in ipairs(e.ids) do local n = SpellName(id); if n then x.names[n] = true end end
        for _, id in ipairs(e.also or {}) do local n = SpellName(id); if n then x.names[n] = true end end
        x.label = SpellName(e.ids[1]) or "?"
        if next(x.names) then entries[#entries + 1] = x end
    end
    return entries
end

-- Den passenden Namen nehmen, den du gerade beherrschst (Eis- statt Frostrüstung usw.)
local function Label(e)
    for i = #e.ids, 1, -1 do
        if Known(e.ids[i]) then return SpellName(e.ids[i]) or e.label end
    end
    return e.label
end
local function KnowsAny(e)
    for _, id in ipairs(e.ids) do if Known(id) then return true end end
    return false
end
local function Left(auras, e)
    local best
    for n in pairs(e.names) do
        local l = auras[n]
        if l and (not best or l > best) then best = l end
    end
    return best
end

local state, lastWarn, loginAt = {}, {}, nil
local function Warn(key, kind, msg)
    local now = Now()
    if state[key] == kind and kind == "missing" and now - (lastWarn[key] or 0) < REMIND then return end
    if state[key] == kind and kind ~= "missing" then return end
    state[key], lastWarn[key] = kind, now
    Alert(msg)
end
local function Fine(key) state[key] = "ok" end

local function Blocked()
    if DB().buffWarn == false then return true end
    if InCombatLockdown and InCombatLockdown() then return true end
    if UnitAffectingCombat and UnitAffectingCombat("player") then return true end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return true end
    if UnitOnTaxi and UnitOnTaxi("player") then return true end
    if UnitInVehicle and UnitInVehicle("player") then return true end
    if loginAt and Now() - loginAt < GRACE then return true end
    return false
end

local function Usable(unit)
    if not (UnitExists and UnitExists(unit)) then return false end
    if UnitIsConnected and not UnitIsConnected(unit) then return false end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost(unit) then return false end
    if UnitIsVisible and not UnitIsVisible(unit) then return false end
    if UnitInRange then
        local inRange, checked = UnitInRange(unit)
        if Secret(inRange) or (checked and not inRange) then return false end
    end
    return true
end

local function CheckWeapons()
    -- eigener Schalter, Standard aus; Schamanen nicht (Waffenzauber halten nur 5 Minuten)
    if DB().weaponWarn ~= true or not GetWeaponEnchantInfo then return end
    if UnitClass and select(2, UnitClass("player")) == "SHAMAN" then return end
    local ok, hasM, expM, _, _, hasO, expO = pcall(GetWeaponEnchantInfo)
    if not ok then return end
    for _, w in ipairs({ { "wmain", hasM, expM, L("Haupthand") }, { "woff", hasO, expO, L("Nebenhand") } }) do
        local key, has, exp, where = w[1], w[2], w[3], w[4]
        if Secret(has) or Secret(exp) then return end
        if has and exp and exp / 1000 <= SOON then
            Warn(key, "soon", string.format(L("Waffen-Verzauberung (%s) läuft gleich aus – erneuern."), where))
        elseif has then
            Fine(key)
        elseif state[key] == "ok" or state[key] == "soon" then
            -- war vorhanden, ist jetzt weg: einmal melden
            Warn(key, "gone", string.format(L("Waffen-Verzauberung (%s) ist ausgelaufen."), where))
        end
    end
end

function B.Check()
    if Blocked() then return end
    local mine = Auras("player")
    if not mine then return end
    for i, e in ipairs(Entries()) do
        if KnowsAny(e) then
            local key, left = "self" .. i, Left(mine, e)
            if not left then
                Warn(key, "missing", string.format(L("Buff fehlt: %s"), Label(e)))
            elseif not e.noTimer and left <= SOON then
                Warn(key, "soon", string.format(L("%s läuft in %d s aus – neu wirken."), Label(e), math.max(1, math.floor(left))))
            else
                Fine(key)
            end
            -- Gruppe (nur kleine Gruppe, nicht im Schlachtzug)
            if e.party and IsInGroup and IsInGroup() and not (IsInRaid and IsInRaid()) then
                local lacking = {}
                for p = 1, 4 do
                    local u = "party" .. p
                    if Usable(u) then
                        local a = Auras(u)
                        if a and not Left(a, e) then
                            local n = UnitName and UnitName(u)
                            lacking[#lacking + 1] = (n and not Secret(n)) and n or u
                        end
                    end
                end
                local pkey = "party" .. i
                if #lacking > 0 then
                    table.sort(lacking)
                    local who = table.concat(lacking, ", ")
                    -- neue Zusammensetzung = neue Meldung
                    if state[pkey .. "who"] ~= who then state[pkey] = nil; state[pkey .. "who"] = who end
                    Warn(pkey, "missing", string.format(L("%s fehlt bei: %s"), Label(e), who))
                else
                    Fine(pkey); state[pkey .. "who"] = nil
                end
            end
        end
    end
    CheckWeapons()
end

function B.Toggle()
    Levelmate_DB = Levelmate_DB or {}
    Levelmate_DB.buffWarn = (Levelmate_DB.buffWarn == false)
    state = {}
    Print(Levelmate_DB.buffWarn and L("Buff-Erinnerung an.") or L("Buff-Erinnerung aus."))
end

-- Testhilfe
function B.Reset() state, lastWarn, entries, loginAt = {}, {}, nil, nil end

local f = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "GROUP_ROSTER_UPDATE", "SPELLS_CHANGED" }) do
    pcall(f.RegisterEvent, f, ev)
end
f:SetScript("OnEvent", function(_, ev)
    if ev == "PLAYER_ENTERING_WORLD" and not loginAt then loginAt = Now() end
    if ev == "SPELLS_CHANGED" then entries = nil end
    -- nach dem Kampf kurz warten (Buffs werden oft direkt neu gewirkt)
    if ev == "PLAYER_REGEN_ENABLED" and C_Timer and C_Timer.After then
        C_Timer.After(3, function() pcall(B.Check) end)
        return
    end
    pcall(B.Check)
end)
-- alle 5 Sekunden nachsehen (sehr billig: nur eigene Buffs + max. 4 Gruppenmitglieder)
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(5, function() pcall(B.Check) end)
end
