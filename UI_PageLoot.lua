-- Light Council – Hauptfenster, Seite: Loot
local _, LC = ...
local L = LC.L
local T = LC.T
local C = T.C
local H = T.HEX
local U = LC.UI
local pages, CW = U.pages, U.CW
local Card, PageHeader, Tip, AcceptLinks = U.Card, U.PageHeader, U.Tip, U.AcceptLinks
local SetupStatus, Segmented, ChipBar, SourceButton = U.SetupStatus, U.Segmented, U.ChipBar, U.SourceButton
local ReserveRaids, IdsFromText, ItemIcons = U.ReserveRaids, U.IdsFromText, U.ItemIcons
local ITEM_ROW, BOSS_W = U.ITEM_ROW, U.BOSS_W
local function SelectTab(key) return U.SelectTab(key) end

------------------------------------------------------------------------
-- Seite: Loot
------------------------------------------------------------------------
local lootRows = {}
local ROW_H = 52
local LOOT_LW = CW - 500   -- Breite für Itemname und Reservierer (rechts: Zustand, Entzaubern, Hauptknopf, „…“)

local function CreateLootPage(p)
    local y = PageHeader(p, L["Loot"], L["Öffnest du als Plündermeister eine Leiche, erscheinen die Items hier. Council-Items starten automatisch."])

    -- Automatisch vergeben: oben rechts neben der Überschrift
    p.autoAward = T:Check(p, L["Automatisch vergeben"])
    p.autoAward:SetScript("OnClick", function(self)
        LC.db.config.autoAward = self:GetChecked() and true or false
    end)
    p.autoAward:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Automatisch vergeben"], 1, 1, 1)
        GameTooltip:AddLine(L["Steht der Gewinner fest, bekommt er das Item sofort – ohne Klick auf „An …“. "]
            .. L["Ist das Lootfenster zu, wird beim nächsten Öffnen der Leiche vergeben. Klappt die Übergabe nicht (z. B. Taschen voll), bekommen du und der Gewinner einen Hinweis."], nil, nil, nil, true)
        GameTooltip:Show()
    end)
    p.autoAward:HookScript("OnLeave", GameTooltip_Hide)

    -- Auch normale Items gleich auswürfeln (sonst nur Council-Items automatisch)
    p.autoRollAll = T:Check(p, L["Alles automatisch starten"])
    p.autoRollAll:SetScript("OnClick", function(self)
        LC.db.config.autoRollAll = self:GetChecked() and true or false
    end)
    p.autoRollAll:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Alles automatisch starten"], 1, 1, 1)
        GameTooltip:AddLine(L["Beim Öffnen einer Leiche werden auch normale Items sofort ausgewürfelt – ohne Klick auf „Alle starten“. Council-Items gehen wie gewohnt an den Council."], nil, nil, nil, true)
        GameTooltip:Show()
    end)
    p.autoRollAll:HookScript("OnLeave", GameTooltip_Hide)
    -- Ohne Light Council: Loot läuft normal, z. B. mit vielen Randoms (gilt für die aktuelle Gruppe)
    p.paused = T:Check(p, L["Ohne Light Council"])
    p.paused:SetScript("OnClick", function(self)
        LC:SetPaused(self:GetChecked() and true or false)
    end)
    p.paused:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Ohne Light Council"], 1, 1, 1)
        GameTooltip:AddLine(L["Für diese Gruppe normal looten, z. B. wenn viele Randoms dabei sind: keine Abstimmung, kein automatisches Würfeln, kein Loot-Fenster bei den Raidern. So vergebene Items stehen nicht in der Loot-Historie und zählen nicht für den Loot-Cooldown. Nach dem Verlassen der Gruppe ist Light Council wieder an."], nil, nil, nil, true)
        GameTooltip:Show()
    end)
    p.paused:HookScript("OnLeave", GameTooltip_Hide)
    -- Alles einsammeln: Plündermeister nimmt den Loot selbst und handelt ihn später den Gewinnern
    p.collectAll = T:Check(p, L["Alles einsammeln"])
    p.collectAll:SetScript("OnClick", function(self)
        LC:SetCollectAll(self:GetChecked() and true or false)
    end)
    p.collectAll:HookScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Alles einsammeln"], 1, 1, 1)
        GameTooltip:AddLine(L["Beim Öffnen einer Leiche nimmst du alle Items selbst, statt zu warten, bis gewürfelt ist. Gewürfelt wird wie gewohnt, sofort oder später. Den Gewinnern handelst du die Items innerhalb von 2 Stunden, das Addon erkennt den Handel und verbucht ihn. Achte auf genug Platz in den Taschen."], nil, nil, nil, true)
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Beim Einschalten legst du fest, wer die Items bekommt: du selbst oder z. B. jemand mit viel Taschenplatz. Ändern: Häkchen aus und wieder an oder /lc sammeln Name."], nil, nil, nil, true)
        local who = LC.db.config.collectAll and LC.db.config.collector
        if who then GameTooltip:AddLine(L("Ziel: %s", who), C.accentLt[1], C.accentLt[2], C.accentLt[3], true) end
        GameTooltip:Show()
    end)
    p.collectAll:HookScript("OnLeave", GameTooltip_Hide)
    -- Alle nebeneinander in der Titelzeile, rechtsbündig (Beschriftungen sind je Sprache anders lang)
    function p:PlaceChecks()
        local wRoll = math.ceil(self.autoRollAll.label:GetStringWidth())
        local wAward = math.ceil(self.autoAward.label:GetStringWidth())
        self.autoRollAll:ClearAllPoints()
        self.autoRollAll:SetPoint("TOPRIGHT", -(wRoll + 12), -6)
        self.autoAward:ClearAllPoints()
        self.autoAward:SetPoint("TOPRIGHT", self.autoRollAll, "TOPLEFT", -(wAward + 12 + 24), 0)
        self.collectAll:ClearAllPoints()
        self.collectAll:SetPoint("TOPRIGHT", self.autoAward, "TOPLEFT", -(math.ceil(self.collectAll.label:GetStringWidth()) + 12 + 24), 0)
        self.paused:ClearAllPoints()
        self.paused:SetPoint("TOPRIGHT", self.collectAll, "TOPLEFT", -(math.ceil(self.paused.label:GetStringWidth()) + 12 + 24), 0)
    end
    p:PlaceChecks()

    -- Statuskarte
    local status = Card(p, 54)
    status:SetPoint("TOPLEFT", 0, -y)
    status:SetWidth(CW)
    local stripe = status:CreateTexture(nil, "ARTWORK")
    stripe:SetTexture(T.WHITE)
    stripe:SetPoint("TOPLEFT", 1, -1)
    stripe:SetPoint("BOTTOMLEFT", 1, 1)
    stripe:SetWidth(3)
    p.stripe = stripe
    p.statusTitle = T:Text(status, 13, C.text)
    p.statusTitle:SetPoint("TOPLEFT", 14, -9)
    p.statusTitle:SetWidth(CW - 560)
    p.statusTitle:SetWordWrap(false)
    p.statusSub = T:Text(status, 11, C.muted)
    p.statusSub:SetPoint("TOPLEFT", p.statusTitle, "BOTTOMLEFT", 0, -4)
    p.statusSub:SetWidth(CW - 560)
    p.statusSub:SetWordWrap(false)
    p.timeBar = T:Bar(status, 3)
    p.timeBar:SetPoint("BOTTOMLEFT", 4, 1)
    p.timeBar:SetPoint("BOTTOMRIGHT", -1, 1)
    p.timeBar:SetBackdropBorderColor(0, 0, 0, 0)

    p.btnCancel = T:Button(status, L["Abbrechen"], 96, 26, "danger", function() LC:CancelAll() end)
    p.btnCancel:SetPoint("RIGHT", -12, 0)
    Tip(p.btnCancel, L["Abbrechen"], L["Bricht die laufende Abstimmung oder Würfelrunde ab und leert die Warteschlange."])
    p.btnFinish = T:Button(status, L["Würfeln beenden"], 130, 26, "default", function() LC:FinishRoll() end)
    p.btnFinish:SetPoint("RIGHT", p.btnCancel, "LEFT", -6, 0)
    Tip(p.btnFinish, L["Würfeln beenden"], L["Beendet die Würfelrunde sofort und sagt den Gewinner an, statt auf den Ablauf der Zeit zu warten."])
    p.btnAll = T:Button(status, L["Alle starten"], 140, 26, "primary", function()
        for _, e in ipairs(LC.lootItems) do
            if e.status == "offen" and not e.winner and not e.awarded and not e.looted and not e.belowThreshold and not e.held then LC:Enqueue(e) end
        end
    end)
    p.btnAll:SetPoint("RIGHT", p.btnFinish, "LEFT", -6, 0)
    -- Mehrere Councils (Gildeninfo): welcher entscheidet in dieser Gruppe?
    p.btnCouncil = T:Button(status, "", 130, 26, "default", function(self)
        local cs = LC:GetCouncils()
        local _, auto = (function() local keep = LC.councilChoice LC.councilChoice = nil local l, i = LC:ActiveCouncil() LC.councilChoice = keep return l, i end)()
        local e = { { text = L("Automatisch (jetzt Council %d)", auto or 1), checked = LC.councilChoice == nil,
            func = function() LC.councilChoice = nil LC:RefreshUI() end } }
        for _, c in ipairs(cs) do
            local first = {}
            for i, n in ipairs(c.list) do first[i] = n:match("^(%S+)") or n end
            e[#e + 1] = { text = "Council " .. c.index .. ": " .. table.concat(first, ", "), checked = LC.councilChoice == c.index,
                func = function() LC.councilChoice = c.index LC:RefreshUI() end }
        end
        U.ShowMenu(self, e)
    end)
    p.btnCouncil:SetPoint("RIGHT", p.btnAll, "LEFT", -6, 0)
    Tip(p.btnCouncil, L["Council für diese Gruppe"], L["Bei mehreren Councils in der Gildeninfo stimmt der ab, von dem die meisten Mitglieder in deiner Gruppe sind. Hier kannst du einen bestimmten wählen."])
    Tip(p.btnAll, L["Alle starten"], L["Stellt alle offenen Items nacheinander in die Warteschlange: Council-Items gehen an den Council, alle anderen werden direkt ausgewürfelt."])
    y = y + 54 + 12

    local sf, content = T:Scroll(p)
    sf:SetPoint("TOPLEFT", 0, -y)
    sf:SetPoint("BOTTOMRIGHT", -10, 0)
    p.list = content
    p.listY = y   -- hier sitzt während einer Abstimmung das Council-Panel (UI_Vote.lua)

    -- Leerer Zustand
    local empty = CreateFrame("Frame", nil, p)
    empty:SetPoint("TOPLEFT", 0, -y - 24)
    empty:SetSize(CW, 200)
    local logo = empty:CreateTexture(nil, "ARTWORK")
    logo:SetTexture(T.LOGO)
    logo:SetSize(72, 72)
    logo:SetPoint("TOP")
    local et = T:Text(empty, 13, C.text, "CENTER")
    et:SetPoint("TOP", logo, "BOTTOM", 0, -12)
    local es = T:Text(empty, 11, C.muted, "CENTER")
    es:SetPoint("TOP", et, "BOTTOM", 0, -6)
    es:SetWidth(CW - 80)
    p.emptyTitle, p.emptySub = et, es   -- Texte setzt RefreshLoot (an / ohne Light Council)
    local eb1 = T:Button(empty, L["Erste Schritte"], 130, 26, "default", function() SelectTab("start") end)
    eb1:SetPoint("TOP", es, "BOTTOM", -70, -14)
    local eb2 = T:Button(empty, L["Test-Abstimmung"], 130, 26, "default", function() LC:StartTest("") end)
    eb2:SetPoint("LEFT", eb1, "RIGHT", 10, 0)
    p.empty = empty

    -- Council-Abstimmung aufgeklappt: Loot-Liste rutscht darunter
    function p:SetVoteHeight(h)
        local off = (h and h > 0) and (h + 12) or 0
        self.voteOpen = off > 0
        sf:ClearAllPoints()
        sf:SetPoint("TOPLEFT", 0, -(self.listY + off))
        sf:SetPoint("BOTTOMRIGHT", -10, 0)
        empty:ClearAllPoints()
        empty:SetPoint("TOPLEFT", 0, -(self.listY + off) - 24)
        empty:SetShown(#(LC.lootItems or {}) == 0 and not self.voteOpen)
    end

    p:SetScript("OnUpdate", function(self, elapsed)
        self.acc = (self.acc or 0) + elapsed
        if self.acc < 0.2 then return end
        self.acc = 0
        LC:UpdateLootStatus()
    end)
end

local function GetLootRow(parent, i)
    if lootRows[i] then return lootRows[i] end
    local r = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    r:SetSize(CW - 10, ROW_H - 6)
    r:SetPoint("TOPLEFT", 0, -(i - 1) * ROW_H)
    U.FlatRow(r)

    r.icon = T:Icon(r, 34)
    r.icon:SetPoint("LEFT", 6, 0)

    r.linkBtn = CreateFrame("Button", nil, r)
    r.linkBtn:SetPoint("TOPLEFT", 50, -7)
    r.linkBtn:SetSize(LOOT_LW, 16)
    r.link = T:Text(r.linkBtn, 12, C.text)
    r.link:SetPoint("LEFT")
    r.link:SetWidth(LOOT_LW)
    r.link:SetWordWrap(false)
    r.linkBtn:SetScript("OnEnter", function(self)
        local e = r.entry
        if e and e.link and e.link:find("|H") then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(e.link)
            GameTooltip:Show()
        end
    end)
    r.linkBtn:SetScript("OnLeave", GameTooltip_Hide)

    r.info = T:Text(r, 10, C.muted)
    r.info:SetPoint("TOPLEFT", 50, -27)
    r.info:SetWidth(LOOT_LW)
    r.info:SetWordWrap(false)
    -- Maus über die Reservierer: was sie im Slot des Items angelegt haben
    r.infoBtn = CreateFrame("Button", nil, r)
    r.infoBtn:SetPoint("TOPLEFT", r.info, "TOPLEFT", 0, 2)
    r.infoBtn:SetSize(LOOT_LW, 14)
    r.infoBtn:SetScript("OnEnter", function(self)
        local e = r.entry
        if not e or e.test then return end
        local res = LC:ActiveReservers(e.itemID)
        if #res == 0 or not LC:EquipSlotsFor(e.itemID) then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Angelegt im Slot"], 1, 1, 1)
        for i, x in ipairs(res) do
            if i > 10 then
                GameTooltip:AddLine(L["… insgesamt "] .. #res, 0.6, 0.6, 0.6)
                break
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(x.name, 0.71, 0.55, 1)
            LC:AddEquippedTooltip(GameTooltip, x.name, e.itemID)
        end
        GameTooltip:Show()
    end)
    r.infoBtn:SetScript("OnLeave", GameTooltip_Hide)

    r.state = T:Text(r, 10, C.muted)
    r.state:SetPoint("LEFT", 62 + LOOT_LW, 0)
    r.state:SetWidth(150)
    r.state:SetWordWrap(false)

    -- Ein Hauptknopf (der nächste sinnvolle Schritt) und „…“ für alles Weitere
    -- gut sichtbar: gleicher Rahmen wie der Hauptknopf
    r.btnMore = T:Button(r, "•••", 34, 26, "default", function(self)
        if r.menu and #r.menu > 0 then U.ShowMenu(self, r.menu) end
    end)
    r.btnMore:SetPoint("RIGHT", -8, 0)
    r.btnMore.tooltipTitle = L["Weitere Aktionen"]
    r.btnMore.tooltip = L["Selbst nehmen, Council-Item, Neu starten, Ignorieren."]
    r.btnMain = T:Button(r, "", 120, 26, "default", function()
        local a = r.mainAction
        if a and a.run then a.run() end
    end)
    r.btnMain:SetPoint("RIGHT", r.btnMore, "LEFT", -4, 0)
    -- Entzaubern direkt in der Zeile (Shift-Klick: Entzauberer ändern; fest einstellen unter Einstellungen)
    r.btnDE = T:Button(r, L["Entzaubern"], 96, 26, "default", function()
        local e = r.entry
        if not e then return end
        if IsShiftKeyDown() then LC:AskEnchanter(nil) else LC:Disenchant(e) end
    end)
    r.btnDE:SetPoint("RIGHT", r.btnMain, "LEFT", -4, 0)

    lootRows[i] = r
    return r
end

function LC:UpdateLootStatus()
    local p = pages.loot
    if not p or not p:IsShown() then return end
    local a, r = self.active, self.roll
    if a then
        local left = math.max(0, a.endsAt - GetTime())
        local names = {}
        for _, v in ipairs(a.voteOrder) do names[#names + 1] = v.name end
        p.statusTitle:SetText(L["Council stimmt ab:  "] .. a.entry.link)
        p.statusSub:SetText(string.format(L["%d von %d Stimmen%s  ·  noch %d Sek."], #a.voteOrder, a.nVoters,
            (#names > 0) and (" (" .. table.concat(names, ", ") .. ")") or "", math.ceil(left)))
        p.timeBar.bar:SetMinMaxValues(0, self.db.config.voteTimeout)
        p.timeBar.bar:SetValue(left)
        p.timeBar.bar:SetStatusBarColor(unpack(C.accent))
        p.timeBar:Show()
        p.stripe:SetVertexColor(unpack(C.accent))
    elseif r then
        local left = math.max(0, r.endsAt - GetTime())
        local list = {}
        for _, x in pairs(r.rolls) do list[#list + 1] = x end
        -- Main Spec vor Off Spec
        table.sort(list, function(x, y)
            if (x.os and 1 or 0) ~= (y.os and 1 or 0) then return not x.os end
            return x.roll > y.roll
        end)
        local parts = {}
        for i = 1, math.min(6, #list) do
            parts[#parts + 1] = (i == 1 and H.accentLt or "") .. list[i].name .. " " .. list[i].roll
                .. (list[i].os and " OS" or "") .. (i == 1 and "|r" or "")
        end
        p.statusTitle:SetText(L["Es wird gewürfelt:  "] .. r.entry.link)
        p.statusSub:SetText(((#parts > 0) and table.concat(parts, "  ·  ") or L["Noch keine Würfe"]) .. L["  ·  noch "] .. math.ceil(left) .. L[" Sek."])
        p.timeBar.bar:SetMinMaxValues(0, self.db.config.rollTimeout)
        p.timeBar.bar:SetValue(left)
        p.timeBar.bar:SetStatusBarColor(unpack(C.warn))
        p.timeBar:Show()
        p.stripe:SetVertexColor(unpack(C.warn))
    else
        local q = #self.queue
        if q > 0 then
            p.statusTitle:SetText(q .. L[" Item(s) warten"])
        elseif #self.lootItems > 0 then
            p.statusTitle:SetText(L["Bereit – nächstes Item auswählen"])
        else
            p.statusTitle:SetText(L["Bereit"])
        end
        if self:IsPaused() and q == 0 then
            if #self.lootItems == 0 then p.statusTitle:SetText(L["Light Council ist aus"]) end
            p.statusSub:SetText(H.warn .. L["Loot läuft normal, bis du das Häkchen entfernst oder die Gruppe verlässt."] .. "|r")
        elseif self:IsMasterLooter() and self.db.config.collectAll then
            local who = self.db.config.collector
            p.statusSub:SetText(who and L("Alles einsammeln: Items gehen an %s, Gewinner bekommen sie per Handel.", who)
                or L["Alles einsammeln: Items kommen in deine Taschen, Gewinner bekommen sie per Handel."])
        elseif self:IsMasterLooter() then
            p.statusSub:SetText(self.db.config.autoAward and L["„Alle starten“ – Gewinner bekommen ihr Item automatisch."]
                or L["„Alle starten“ → Gewinner steht fest → „An …“ klicken."])
        else
            p.statusSub:SetText(H.warn .. L["Du bist nicht Plündermeister.|r Loot erscheint nur beim Plündermeister."])
        end
        p.timeBar:Hide()
        p.stripe:SetVertexColor(unpack(C.line))
    end
    p.btnCancel:SetEnabled(a ~= nil or r ~= nil or #self.queue > 0)
    p.btnFinish:SetEnabled(r ~= nil)
    local open = 0
    for _, e in ipairs(self.lootItems) do
        if e.status == "offen" and not e.winner and not e.awarded and not e.looted and not e.belowThreshold and not e.held then open = open + 1 end
    end
    p.btnAll:SetEnabled(open > 0)
    p.btnAll:SetText(open > 1 and (L["Alle starten ("] .. open .. ")") or L["Alle starten"])
end

local function RefreshLoot()
    local p = pages.loot
    p.autoAward:SetChecked(LC.db.config.autoAward)
    p:PlaceChecks()
    p.autoRollAll:SetChecked(LC.db.config.autoRollAll)
    p.collectAll:SetChecked(LC.db.config.collectAll)
    local paused = LC:IsPaused()
    p.paused:SetChecked(paused)
    p.emptyTitle:SetText(paused and L["Light Council ist aus"] or L["Gerade kein Loot"])
    p.emptySub:SetText(paused and L["Loot läuft normal, bis du das Häkchen entfernst oder die Gruppe verlässt."]
        or L["Dieses Fenster öffnet sich von selbst, sobald du als Plündermeister eine Leiche öffnest."])
    local items = LC.lootItems
    p.empty:SetShown(#items == 0 and not p.voteOpen)
    local busy = LC.active or LC.roll
    for i = 1, math.max(#items, #lootRows) do
        local e = items[i]
        if e then
            local r = GetLootRow(p.list, i)
            r.entry = e
            r.icon.tex:SetTexture(LC:ItemIcon(e.itemID))
            LC:FixEntryLink(e)
            local quality = e.quality
            if not quality then
                local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
                quality = select(3, getInfo(e.itemID))
            end
            local qc = T:QualityColor(quality)
            r.icon:SetBackdropBorderColor(qc[1], qc[2], qc[3], 1)
            r.link:SetText(e.link)

            local res = e.test and e.testReservers or LC:ActiveReservers(e.itemID)
            -- Reservierer mit der Zahl ihrer Items in dieser Raid-ID (Fairness)
            local names = {}
            local winners = (e.test or e.winner) and {} or LC:ItemWinners(e.itemID)
            for _, x in ipairs(res) do
                local n = (not e.test) and LC:RaidLootCount(x.name) or 0
                names[#names + 1] = x.name .. ((n > 0) and (H.muted .. " (" .. n .. ")|r") or "")
                    .. (LC:HasWonItem(x.name, e.itemID, winners) and (H.warn .. L[" (hat es schon)"] .. "|r") or "")
            end
            local info = (#names > 0) and table.concat(names, ", ") or L["Keine Reservierung – freies Würfeln"]
            r.info:SetText(info)

            local st = e.status or "offen"
            local other = e.holder and not LC:IsMe(e.holder)   -- Item liegt bei einem anderen Sammler
            if e.awarded then st = H.good .. "✓ " .. L("bei %s", e.winner or "?") .. "|r"
            elseif e.pending then st = H.warn .. L["wird übergeben …"] .. "|r"
            elseif e.giveFailed and e.bagReady then st = H.warn .. L["Platz frei – erneut übergeben"] .. "|r"
            elseif e.giveFailed then st = H.bad .. "✗ " .. L["Übergabe fehlgeschlagen"] .. "|r"
            elseif e.otherCorpse then st = H.warn .. L["andere Leiche öffnen"] .. "|r"
            elseif e.inBags and e.winner and other then st = H.warn .. L("%s handelt an %s", (e.holder or "?"):match("^(%S+)"), (e.winner or "?"):match("^(%S+)")) .. "|r"
            elseif e.inBags and e.winner then st = H.warn .. L("handeln an %s", (e.winner or "?"):match("^(%S+)")) .. "|r"
            elseif e.inBags and other then st = H.accentLt .. L("bei %s", (e.holder or "?"):match("^(%S+)")) .. "|r"
            elseif e.inBags then st = H.accentLt .. L["in Verwahrung"] .. "|r"
            elseif e.held then st = H.warn .. L("wartet auf %s", (e.held[1] or "?"):match("^(%S+)") .. ((#e.held > 1) and " …" or "")) .. "|r"
            elseif e.belowThreshold and not e.winner then st = L["unter Plündergrenze"]
            elseif e.looted then st = L["nicht mehr im Loot"]
            elseif e.winner and e.dupe then st = H.warn .. L["hat es schon!"] .. "|r"
            elseif e.winner then st = H.accentLt .. L["Gewinner|r"]
            elseif st == "offen" then st = ""
            else st = L[st] end
            if e.isCouncil and st == "" then st = H.muted .. L["Council-Item|r"] end
            r.state:SetText(st)

            -- Aktionen: Starten / Würfeln
            local canStart = not busy and not e.awarded and not e.looted and not e.otherCorpse and (e.status == "offen" or e.winner ~= nil)
            local start = { ok = canStart, run = function()
                if e.held then LC:RollAnyway(e) else LC:Enqueue(e) end
            end }
            if e.held then
                start.label = L["Trotzdem würfeln"]
                start.tip = L("Wartet auf %s (offline). Klick: nicht mehr warten und mit den Anwesenden auswürfeln.", table.concat(e.held, ", "))
            elseif e.winner and not e.awarded then
                start.label = L["Neu starten"]
                start.tip = L["Startet Abstimmung bzw. Würfeln für dieses Item noch einmal."]
            else
                start.label = e.isCouncil and L["Council starten"] or L["Würfeln lassen"]
                start.tip = e.isCouncil
                    and L["Der Council bekommt ein Popup und entscheidet, wer würfeln darf. Danach wird automatisch gewürfelt."]
                    or L["Sagt im Raid an, wer würfeln darf (die Reservierer), und wertet die Würfe aus."]
            end

            -- Aktion: Vergeben (voller Name, damit bei gleichen Vornamen klar ist, wer das Item bekommt)
            local award = { title = L["Vergeben"], run = function()
                if e.held and not e.inBags and not e.winner then
                    LC:TakeIntoBags(e)                 -- Reservierer offline: selbst nehmen, später verteilen
                elseif e.inBags and e.winner and not e.awarded then
                    LC:MarkAwarded(e, e.winner)        -- Handel nicht erkannt: von Hand verbuchen
                else
                    LC:AwardLoot(e)
                end
            end }
            if e.awarded or not e.winner then
                award.label = L["Vergeben"]
            elseif e.giveFailed then
                award.label = L["Erneut: "] .. e.winner
            else
                award.label = L["An "] .. e.winner
            end
            award.tip = (e.giveFailed and (L("Letzter Versuch: %s.", e.giveFailed) .. " ") or "")
                .. (e.winner and (L["Gibt das Item per Plündermeister direkt an "] .. e.winner .. ".") or L["Wird aktiv, sobald ein Gewinner feststeht."])
            if e.belowThreshold then
                award.tip = L["Liegt unter der Plündergrenze: Das Spiel lässt es nicht per Plündermeister zuteilen. Der Gewinner plündert es selbst, oder du senkst die Grenze."]
            end
            award.ok = e.winner ~= nil and not e.awarded and not e.looted and not e.pending and not e.otherCorpse and not e.belowThreshold
            -- Verwahrung: wartendes Item selbst nehmen bzw. Handel von Hand verbuchen
            if e.held and not e.inBags and not e.winner then
                award.label, award.title = L["Selbst nehmen"], L["Selbst nehmen"]
                award.tip = L["Nimmt das Item in deine Taschen, damit du nicht an der Leiche warten musst. Es zählt nicht als deins: Gewürfelt wird, sobald der Reservierer zurück ist – dann handelst du es dem Gewinner (innerhalb von 2 Stunden)."]
                award.ok = LC:IsMasterLooter() and not e.looted and not e.otherCorpse and not e.belowThreshold and not e.taking
            elseif e.inBags and e.winner and not e.awarded then
                award.label, award.title = L["Gehandelt ✓"], L["Gehandelt ✓"]
                award.tip = other and L("%s soll das Item an %s handeln. Mit Light Council wird der Handel gemeldet und verbucht. Klick nur, falls das nicht geklappt hat: verbucht es von Hand.", e.holder, e.winner)
                    or L("Handel das Item an %s – das Addon erkennt den Handel und verbucht ihn. Klick nur, falls das nicht geklappt hat: verbucht es von Hand.", e.winner)
                award.ok = true
            elseif e.inBags then
                award.label = L["in Verwahrung"]
                award.tip = e.held and L["Das Item liegt in deinen Taschen. Gewürfelt wird, sobald der Reservierer zurück ist (oder „Trotzdem würfeln“)."]
                    or (other and L("Das Item liegt bei %s. Lass würfeln, dann wird es dem Gewinner gehandelt (innerhalb von 2 Stunden).", e.holder))
                    or L["Das Item liegt in deinen Taschen. Lass würfeln, dann handelst du es dem Gewinner (innerhalb von 2 Stunden)."]
                award.ok = false
            end

            -- Hauptknopf: der nächste sinnvolle Schritt
            local main
            if e.held and not e.winner then main = start
            elseif award.ok then main = award
            elseif canStart and not e.winner then main = start
            else main = award end
            r.mainAction = main
            r.btnMain:SetText(main.label)
            r.btnMain.tooltipTitle = main.title or main.label
            r.btnMain.tooltip = main.tip
            r.btnMain:SetWidth(math.max(100, math.min(150, math.ceil(r.btnMain:GetFontString():GetStringWidth()) + 24)))
            r.btnMain:SetEnabled(main.ok and true or false)

            -- „…“-Menü: alles andere
            local menu = {}
            if main ~= start and (canStart or e.winner) then
                menu[#menu + 1] = { text = start.label, disabled = not canStart, func = start.run }
            end
            if main ~= award and award.ok then
                menu[#menu + 1] = { text = award.label, func = award.run }
            end
            -- Entzaubern: jederzeit, solange das Item nicht vergeben ist und nicht gerade dafür abgestimmt/gewürfelt wird
            -- (auch nach einer Würfelrunde, z. B. wenn der Gewinner es nicht braucht)
            local test = e.test
            local running = (LC.active and LC.active.entry == e) or (LC.roll and LC.roll.entry == e)
            local deOK = not test and LC:IsMasterLooter() and not e.awarded and not e.pending and not e.de
                and not e.looted and not e.otherCorpse and not e.belowThreshold and not running
            local ench = LC.db.config.enchanter
            r.btnDE:SetShown(not e.awarded and not e.de and (test or LC:IsMasterLooter()))
            r.btnDE:SetEnabled(deOK)
            r.btnDE.tooltipTitle = L["Entzaubern"]
            if test then
                r.btnDE.tooltip = L["Im Testlauf nicht möglich – die Test-Items liegen in keiner Leiche."]
            elseif running then
                r.btnDE.tooltip = L["Erst möglich, wenn die Abstimmung bzw. Würfelrunde für dieses Item vorbei ist."]
            else
                r.btnDE.tooltip = (ench and ench ~= "") and L("Gibt das Item an %s zum Entzaubern. Zählt nicht als Loot eines Spielers; die Splitter landen im Protokoll. Shift-Klick: Entzauberer ändern.", ench)
                    or L["Gibt das Item zum Entzaubern weiter – beim ersten Klick fragt das Addon, wer entzaubert. Zählt nicht als Loot eines Spielers."]
            end
            -- im Testlauf sichtbar, aber ausgegraut (Test-Items liegen in keiner Leiche)
            do
                local NT = test and ("  " .. L["(nicht im Test)"]) or ""
                if #menu > 0 then menu[#menu + 1] = { text = "-" } end
                menu[#menu + 1] = { text = L["Council-Item"] .. NT, checked = e.isCouncil,
                    disabled = test or busy or e.awarded or e.status == "wartet",
                    func = function()
                        LC:SetCouncilItem(e.itemID, not e.isCouncil)
                        LC:RefreshUI()
                    end }
                if LC:CanManageLoot() then
                    menu[#menu + 1] = { text = L["Ignorieren"] .. NT, color = C.bad,
                        disabled = test or not (e.status == "offen" and not e.winner and not e.awarded and not e.pending),
                        func = function()
                            LC:SetBlacklisted(e.itemID, true)
                            LC:Print(L("%s wird künftig ignoriert (Blacklist). Zurücknehmen unter Mein Gear → Council-Items → Ignorierte Items.", e.link))
                            if not e.awarded and not e.winner then
                                for k, x in ipairs(LC.lootItems) do if x == e then table.remove(LC.lootItems, k) break end end
                            end
                            LC:RefreshUI()
                        end }
                end
            end
            r.menu = menu
            r.btnMore:SetEnabled(#menu > 0)
            r:Show()
        elseif lootRows[i] then
            lootRows[i].entry = nil
            lootRows[i]:Hide()
        end
    end
    p.list:SetHeight(math.max(1, #items * ROW_H))
    -- Council-Auswahl nur bei mehreren Councils (hier statt im Status-Takt: die Gruppe zu durchsuchen kostet)
    local multi = #LC:GetCouncils() > 1
    p.btnCouncil:SetShown(multi)
    if multi then
        local _, idx = LC:ActiveCouncil()
        p.btnCouncil:SetText(L("Council: %d", idx or 1) .. (LC.councilChoice and "" or (H.muted .. " (auto)|r")))
    end
    LC:UpdateLootStatus()
end


U.CreateLootPage, U.RefreshLoot = CreateLootPage, RefreshLoot
