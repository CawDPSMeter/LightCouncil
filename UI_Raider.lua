-- Light Council – Fenster für Raider: Loot-Übersicht mit Würfel-Knopf und Hinweis bei Ausschluss
local _, LC = ...
local L = LC.L
local T = LC.T
local C = T.C
local H = T.HEX

local W = 600
local PAD = 10
local ROW_H = 56
local STATE_W = 150                            -- Zustand oben rechts ("vergeben", "Dein Wurf: 87")
local TEXT_X = 44                              -- Text rechts neben dem Icon
local TEXT_W = W - 2 * PAD - TEXT_X - STATE_W - 16   -- Itemname und Reservierer (wird beim Würfeln angepasst)
local frame, notice
local rows = {}

------------------------------------------------------------------------
-- Loot-Fenster
------------------------------------------------------------------------
local function CreateRaidFrame()
    frame = T:Window("LightCouncilRaidFrame", W, 200, L["Loot"])
    frame:ClearAllPoints()
    frame:SetPoint("RIGHT", UIParent, "RIGHT", -220, 40)
    frame:SetFrameStrata("MEDIUM")
    frame.absScale = LC.db.config.raidScale or 0.85   -- eigene Größe (Einstellungen → Würfelfenster)

    frame.hint = T:Text(frame, 10, C.muted)
    frame.hint:SetPoint("BOTTOMLEFT", PAD, 10)
    frame.hint:SetWidth(W - 2 * PAD)

    frame:SetScript("OnUpdate", function(self, elapsed)
        self.acc = (self.acc or 0) + elapsed
        if self.acc < 0.25 then return end
        self.acc = 0
        local R = LC.raid
        if R and R.activeIdx then LC:RefreshRaidFrame() end
    end)
end

local function GetRow(i)
    if rows[i] then return rows[i] end
    local r = CreateFrame("Frame", nil, frame, "BackdropTemplate")
    r:SetSize(W - 2 * PAD, ROW_H - 6)
    LC.UI.FlatRow(r)

    r.icon = T:Icon(r, 30)
    r.icon:SetPoint("TOPLEFT", 6, -6)

    r.linkBtn = CreateFrame("Button", nil, r)
    r.linkBtn:SetPoint("TOPLEFT", TEXT_X, -6)
    r.linkBtn:SetSize(TEXT_W, 30)   -- deckt Itemname und Reservierer-Zeile ab (Tooltip)
    r.link = T:Text(r.linkBtn, 12, C.text)
    r.link:SetPoint("TOPLEFT")
    r.link:SetWidth(TEXT_W)
    r.link:SetWordWrap(false)
    r.linkBtn:SetScript("OnEnter", function(self)
        if r.itemID then
            GameTooltip:SetOwner(self, "ANCHOR_LEFT")
            GameTooltip:SetItemByID(r.itemID)
            -- Alle Reservierer, falls die Zeile zu kurz ist
            local it = r.it
            if it and it.reservers and #it.reservers > 0 then
                GameTooltip:AddLine(" ")
                GameTooltip:AddLine(L["Reserviert ("] .. #it.reservers .. "):", 0.7, 0.55, 1)
                GameTooltip:AddLine(table.concat(it.reservers, ", "), 1, 1, 1, true)
            end
            GameTooltip:Show()
        end
    end)
    r.linkBtn:SetScript("OnLeave", GameTooltip_Hide)

    r.who = T:Text(r, 10, C.muted)
    r.who:SetPoint("TOPLEFT", TEXT_X, -22)
    r.who:SetWidth(TEXT_W)
    r.who:SetWordWrap(false)

    r.rolls = T:Text(r, 10, C.text)
    r.rolls:SetPoint("BOTTOMLEFT", TEXT_X, 6)
    r.rolls:SetWidth(W - 2 * PAD - TEXT_X - 8)
    r.rolls:SetWordWrap(false)

    r.btn = T:Button(r, L["Würfeln"], 92, 22, "primary", function() LC:RaidRoll(r.idx) end)
    r.btn:SetPoint("TOPRIGHT", -6, -6)
    -- Beim freien Würfeln: Off Spec (/roll 99) links neben "Main Spec"
    r.btnOS = T:Button(r, L["Off Spec"], 74, 22, "default", function() LC:RaidRoll(r.idx, true) end)
    r.btnOS:SetPoint("RIGHT", r.btn, "LEFT", -4, 0)
    -- Passen: will das Item nicht – das Fenster bleibt offen, die Runde kann früher enden
    r.btnPass = T:Button(r, L["Passen"], 64, 22, "ghost", function() LC:RaidPass(r.idx) end)
    r.btnPass.tooltipTitle = L["Passen"]
    r.btnPass.tooltip = L["Du willst das Item nicht. Der Plündermeister bekommt Bescheid; sobald alle gewürfelt oder gepasst haben, endet die Runde."]
    r.btnPass:Hide()
    r.btnOS.tooltipTitle = L["Off Spec"]
    r.btnOS.tooltip = L["Würfelt /roll 99. Off Spec zählt nur, wenn niemand für Main Spec würfelt."]
    r.btnOS:Hide()
    -- Gewinner, dessen Item nicht übergeben werden konnte: wieder Platz melden
    r.btnBag = T:Button(r, L["Platz frei"], 92, 22, "primary", function() LC:RaidBagReady(r.idx) end)
    r.btnBag:SetPoint("TOPRIGHT", -6, -6)
    r.btnBag.tooltipTitle = L["Platz frei"]
    r.btnBag.tooltip = L["Meldet dem Plündermeister, dass du wieder Platz in den Taschen hast. Das Item wird dann erneut übergeben."]
    r.btnBag:Hide()
    r.state = T:Text(r, 11, C.muted, "RIGHT")
    r.state:SetPoint("TOPRIGHT", -8, -8)
    r.state:SetWidth(STATE_W)
    r.state:SetWordWrap(false)

    r.timer = T:Bar(r, 3)
    r.timer:SetPoint("BOTTOMLEFT", 1, 1)
    r.timer:SetPoint("BOTTOMRIGHT", -1, 1)
    r.timer:SetBackdropBorderColor(0, 0, 0, 0)

    rows[i] = r
    return r
end

local function RollsText(it)
    local list = {}
    for _, x in pairs(it.rolls) do list[#list + 1] = x end
    table.sort(list, function(a, b)
        if a.valid ~= b.valid then return a.valid end
        if (a.os and 1 or 0) ~= (b.os and 1 or 0) then return not a.os end   -- Main Spec vor Off Spec
        return a.roll > b.roll
    end)
    local parts = {}
    for i = 1, math.min(8, #list) do
        local x = list[i]
        local col = (not x.valid) and H.muted or ((i == 1) and H.accentLt or "")
        local txt = col .. (x.name:match("^(%S+)") or x.name) .. " " .. x.roll .. (x.os and " OS" or "") .. ((col ~= "") and "|r" or "")
        if not x.valid then txt = txt .. H.muted .. "*|r" end
        parts[#parts + 1] = txt
    end
    return table.concat(parts, "  ·  ")
end

function LC:RefreshRaidFrame()
    if not frame or not frame:IsShown() then return end
    local R = self.raid
    local n = 0
    if R then
        for idx in pairs(R.items) do n = math.max(n, idx) end
    end
    local shown, y, anyOpen = 0, 44, false
    for i = 1, math.max(n, #rows) do
        local it = R and R.items[i]
        local r = rows[i]
        if it then
            r = GetRow(i)
            shown = shown + 1
            -- Erledigt (vergeben, entschieden, niemand gewürfelt, entzaubert): schmale Zeile – außer ich muss noch etwas tun
            local needMe = it.giveFailed and it.winner and self:IsMe(it.winner) and not it.bagSent
            local compact = not needMe and (it.de or it.state == "awarded" or it.state == "done" or it.state == "none" or it.state == "hold")
            if not compact then anyOpen = true end
            local rowH = compact and 26 or ROW_H
            r:ClearAllPoints()
            r:SetPoint("TOPLEFT", PAD, -y)
            r:SetHeight(rowH - 4)
            y = y + rowH
            r.icon:SetSize(compact and 18 or 30, compact and 18 or 30)
            r.icon:ClearAllPoints()
            r.icon:SetPoint("TOPLEFT", 6, compact and -2 or -6)
            r.linkBtn:ClearAllPoints()
            r.linkBtn:SetPoint("TOPLEFT", compact and 30 or TEXT_X, compact and -5 or -6)
            r.linkBtn:SetHeight(compact and 16 or 30)
            r.who:SetShown(not compact)
            r.rolls:SetShown(not compact)
            r.idx, r.itemID, r.it = i, it.itemID, it
            r.icon.tex:SetTexture(self:ItemIcon(it.itemID))
            local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
            local _, _, quality = getInfo(it.itemID)
            local qc = T:QualityColor(quality)
            r.icon:SetBackdropBorderColor(qc[1], qc[2], qc[3], 1)
            r.link:SetText(self:ItemLink(it.itemID) .. (it.council and ("  " .. H.accent .. L["Council|r"]) or ""))

            -- Wer hat reserviert?
            local who
            if it.reservers and #it.reservers > 0 then
                who = H.accentLt .. L["Reserviert:|r "] .. table.concat(it.reservers, ", ")
            else
                who = H.good .. L["Keine Reservierung – jeder darf würfeln|r"]
            end
            -- In meinem Gear-Set? Dann vorne anzeigen (★ = wichtig)
            local mineInfo = (self:IsInMySet(it.itemID) or self:IsUpgradeInMySet(it.itemID)) and self:GearSetRank(self:PlayerName(), it.itemID)
            if mineInfo and mineInfo.inSet then
                who = (mineInfo.important and (self.STAR .. " ") or (mineInfo.upgrade and self.UPGRADE) or "") .. H.good
                    .. (mineInfo.upgrade and L["Upgrade in deinem Set"] or L["In deinem Set"]) .. "|r   " .. who
            end
            r.who:SetText(who)

            -- Zustand
            local canRoll = self:RaidCanRoll(it)
            local free = self:RaidIsFree(it)
            -- Gleichstand: ich muss erneut würfeln – rot statt der Reservierer-Zeile
            if canRoll and it.tie then
                r.who:SetText(H.bad .. L("Gleichstand (%d) – nochmal würfeln!", it.tie) .. "|r")
            end
            r.btn:SetShown(canRoll)
            r.btnOS:SetShown(canRoll and free)
            r.btnPass:SetShown(canRoll)
            r.btnPass:ClearAllPoints()
            r.btnPass:SetPoint("RIGHT", free and r.btnOS or r.btn, "LEFT", -4, 0)
            -- Platz für die Knöpfe rechts: Itemname und Reservierer entsprechend kürzen
            local right = canRoll and (92 + (free and 78 or 0) + 68 + 10) or (STATE_W + 10)
            local textW = W - 2 * PAD - TEXT_X - right
            r.linkBtn:SetWidth(textW)
            r.link:SetWidth(textW)
            r.who:SetWidth(textW)
            r.btn.tooltipTitle = free and L["Main Spec"] or L["Würfeln"]
            r.btn.tooltip = free and L["Würfelt /roll 100 für deine Hauptspezialisierung. Main Spec geht vor Off Spec."] or nil
            local bagBtn = not canRoll and it.state == "done" and it.giveFailed and not it.giveFailedHard
                and it.winner and self:IsMe(it.winner) and not it.bagSent
            r.btnBag:SetShown(bagBtn and true or false)
            r.state:SetShown(not canRoll and not bagBtn)
            local st, sc = "", C.muted
            if it.de then
                st, sc = (it.state == "awarded") and L["Entzaubert"] or L["wird entzaubert"], C.muted
            elseif it.state == "wait" then
                st = L["wartet"]
            elseif it.state == "hold" then
                st, sc = L["wartet auf Spieler"], C.warn
            elseif it.state == "council" then
                st, sc = L["Council entscheidet …"], C.accentLt
            elseif it.state == "prep" or it.state == "roll" then
                if it.passed then
                    st = L["gepasst"]
                elseif it.myRoll then
                    st, sc = L["Dein Wurf: "] .. it.myRoll .. (it.myOS and " (OS)" or ""), C.accentLt
                elseif it.rollPending then
                    st = L["würfelt …"]
                elseif not self:RaidIsAllowed(it) then
                    st = L["nur Berechtigte"]
                end
            elseif it.state == "done" then
                -- Der Name steht unten bei "Gewinner: …" – hier nur der Zustand, damit nichts abgeschnitten wird
                if it.giveFailed and it.winner and self:IsMe(it.winner) then
                    if it.bagSent then st, sc = L["wird erneut übergeben …"], C.warn
                    else st, sc = L["Taschen prüfen!"], C.bad end
                elseif it.winner and self:IsMe(it.winner) then
                    st, sc = L["Gewonnen!"], C.good
                else
                    st, sc = L["entschieden"], C.text
                end
            elseif it.state == "awarded" then
                if it.winner and self:IsMe(it.winner) then
                    st, sc = L["Gehört dir!"], C.good
                else
                    st, sc = L["vergeben"], C.good
                end
            elseif it.state == "none" then
                st = L["niemand gewürfelt"]
            end
            r.state:SetText(st)
            r.state:SetTextColor(sc[1], sc[2], sc[3])

            if it.state == "roll" and it.endsAt then
                local left = math.max(0, it.endsAt - GetTime())
                r.timer.bar:SetMinMaxValues(0, it.seconds or 20)
                r.timer.bar:SetValue(left)
                r.timer:Show()
                if canRoll then r.btn:SetText(string.format(free and L["Main Spec  %d"] or L["Würfeln  %d"], math.ceil(left))) end
            else
                r.timer:Hide()
            end

            -- Würfe (für alle sichtbar)
            local rt = RollsText(it)
            if it.state == "done" or it.state == "awarded" then
                rt = H.good .. L["Gewinner: "] .. (it.winner or "?") .. (it.winRoll and (" (" .. it.winRoll .. (it.winOS and " OS" or "") .. ")") or "") .. "|r" .. ((rt ~= "") and ("   " .. rt) or "")
            elseif rt == "" then
                if it.state == "roll" then
                    if type(it.allowed) == "table" then
                        local l = {}
                        for _, nm in pairs(it.allowed) do l[#l + 1] = nm:match("^(%S+)") end
                        table.sort(l)
                        rt = H.muted .. L["Würfeln dürfen: "] .. table.concat(l, ", ") .. "|r"
                    else
                        rt = H.muted .. L["Alle dürfen würfeln · Main Spec vor Off Spec|r"]
                    end
                else
                    rt = ""
                end
            end
            r.rolls:SetText(rt)
            -- eingeklappt: Gewinner hinter den Itemnamen
            if compact then
                local w = it.winner and (H.good .. (it.winner:match("^(%S+)") or it.winner) .. (it.winRoll and (" (" .. it.winRoll .. ")") or "") .. "|r") or ""
                r.link:SetText(self:ItemLink(it.itemID) .. ((w ~= "") and ("  " .. w) or ""))
                r.timer:Hide()
            end
            -- Hervorheben, wenn ich gerade würfeln darf
            r:FlatMark(canRoll)
            if canRoll and it.tie then T:SetBorder(r, C.bad) end
            r:Show()
        elseif r then
            r:Hide()
        end
    end
    frame.hint:SetText(shown == 0 and L["Noch kein Loot."] or (H.muted .. L["* = nicht berechtigt, Wurf zählt nicht.  Fenster: /lc loot|r"]))
    frame:SetHeight(math.max(y, 44 + ROW_H) + 28)
    -- Alles erledigt: nach 10 Sekunden von selbst schließen (nicht, solange die Maus darauf ist)
    if shown > 0 and not anyOpen then
        if not frame.closeTimer then
            frame.closeTimer = C_Timer.NewTimer(10, function()
                frame.closeTimer = nil
                if frame:IsShown() and not frame:IsMouseOver() then frame:Hide() else LC:RefreshRaidFrame() end
            end)
        end
    elseif frame.closeTimer then
        frame.closeTimer:Cancel()
        frame.closeTimer = nil
    end
end

-- Größe des Würfelfensters geändert (Einstellungen)
function LC:UpdateRaidFrameScale()
    if not frame then return end
    frame.absScale = self.db.config.raidScale or 0.85
    T:ApplyScale(frame)
end

function LC:ShowRaidFrame()
    if not frame then CreateRaidFrame() end
    frame:Show()
    self:RefreshRaidFrame()
end

function LC:ToggleRaidFrame()
    if frame and frame:IsShown() then frame:Hide() else self:ShowRaidFrame() end
end

LC:On("GET_ITEM_INFO_RECEIVED", function(self)
    if frame and frame:IsShown() then self:RefreshRaidFrame() end
end)

------------------------------------------------------------------------
-- Hinweis bei Ausschluss (anonym)
------------------------------------------------------------------------
local KIND_TEXT = {
    SKIP = "Der Council hat entschieden, dass du bei diesem Item diese Woche aussetzt.",
    LIMIT = "Der Council hat die Würfelrunde für dieses Item auf andere Spieler eingegrenzt.",
    CD = "Du hast vor kurzem ein Council-Item gewonnen. Deshalb setzt du bei Council-Items gerade aus (Loot-Cooldown).",
    SIT = "Bei diesem Item setzt du diese Woche bereits aus – so wurde es zuvor vom Council entschieden.",
}

local function CreateNotice()
    notice = T:Window("LightCouncilNoticeFrame", 420, 240, L["Council-Entscheidung"], L["Persönlicher Hinweis – nur du siehst das"])
    notice:ClearAllPoints()
    notice:SetPoint("TOP", UIParent, "TOP", 0, -160)
    notice:SetFrameStrata("DIALOG")

    notice.icon = T:Icon(notice, 40)
    notice.icon:SetPoint("TOPLEFT", 16, -48)
    notice.item = T:Text(notice, 13, C.text)
    notice.item:SetPoint("TOPLEFT", notice.icon, "TOPRIGHT", 12, -2)
    notice.item:SetWidth(330)
    notice.item:SetWordWrap(false)
    notice.head = T:Text(notice, 12, C.warn)
    notice.head:SetPoint("TOPLEFT", notice.item, "BOTTOMLEFT", 0, -5)
    notice.head:SetText(L["Diesmal würfelst du nicht mit."])

    notice.body = T:Text(notice, 12, C.text)
    notice.body:SetPoint("TOPLEFT", 16, -100)
    notice.body:SetWidth(388)

    notice.reasonBox = CreateFrame("Frame", nil, notice, "BackdropTemplate")
    T:Skin(notice.reasonBox, C.bgDark)
    notice.reasonBox:SetPoint("LEFT", 16, 0)
    notice.reasonBox:SetPoint("RIGHT", -16, 0)
    local stripe = notice.reasonBox:CreateTexture(nil, "ARTWORK")
    stripe:SetTexture(T.WHITE)
    stripe:SetPoint("TOPLEFT", 1, -1)
    stripe:SetPoint("BOTTOMLEFT", 1, 1)
    stripe:SetWidth(3)
    stripe:SetVertexColor(unpack(C.accent))
    notice.reasonLabel = T:Text(notice.reasonBox, 10, C.accentLt)
    notice.reasonLabel:SetPoint("TOPLEFT", 12, -8)
    notice.reasonLabel:SetText(L["BEGRÜNDUNG DES COUNCILS"])
    notice.reason = T:Text(notice.reasonBox, 12, C.text)
    notice.reason:SetPoint("TOPLEFT", notice.reasonLabel, "BOTTOMLEFT", 0, -4)
    notice.reason:SetWidth(360)

    notice.foot = T:Text(notice, 10, C.muted)
    notice.foot:SetWidth(388)
    notice.foot:SetText(L["Die Abstimmung ist anonym – du siehst nicht, wer wie gestimmt hat. Bei Fragen wende dich an die Raidleitung."])

    notice.ok = T:Button(notice, L["Verstanden"], 120, 26, "primary", function() notice:Hide() end)
end

function LC:ShowExcludedNotice(itemID, kind, reason)
    if not notice then CreateNotice() end
    notice.icon.tex:SetTexture(self:ItemIcon(itemID))
    notice.item:SetText(self:ItemLink(itemID))
    notice.body:SetText(KIND_TEXT[kind] and L[KIND_TEXT[kind]] or L["Du bist bei diesem Item nicht berechtigt zu würfeln."])

    local y = 100 + notice.body:GetStringHeight() + 12
    local hasReason = reason and reason ~= ""
    notice.reason:SetText(hasReason and ("„" .. reason .. "“") or (H.muted .. L["Der Council hat keine Begründung angegeben.|r"]))
    notice.reasonBox:ClearAllPoints()
    notice.reasonBox:SetPoint("TOPLEFT", 16, -y)
    notice.reasonBox:SetPoint("TOPRIGHT", -16, -y)
    local boxH = 30 + notice.reason:GetStringHeight()
    notice.reasonBox:SetHeight(boxH)
    y = y + boxH + 12
    notice.foot:ClearAllPoints()
    notice.foot:SetPoint("TOPLEFT", 16, -y)
    y = y + notice.foot:GetStringHeight() + 12
    notice.ok:ClearAllPoints()
    notice.ok:SetPoint("TOP", notice, "TOP", 0, -y)
    notice:SetHeight(y + 26 + 16)
    notice:Show()
    if SOUNDKIT and SOUNDKIT.RAID_WARNING then pcall(PlaySound, SOUNDKIT.RAID_WARNING, "Master") end
end
