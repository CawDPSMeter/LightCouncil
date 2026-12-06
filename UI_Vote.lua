-- Light Council – Council-Abstimmung als Panel auf der Loot-Seite des Hauptfensters
-- (früher ein eigenes Fenster; jetzt gibt es nur noch Hauptfenster + Raider-Fenster)
local _, LC = ...
local L = LC.L
local T = LC.T
local C = T.C
local H = T.HEX

local frame
local rows = {}
local W            -- Breite = Inhaltsbreite des Hauptfensters (beim Bauen gesetzt)
local PAD = 14
local ROW_H = 30
local LIST_TOP = 74
local SHOW_ROWS = 4   -- weitere Spieler hinter „+ N weitere“
-- „Set“ und „Angelegt“ stehen im Tooltip der Zeile (Maus über den Spieler)
local COL = { name = 34, score = 250, att = 340, parse = 405, eng = 465, last = 530 }

local function Val(v, suffix)
    if v == nil then return H.muted .. L["–|r"] end
    return tostring(v) .. (suffix or "")
end

local function LootPage()
    local _, pages = LC:EnsureMainFrame()
    return pages and pages.loot
end

-- Neue Ausrüstungsdaten: stehen im Tooltip, der beim nächsten Drüberfahren neu gebaut wird
function LC:RefreshVoteEquipped() end

local function CreateVoteFrame(page)
    W = LC.UI.CW
    frame = CreateFrame("Frame", nil, page, "BackdropTemplate")
    T:Skin(frame, C.panel, C.line)
    frame:SetPoint("TOPLEFT", 0, -page.listY)
    frame:SetWidth(W)
    frame:Hide()
    local stripe = frame:CreateTexture(nil, "ARTWORK")
    stripe:SetTexture(T.WHITE)
    stripe:SetPoint("TOPLEFT", 1, -1)
    stripe:SetPoint("BOTTOMLEFT", 1, 1)
    stripe:SetWidth(3)
    stripe:SetVertexColor(C.accent[1], C.accent[2], C.accent[3])

    -- Kopf: Item, Zeitleiste, Mehrheit
    frame.icon = T:Icon(frame, 32)
    frame.icon:SetPoint("TOPLEFT", PAD, -12)
    frame.itemBtn = CreateFrame("Button", nil, frame)
    frame.itemBtn:SetPoint("TOPLEFT", PAD + 42, -12)
    frame.itemBtn:SetSize(W - 2 * PAD - 300, 16)
    frame.itemText = T:Text(frame.itemBtn, 13, C.text)
    frame.itemText:SetPoint("LEFT")
    frame.itemText:SetWidth(W - 2 * PAD - 300)
    frame.itemText:SetWordWrap(false)
    frame.itemBtn:SetScript("OnEnter", function(self)
        local s = LC.voteSession
        if s and s.link and s.link:find("|H") then
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetHyperlink(s.link)
            GameTooltip:Show()
        end
    end)
    frame.itemBtn:SetScript("OnLeave", GameTooltip_Hide)
    -- „Mehrheit 2 von 3 · Score nur für den Council sichtbar“ (Name bleibt subtitle für Session.lua)
    frame.subtitle = T:Text(frame, 11, C.muted, "RIGHT")
    frame.subtitle:SetPoint("TOPRIGHT", -PAD, -13)
    frame.subtitle:SetWidth(290)
    frame.subtitle:SetWordWrap(false)

    frame.timer = T:Bar(frame, 4)
    frame.timer:SetPoint("TOPLEFT", PAD + 42, -36)
    frame.timer:SetPoint("TOPRIGHT", -PAD - 70, -36)
    frame.timeText = T:Text(frame, 11, C.accentLt, "RIGHT")
    frame.timeText:SetPoint("RIGHT", frame.timer, "RIGHT", 64, 0)
    frame.timeText:SetWidth(60)

    -- Spaltenköpfe
    local function Head(text, x)
        local t = T:Text(frame, 10, C.muted)
        t:SetPoint("TOPLEFT", PAD + x, -58)
        t:SetText(text)
    end
    Head(L["SPIELER"], COL.name)
    Head(L["SCORE"], COL.score)
    Head(L["ANW."], COL.att)
    Head(L["PARSE"], COL.parse)
    Head(L["ENG."], COL.eng)
    Head(L["LETZTES ITEM"], COL.last)
    local line = T:Line(frame, C.line)
    line:SetPoint("TOPLEFT", PAD, -LIST_TOP + 3)
    line:SetPoint("TOPRIGHT", -PAD, -LIST_TOP + 3)

    -- weitere Spieler aufklappen
    frame.more = T:Button(frame, "", 200, 22, "ghost", function()
        frame.expanded = true
        if LC.voteSession then LC:ShowVoteFrame(LC.voteSession, true) end
    end)
    frame.more:GetFontString():SetTextColor(C.muted[1], C.muted[2], C.muted[3])

    -- Begründung + Entscheidung in einer Zeile
    local bw = 110
    frame.reason = T:Input(frame, W - 2 * PAD - 3 * (bw + 6), 28)
    frame.reason:SetMaxLetters(120)
    frame.reason:SetPlaceholder(L["Begründung (wird im Protokoll gespeichert)"])
    local function Decision(label, tip, decision, style)
        local b = T:Button(frame, label, bw, 28, style, function() LC:VoteButtonClicked(decision) end)
        b.tooltipTitle = label
        b.tooltip = tip
        return b
    end
    frame.btnOpen = Decision(L["Freigeben"], L["Alle berechtigten Reservierer würfeln."], "OPEN", "primary")
    frame.btnLimit = Decision(L["Eingrenzen"], L["Nur die angehakten Spieler würfeln."], "LIMIT", "default")
    frame.btnSkip = Decision(L["Aussetzen"], L["Der angehakte Spieler (genau einer) setzt bei diesem Item diese Woche aus."], "SKIP", "default")
    frame.btnOpen:SetPoint("LEFT", frame.reason, "RIGHT", 6, 0)
    frame.btnLimit:SetPoint("LEFT", frame.btnOpen, "RIGHT", 6, 0)
    frame.btnSkip:SetPoint("LEFT", frame.btnLimit, "RIGHT", 6, 0)

    frame.status = T:Text(frame, 11, C.text, "LEFT")
    frame.status:SetWidth(W - 2 * PAD)

    frame:SetScript("OnUpdate", function(self, elapsed)
        self.acc = (self.acc or 0) + elapsed
        if self.acc < 0.05 then return end
        self.acc = 0
        local s = LC.voteSession
        if not s or not s.expires then return end
        local left = math.max(0, s.expires - GetTime())
        self.timer.bar:SetMinMaxValues(0, s.timeout)
        self.timer.bar:SetValue(left)
        local c = (left <= 10 and not s.ended) and C.bad or C.accent
        self.timer.bar:SetStatusBarColor(c[1], c[2], c[3])
        if s.ended then
            self.timeText:SetText(L["beendet"])
        else
            self.timeText:SetText(string.format(L["%d Sek."], math.ceil(left)))
            if left <= 0 and not s.voted and not s.recused and not self.expiredShown then
                self.expiredShown = true
                LC:UpdateVoteFrame()
            end
        end
    end)
end

local function GetRow(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Button", nil, frame, "BackdropTemplate")
    r:SetSize(W - 2 * PAD, ROW_H - 2)
    LC.UI.FlatRow(r, 1)   -- keine Streifen, nur feine Trennlinien
    r.check = T:Check(r, nil, 16)
    r.check:SetPoint("LEFT", 10, 0)
    r.name = T:Text(r, 12, C.text)
    r.name:SetPoint("LEFT", COL.name, 0)
    r.name:SetWidth(150)
    r.name:SetWordWrap(false)
    r.badge = T:Badge(r)
    r.badge:SetPoint("LEFT", r.name, "LEFT", 0, 0)
    r.score = T:Text(r, 13, C.text)
    r.score:SetPoint("LEFT", COL.score, 0)
    r.scoreBar = T:Bar(r, 4)
    r.scoreBar:SetPoint("LEFT", COL.score + 30, 0)
    r.scoreBar:SetWidth(46)
    r.scoreBar.bar:SetMinMaxValues(0, 100)
    r.att = T:Text(r, 11, C.text)
    r.att:SetPoint("LEFT", COL.att, 0)
    r.parse = T:Text(r, 11, C.text)
    r.parse:SetPoint("LEFT", COL.parse, 0)
    r.eng = T:Text(r, 11, C.text)
    r.eng:SetPoint("LEFT", COL.eng, 0)
    r.last = T:Text(r, 11, C.text)
    r.last:SetPoint("LEFT", COL.last, 0)
    r.last:SetWidth(W - 2 * PAD - COL.last - 8)
    r.last:SetWordWrap(false)
    -- Klick auf die Zeile setzt/entfernt das Häkchen
    r:SetScript("OnClick", function(self)
        if self.check:IsEnabled() then self.check:SetChecked(not self.check:GetChecked()) end
    end)
    -- Maus drüber: Gear-Set, angelegtes Item im Slot und die letzten Items
    r:SetScript("OnEnter", function(self)
        if not self.candidate then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.candidate.name, 1, 1, 1)
        local itemID = LC.voteSession and LC.voteSession.itemID
        local setText = LC:GearSetRankText(self.candidate.name, itemID)
        if setText and setText ~= "" then GameTooltip:AddLine(L["Gear-Set: "] .. setText, 1, 1, 1) end
        LC:AddGearSetTooltip(GameTooltip, self.candidate.name, itemID)
        LC:AddEquippedTooltip(GameTooltip, self.candidate.name, itemID)
        LC:AddLootTooltip(GameTooltip, self.candidate.name, 6)
        GameTooltip:Show()
    end)
    r:SetScript("OnLeave", GameTooltip_Hide)
    rows[i] = r
    return r
end

-- Hauptfenster auf der Loot-Seite öffnen – im Kampf erst danach
local waitFrame
local function OpenMainForVote()
    local main = _G.LightCouncilMainFrame
    if UnitAffectingCombat("player") then
        if not waitFrame then
            waitFrame = CreateFrame("Frame")
            waitFrame:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                local s = LC.voteSession
                if s and not s.ended and frame and frame.sid == s.sid then OpenMainForVote() end
            end)
        end
        waitFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
        LC:Print(L["Council-Abstimmung läuft – das Fenster öffnet sich nach dem Kampf (oder jetzt mit /lc)."])
        return
    end
    if not (main and main:IsShown()) then frame.autoOpened = true end
    LC:ShowMainFrame("loot")
end

-- keep = true: dieselbe Abstimmung nur neu aufbauen (Spielerliste kam später) – Eingaben bleiben erhalten
function LC:ShowVoteFrame(s, keep)
    local page = LootPage()
    if not page then return end
    if not frame then CreateVoteFrame(page) end
    local keepChecks
    local same = keep and frame.sid == s.sid and frame:IsShown()
    if same then
        keepChecks = {}
        for _, r in ipairs(rows) do
            if r.candidate and r.check:GetChecked() then keepChecks[r.candidate.name] = true end
        end
    else
        frame.expiredShown = nil
        frame.expanded = nil
        frame.autoOpened = nil
        frame.reason:SetText("")
        frame.status:SetText("")
    end
    frame.sid = s.sid
    frame.subtitle:SetText(string.format(L["Mehrheit %d von %d  ·  Score nur für den Council sichtbar"], s.need or 2, s.size or 3))
    local link = s.link or (L["Item #"] .. tostring(s.itemID))
    frame.itemText:SetText(link)
    frame.icon.tex:SetTexture(self:ItemIcon(s.itemID))
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local _, _, quality = getInfo(s.itemID or 0)
    local qc = T:QualityColor(quality)
    frame.icon:SetBackdropBorderColor(qc[1], qc[2], qc[3], 1)

    local n = #s.candidates
    -- bei vielen Kandidaten nur die ersten zeigen (ein Spieler mehr lohnt das Einklappen nicht)
    local shown = (frame.expanded or n <= SHOW_ROWS + 1) and n or SHOW_ROWS
    for i = 1, math.max(n, #rows) do
        local c = s.candidates[i]
        if c and i <= shown then
            local r = GetRow(i)
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", PAD, -LIST_TOP - (i - 1) * ROW_H)
            r.check:SetChecked(keepChecks and keepChecks[c.name] or false)
            local flags = c.flags or ""
            local eligible = flags:find("E") ~= nil
            r.name:SetText(c.name)
            local nc = eligible and C.text or C.muted
            r.name:SetTextColor(nc[1], nc[2], nc[3])
            -- Etikett rechts neben dem Namen
            local tag, tagColor
            if flags:find("A") then tag, tagColor = L["ABWESEND"], { 0.35, 0.12, 0.16 }
            elseif flags:find("S") then tag, tagColor = L["SETZT AUS"], { 0.35, 0.12, 0.16 }
            elseif flags:find("C") then
                if eligible then tag, tagColor = L["CD IGNORIERT"], { 0.40, 0.26, 0.08 }
                else tag, tagColor = L["LOOT-CD"], { 0.40, 0.26, 0.08 } end
            end
            r.badge:ClearAllPoints()
            r.badge:SetPoint("LEFT", r.name, "LEFT", math.min(r.name:GetStringWidth(), 150) + 8, 0)
            r.badge:Set(tag, tagColor)

            local sc = T:ScoreColor(c.score)
            r.score:SetText(Val(c.score))
            r.score:SetTextColor(sc[1], sc[2], sc[3])
            r.scoreBar:SetShown(c.score ~= nil)
            r.scoreBar.bar:SetValue(c.score or 0)
            r.scoreBar.bar:SetStatusBarColor(sc[1], sc[2], sc[3])
            r.att:SetText(Val(c.att, "%"))
            r.parse:SetText(Val(c.parse))
            r.eng:SetText(Val(c.eng, "/5"))
            -- Letztes Item: Council-Items lila hervorgehoben, dazu Items in dieser Raid-ID
            local loot = self:GetPlayerLoot(c.name)
            local last = loot[1]
            local nRaid = self:RaidLootCount(c.name)
            local fair = tonumber(self.db.config.fairLimit) or 0
            local raidTxt = (nRaid > 0) and (((fair > 0 and nRaid >= fair) and H.warn or H.accentLt) .. L("%d× Raid-ID", nRaid) .. "|r  ") or ""
            if last then
                r.last:SetText(raidTxt .. (last.council and (H.accentLt .. L["Council|r "]) or "") .. self:AgoText(last.time))
            else
                r.last:SetText(raidTxt .. H.muted .. L["noch keins|r"])
            end
            r.candidate = c
            r:SetAlpha(eligible and 1 or 0.6)
            r:Show()
        elseif rows[i] then
            rows[i].candidate = nil
            rows[i].check:SetChecked(false)
            rows[i]:Hide()
        end
    end

    local y = LIST_TOP + shown * ROW_H
    if shown < n then
        local rest = {}
        for i = shown + 1, n do rest[#rest + 1] = (s.candidates[i].name:match("^(%S+)")) or s.candidates[i].name end
        frame.more:SetText(L("+ %d weitere (%s)", n - shown, table.concat(rest, ", ")))
        frame.more:SetWidth(math.min(W - 2 * PAD, math.ceil(frame.more:GetFontString():GetStringWidth()) + 24))
        frame.more:ClearAllPoints()
        frame.more:SetPoint("TOPLEFT", PAD, -y - 2)
        frame.more:Show()
        y = y + 26
    else
        frame.more:Hide()
    end
    y = y + 10
    frame.reason:ClearAllPoints()
    frame.reason:SetPoint("TOPLEFT", PAD, -y)
    y = y + 28 + 8
    frame.status:ClearAllPoints()
    frame.status:SetPoint("TOPLEFT", PAD, -y)
    frame:SetHeight(y + 34)   -- Platz für einen zweizeiligen Hinweis

    frame:Show()
    page:SetVoteHeight(frame:GetHeight())
    self:UpdateVoteFrame()
    if not same then OpenMainForVote() end
end

function LC:UpdateVoteFrame()
    if not frame or not frame:IsShown() then return end
    local s = self.voteSession
    if not s then return end
    local canVote = not s.voted and not s.recused and not s.ended and (not s.expires or GetTime() <= s.expires)
    frame.btnOpen:SetEnabled(canVote)
    frame.btnLimit:SetEnabled(canVote)
    frame.btnSkip:SetEnabled(canVote)
    frame.reason:SetEnabled(canVote)
    frame.reason:SetAlpha(canVote and 1 or 0.5)
    for _, r in ipairs(rows) do
        if r.candidate then
            r.check:SetEnabled(canVote and (r.candidate.flags or ""):find("E") ~= nil)
        end
    end

    if s.ended then
        frame.status:SetText(H.good .. L["Ergebnis:|r "] .. (s.result or ""))
    elseif s.recused then
        frame.status:SetText(H.warn .. L["Du hast dieses Item selbst reserviert – du stimmst nicht ab.|r"])
    elseif s.voted then
        local v = s.myVote
        local txt = L[self.DECISION_LABEL[v.decision] or v.decision]
        if #v.names > 0 then txt = txt .. " (" .. table.concat(v.names, ", ") .. ")" end
        frame.status:SetText(L["Deine Stimme: "] .. H.accentLt .. txt .. L["|r  ·  warte auf die anderen …"])
    elseif s.expires and GetTime() > s.expires then
        frame.status:SetText(H.bad .. L["Zeit abgelaufen.|r"])
    else
        frame.status:SetText(H.muted .. L["Spieler anhaken für „Eingrenzen“ (mehrere) oder „Aussetzen“ (genau einer). Maus über einen Spieler zeigt seine letzten Items.|r"])
    end
end

function LC:VoteButtonClicked(decision)
    local names = {}
    if decision ~= "OPEN" then
        for _, r in ipairs(rows) do
            if r:IsShown() and r.candidate and r.check:GetChecked() then
                names[#names + 1] = r.candidate.name
            end
        end
    end
    local ok, err = self:SubmitVote(decision, names, frame.reason:GetText())
    if not ok then
        frame.status:SetText(H.bad .. (err or L["Fehler"]) .. "|r")
        return
    end
    frame.reason:ClearFocus()
    self:UpdateVoteFrame()
end

-- Abstimmung vorbei: Panel zuklappen; war das Hauptfenster nur dafür aufgegangen und liegt kein Loot, wieder schließen
function LC:HideVoteFrame()
    if not frame then return end
    frame:Hide()
    if waitFrame then waitFrame:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    local page = LootPage()
    if page then page:SetVoteHeight(0) end
    local main = _G.LightCouncilMainFrame
    if frame.autoOpened and main and main:IsShown() and #(self.lootItems or {}) == 0 then main:Hide() end
    frame.autoOpened = nil
    self:RefreshUI()
end
