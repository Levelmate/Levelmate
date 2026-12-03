-- Levelmate: Stufe 60 ("Endgame")
--  * Feier beim Erreichen von 60 mit Statistik der Reise (/lm 60 zeigt sie erneut)
--  * Gold statt XP: Auf 60 gibt eine Quest keine XP mehr. In WoW Forever wird die
--    XP auch NICHT in Gold umgewandelt, aber hoehere Quests geben Gold direkt.
--    Levelmate bewertet Quests dann nach Gold (+ Verkaufswert der Belohnung) und
--    lernt die echten Betraege beim Abgeben.
--  * Testmodus: /lm test60 zeigt den 60er-Modus auch unter Stufe 60.

Levelmate = Levelmate or {}
local E = {}
Levelmate.Endgame = E
local L = Levelmate.L or function(s) return s end

local MAX_LEVEL = 60

local function DB() Levelmate_DB = Levelmate_DB or {}; return Levelmate_DB end
local function CharDB() Levelmate_CharDB = Levelmate_CharDB or {}; return Levelmate_CharDB end
local function Print(msg) DEFAULT_CHAT_FRAME:AddMessage("|cff33ccffLevelmate|r: " .. msg) end
local function Coins(c) return (Levelmate.Coins and Levelmate.Coins(c)) or (tostring(math.floor(c or 0)) .. "c") end

--- Testmodus an? (nur fuer die Vorschau, Daten bleiben echt)
function E.TestMode() return DB().test60 == true end

--- 60er-Modus aktiv: echte Stufe 60 oder Testmodus
function E.Active()
    local lvl = UnitLevel and UnitLevel("player") or 1
    return (lvl or 1) >= MAX_LEVEL or E.TestMode()
end

--- Stufe, mit der der Planer rechnet (im Testmodus 60)
function E.PlanLevel(real)
    if E.TestMode() then return MAX_LEVEL end
    return real
end

---------------------------------------------------------------------------
-- Gold je Quest
---------------------------------------------------------------------------
local function Money() local d = DB(); d.questMoney = d.questMoney or {}; return d.questMoney end

-- Durchschnitt gelernter Betraege je Questlevel (fuer noch unbekannte Quests)
local function LevelAverage(ql)
    local d = DB(); d.moneyByLevel = d.moneyByLevel or {}
    local best
    for dl = 0, 3 do
        for _, l in ipairs({ ql - dl, ql + dl }) do
            local e = d.moneyByLevel[l]
            if e and e.n and e.n >= 2 then best = best or e.sum / e.n end
        end
        if best then return best end
    end
end

local function Learn(id, copper, ql)
    if not id or not copper or copper <= 0 then return end
    Money()[id] = copper
    if ql and ql > 0 then
        local d = DB(); d.moneyByLevel = d.moneyByLevel or {}
        local e = d.moneyByLevel[ql] or { n = 0, sum = 0 }
        if e.n < 50 then e.n, e.sum = e.n + 1, e.sum + copper end
        d.moneyByLevel[ql] = e
    end
end
E.LearnMoney = Learn

-- Grobe Schaetzung, solange nichts gelernt ist: Forever gibt seit dem Hotfix vom
-- 10.11.2026 den meisten Quests ab Questlevel 48 Gold direkt. Hoehe unbekannt -
-- Levelmate lernt sie beim Abgeben. Bis dahin: ca. 60 Silber bis 1,5 Gold.
local function Guess(ql)
    if not ql or ql < 48 then return 0 end
    return 6000 + (math.min(ql, 60) - 48) * 750
end

--- Gold (Kupfer) einer Quest. inLog: Quest steht im Questlog (dann fragt Levelmate das Spiel).
--- Rueckgabe: Kupfer, Quelle ("spiel"/"gelernt"/"geschätzt")
function E.QuestMoney(q, inLog)
    if not q then return 0, "geschätzt" end
    if inLog and GetQuestLogRewardMoney then
        local ok, m = pcall(GetQuestLogRewardMoney, q.id)
        if ok and type(m) == "number" and m > 0 then
            Money()[q.id] = m
            return m, "spiel"
        end
    end
    local m = Money()[q.id]
    if m then return m, "gelernt" end
    local avg = LevelAverage(q.questLevel or 0)
    if avg then return avg, "geschätzt" end
    return Guess(q.questLevel), "geschätzt"
end

-- Belohnungen beim Abgeben und im Annahme-Fenster merken
do
    local f = CreateFrame("Frame")
    for _, e in ipairs({ "QUEST_TURNED_IN", "QUEST_DETAIL", "QUEST_COMPLETE" }) do pcall(f.RegisterEvent, f, e) end
    f:SetScript("OnEvent", function(_, ev, a1, a2, a3)
        pcall(function()
            local qdb = Levelmate.DB
            if ev == "QUEST_TURNED_IN" then
                local id, money = tonumber(a1), tonumber(a3)
                local q = id and qdb and qdb.Quest(id)
                if money and money > 0 then Learn(id, money, q and q.questLevel) end
                local j = CharDB().journey
                if j then j.quests = (j.quests or 0) + 1 end
            else
                local id = GetQuestID and GetQuestID()
                local money = GetRewardMoney and GetRewardMoney()
                if id and id > 0 and money and money > 0 then
                    local q = qdb and qdb.Quest(id)
                    Learn(id, money, q and q.questLevel)
                end
            end
        end)
    end)
end

--- Wert einer Quest auf 60 in Kupfer (Gold + Verkaufswert der Belohnung, wenn bekannt)
function E.QuestValue(q, inLog)
    local m = E.QuestMoney(q, inLog)
    return m
end

---------------------------------------------------------------------------
-- Reise-Statistik und Feier
---------------------------------------------------------------------------
local function Journey()
    local c = CharDB()
    if not c.journey then
        c.journey = { since = time and time() or 0, fromLevel = UnitLevel and UnitLevel("player") or 1, quests = 0, dungeons = 0 }
    end
    return c.journey
end

-- Dungeon-Besuche zaehlen (neuer Besuch: andere Instanz oder > 30 min seit dem letzten)
do
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "PLAYER_ENTERING_WORLD")
    pcall(f.RegisterEvent, f, "PLAYER_LOGIN")
    f:SetScript("OnEvent", function(_, ev)
        pcall(function()
            local j = Journey()
            if ev == "PLAYER_LOGIN" then
                if E.TestMode() then
                    Print(L("Hinweis: Der Testmodus Stufe 60 ist noch an. Aus mit /lm test60."))
                end
                return
            end
            local inInst, t = IsInInstance()
            if inInst and t == "party" then
                local _, _, _, _, _, _, _, instID = GetInstanceInfo()
                local now = time and time() or 0
                if instID ~= j.lastInst or now - (j.lastInstAt or 0) > 1800 then
                    j.dungeons = (j.dungeons or 0) + 1
                end
                j.lastInst, j.lastInstAt = instID, now
            end
        end)
    end)
end

local function FmtPlayed(sec)
    sec = math.floor(sec or 0)
    local d, h, m = math.floor(sec / 86400), math.floor(sec / 3600) % 24, math.floor(sec / 60) % 60
    if d > 0 then return string.format(L("%d Tage %d Std."), d, h) end
    return string.format(L("%d Std. %d Min."), h, m)
end

local frame
local function Line(parent, y, left, right)
    local a = parent:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    a:SetPoint("TOPLEFT", 24, y); a:SetText(left)
    local b = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b:SetPoint("TOPRIGHT", -24, y); b:SetText(right)
    return a, b
end

local function Build()
    if frame then return frame end
    frame = CreateFrame("Frame", "LevelmateEndgameFrame", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetSize(380, 300)
    frame:SetPoint("CENTER", 0, 80)
    frame:SetFrameStrata("DIALOG")
    if frame.SetBackdrop then
        frame:SetBackdrop({ bgFile = "Interface\\Tooltips\\UI-Tooltip-Background", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        frame:SetBackdropColor(0.05, 0.06, 0.1, 0.95)
        frame:SetBackdropBorderColor(0.95, 0.76, 0.3, 1)
    end
    frame:EnableMouse(true); frame:SetMovable(true); frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", frame.StartMoving); frame:SetScript("OnDragStop", frame.StopMovingOrSizing)
    frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    frame.title:SetPoint("TOP", 0, -18)
    frame.sub = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    frame.sub:SetPoint("TOP", frame.title, "BOTTOM", 0, -6)
    frame.rows = {}
    for i = 1, 5 do
        local a, b = Line(frame, -70 - (i - 1) * 20, "", "")
        frame.rows[i] = { a = a, b = b }
    end
    frame.next = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    frame.next:SetPoint("TOPLEFT", 24, -180); frame.next:SetPoint("TOPRIGHT", -24, -180)
    frame.next:SetJustifyH("LEFT")
    local close = CreateFrame("Button", nil, frame, "UIPanelButtonTemplate")
    close:SetSize(110, 24); close:SetPoint("BOTTOM", 0, 16); close:SetText(L("Schließen"))
    close:SetScript("OnClick", function() frame:Hide() end)
    frame:Hide()
    return frame
end

local played
function E.ShowCelebration()
    local f = Build()
    local j = Journey()
    local lvl = UnitLevel("player") or 1
    f.title:SetText(lvl >= MAX_LEVEL and L("|cfff2c14eStufe 60!|r") or string.format(L("|cfff2c14eVorschau: Stufe 60|r (du bist %d)"), lvl))
    f.sub:SetText(L("Glückwunsch – die Reise ist geschafft."))
    local nQuests
    if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
        local ok, t = pcall(C_QuestLog.GetAllCompletedQuestIDs)
        if ok and type(t) == "table" then nQuests = #t end
    end
    -- Dungeon-Laeufe: auch die, die das Dungeon-Fenster schon frueher gezaehlt hat
    local runs = 0
    for _, r in pairs(CharDB().dungeonRuns or {}) do runs = runs + (r.n or 0) end
    runs = math.max(runs, j.dungeons or 0)
    local rows = {
        { L("Gesamte Spielzeit"), played and FmtPlayed(played) or L("wird abgefragt …") },
        { L("Quests abgeschlossen"), nQuests and tostring(nQuests) or "?" },
        { L("Dungeons gelaufen"), tostring(runs) },
    }
    -- erst zeigen, wenn Levelmate die Reise eine Weile begleitet hat
    if (j.quests or 0) > 0 then rows[#rows + 1] = { L("Quests mit Levelmate seit dem 1.2.0-Update"), tostring(j.quests) } end
    if (j.fromLevel or lvl) < lvl then rows[#rows + 1] = { L("Levelmate dabei seit"), string.format(L("Stufe %d"), j.fromLevel) } end
    for i = 1, #f.rows do
        local r = rows[i]
        f.rows[i].a:SetText(r and r[1] or ""); f.rows[i].b:SetText(r and r[2] or "")
    end
    f.next:SetText(L("Wie geht's weiter? Levelmate zeigt dir ab jetzt Quests nach Gold statt XP und im Dungeon-Fenster, wo deine Ausrüstungs-Upgrades droppen (Reiter \"Upgrades\")."))
    f:Show()
    if not played and RequestTimePlayed then
        E.wantPlayed = true
        pcall(RequestTimePlayed)
    end
end

do
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "TIME_PLAYED_MSG")
    pcall(f.RegisterEvent, f, "PLAYER_LEVEL_UP")
    f:SetScript("OnEvent", function(_, ev, a1)
        pcall(function()
            if ev == "TIME_PLAYED_MSG" then
                played = tonumber(a1)
                if E.wantPlayed and frame and frame:IsShown() then E.wantPlayed = nil; E.ShowCelebration() end
            elseif ev == "PLAYER_LEVEL_UP" and tonumber(a1) == MAX_LEVEL then
                local c = CharDB()
                if not c.reached60 then
                    c.reached60 = time and time() or 1
                    if C_Timer and C_Timer.After then C_Timer.After(3, function() pcall(E.ShowCelebration) end)
                    else E.ShowCelebration() end
                end
                if Levelmate.InvalidatePreview then pcall(Levelmate.InvalidatePreview) end
            end
        end)
    end)
end

---------------------------------------------------------------------------
-- Befehle: /lm 60, /lm test60
---------------------------------------------------------------------------
function E.Command(m)
    if m == "60" then E.ShowCelebration(); return true end
    if m == "test60" then
        local d = DB()
        d.test60 = not d.test60 or nil
        Print(d.test60 and L("Testmodus Stufe 60 an: Levelmate plant jetzt, als wärst du 60 (Gold statt XP). Aus mit /lm test60.")
            or L("Testmodus Stufe 60 aus."))
        if Levelmate.InvalidatePreview then pcall(Levelmate.InvalidatePreview) end
        if Levelmate.RequestRefresh then Levelmate.RequestRefresh(true) end
        if d.test60 then E.ShowCelebration() end
        return true
    end
end

---------------------------------------------------------------------------
-- Gear-Planer: Welche Dungeon-Beute ist ein Upgrade fuer dich?
-- Liest die Beute zur Laufzeit aus AtlasLoot (optional) und bewertet jedes Teil
-- mit derselben Rechnung wie die Quest-Belohnungen (GearQuest, falls installiert).
---------------------------------------------------------------------------
local G = {}
E.Gear = G
local requested = {}
local cache = {}

local function Link(id)
    local _, link = GetItemInfo(id)
    if link then return link end
    if not requested[id] then
        requested[id] = true
        if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id)
        elseif GetItemInfo then GetItemInfo(id) end
    end
end

--- Upgrades eines Dungeons. Rueckgabe: Liste, Anzahl noch ladender Gegenstaende, Grund
-- Eintrag: { id, link, gain, rel, loc, boss, rate }
function G.ForDungeon(e)
    local A, R = Levelmate.Atlas, Levelmate.Rewards
    if not (A and A.Installed() and R and R.Gain) then return nil, 0, "noatlas" end
    local st = A.Ensure()
    if st ~= "ok" then return nil, 0, st end
    local key = tostring(e.area or e.name)
    local c = cache[key]
    if c and c.complete then return c.list, 0 end
    local sections = A.ForDungeon(e.area, e.name, nil, e.atlasKey)
    if not sections then return {}, 0, "nodata" end
    local list, pending, seen = {}, 0, {}
    for _, sec in ipairs(sections) do
        for _, boss in ipairs(sec.bosses) do
            for _, it in ipairs(boss.items) do
                if not seen[it.id] then
                    seen[it.id] = true
                    local link = Link(it.id)
                    if not link then
                        pending = pending + 1
                    else
                        local gain, loc, old = R.Gain(link)
                        if gain == nil and loc == nil then
                            -- nicht tragbar oder Stats noch nicht da: nichts
                        elseif gain and gain > 0.01 then
                            list[#list + 1] = { id = it.id, link = link, gain = gain, loc = loc, boss = boss.name, rate = it.rate,
                                                rel = (old and old > 0) and (gain / old) or nil }
                        end
                    end
                end
            end
        end
    end
    table.sort(list, function(x, y) return x.gain > y.gain end)
    cache[key] = { list = list, complete = pending == 0 }
    return list, pending
end

--- Wertung eines Dungeons: Summe der Verbesserungen, gewichtet mit der Dropchance
function G.Score(list)
    local s = 0
    for _, u in ipairs(list or {}) do s = s + u.gain * ((u.rate or 10) / 100) end
    return s
end

--- Beste Dungeons fuer deine Ausruestung (nur passende Stufe)
function G.Ranking()
    local P = Levelmate.Planner
    if not (P and P.DungeonOverview) then return {} end
    local lvl = (P.player and P.player.level) or UnitLevel("player") or 1
    local out, pending = {}, 0
    for _, e in ipairs(P.DungeonOverview(true) or {}) do
        if (e.min or 0) <= lvl + 2 and (e.max or 99) >= lvl - 8 then
            local list, p = G.ForDungeon(e)
            pending = pending + (p or 0)
            if list and #list > 0 then out[#out + 1] = { e = e, list = list, score = G.Score(list) } end
        end
    end
    table.sort(out, function(x, y) return x.score > y.score end)
    return out, pending
end

function G.Invalidate() cache = {} end

-- Ausruestung gewechselt oder Gegenstandsdaten nachgeladen: neu rechnen
do
    local f = CreateFrame("Frame")
    pcall(f.RegisterEvent, f, "PLAYER_EQUIPMENT_CHANGED")
    pcall(f.RegisterEvent, f, "GET_ITEM_INFO_RECEIVED")
    local pend = false
    f:SetScript("OnEvent", function(_, ev, id)
        if ev == "GET_ITEM_INFO_RECEIVED" and not requested[tonumber(id) or 0] then return end
        G.Invalidate()
        if pend then return end
        pend = true
        local function Go()
            pend = false
            if G.onChange then pcall(G.onChange) end
        end
        if C_Timer and C_Timer.After then C_Timer.After(0.5, Go) else Go() end
    end)
end

local function Pct(u)
    -- sehr schwacher alter Gegenstand -> riesige Prozente sagen nichts; ab +300 % gedeckelt
    if u.rel and u.rel >= 3 then return L("viel besser") end
    if u.rel then return string.format("+%d %%", math.floor(u.rel * 100 + 0.5)) end
    return L("neu")
end
G.Pct = Pct

--- /lm gear: beste Dungeons im Chat
function G.Command()
    local A = Levelmate.Atlas
    if not (A and A.Installed()) then
        Print(L("Für den Gear-Planer brauchst du AtlasLoot (z. B. AtlasLoot Continued). Levelmate liest daraus die Beute der Bosse."))
        return
    end
    local ranking, pending = G.Ranking()
    if pending > 0 and #ranking == 0 then
        Print(L("Gegenstandsdaten werden geladen – versuch es in ein paar Sekunden noch einmal."))
        return
    end
    if #ranking == 0 then
        Print(L("Keine Upgrades in den Dungeons deiner Stufe gefunden – deine Ausrüstung ist dafür schon gut."))
        return
    end
    Print(L("Beste Dungeons für deine Ausrüstung:"))
    for i = 1, math.min(5, #ranking) do
        local r = ranking[i]
        local top = {}
        for k = 1, math.min(3, #r.list) do
            local u = r.list[k]
            top[#top + 1] = string.format("%s %s", u.link, Pct(u))
        end
        Print(string.format(L("  %d. %s – %d Upgrades: %s"), i, r.e.name, #r.list, table.concat(top, ", ")))
    end
    if pending > 0 then Print(L("(Ein paar Gegenstände werden noch geladen – die Liste kann sich noch ändern.)")) end
    Print(L("Details im Dungeon-Fenster, Reiter \"Upgrades\"."))
end
