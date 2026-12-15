-- Light Council – Ablauf: Loot erkennen, Council-Abstimmung (Leitung), Stimmabgabe (Council), Würfeln
local _, LC = ...
local L = LC.L

LC.lootItems = {}   -- Einträge im aktuell geöffneten Lootfenster
LC.itemState = {}   -- [key] = Eintrag (bleibt erhalten, wenn das Lootfenster erneut geöffnet wird)
LC.queue = {}       -- wartende Items
LC.active = nil     -- laufende Council-Abstimmung (nur Leitung)
LC.roll = nil       -- laufende Würfelrunde (nur Leitung)
LC.voteSession = nil -- Abstimmung, an der ich als Council-Mitglied teilnehme

local sidCounter = 0
local function NewSid()
    sidCounter = sidCounter + 1
    return string.format("%x%d", time() % 1048576, sidCounter)
end

local function NamesOf(list, filter)
    local out = {}
    for _, c in ipairs(list) do
        if not filter or filter(c) then out[#out + 1] = c.name end
    end
    return out
end

------------------------------------------------------------------------
-- Loot erkennen (Plündermeister)
------------------------------------------------------------------------
-- Zustand eines Items in einer Leiche finden: Schlüssel ohne Slot (beim erneuten Öffnen rücken die Slots auf).
-- Liegt dasselbe Item mehrfach dort, bekommt jedes eine laufende Nummer; ein schon vergebenes wird übersprungen.
local function PickEntry(self, base, used)
    local n = 1
    while true do
        local key = base .. ":" .. n
        local e = self.itemState[key]
        if not e then return nil, key end
        if not used[e] and not e.awarded and not e.inBags then return e, key end
        n = n + 1
    end
end

function LC:ScanLoot()
    wipe(self.lootItems)
    local used = {}
    local threshold = (GetLootThreshold and GetLootThreshold()) or 2
    for slot = 1, GetNumLootItems() do
        local link = GetLootSlotLink(slot)
        local itemID = self:ItemIDFromLink(link)
        if itemID then
            local _, _, _, _, quality = GetLootSlotInfo(slot)
            local reserved = #self:ActiveReservers(itemID) > 0
            local relevant = (quality or 0) >= threshold or self:IsCouncilItem(itemID) or reserved
            -- Blacklist (z. B. Quest-Schuppen): nicht anbieten – außer jemand im Raid hat es reserviert
            if self:IsBlacklisted(itemID) and not reserved then relevant = false end
            if relevant then
                local guid = GetLootSourceInfo and GetLootSourceInfo(slot) or "?"
                local found, key = PickEntry(self, tostring(guid) .. ":" .. itemID, used)
                local entry = found or { key = key, itemID = itemID, status = "offen" }
                used[entry] = true
                entry.link, entry.slot, entry.quality = link, slot, quality
                entry.isCouncil = self:IsCouncilItem(itemID)
                entry.looted = nil
                entry.otherCorpse = nil
                -- Unter der Plündergrenze geht das Item nicht über den Plündermeister
                entry.belowThreshold = ((quality or 0) < threshold) or nil
                self.itemState[key] = entry
                table.insert(self.lootItems, entry)
            end
        end
    end
    -- Gewinner aus anderen Leichen, die ihr Item noch nicht haben, sichtbar lassen (höchstens 30 Min. alt)
    local now = GetTime()
    for _, e in pairs(self.itemState) do
        if not used[e] and not e.test and not e.awarded then
            if e.inBags then
                -- in Verwahrung (Taschen des Plündermeisters): immer sichtbar, bis es verteilt ist
                e.otherCorpse = nil
                table.insert(self.lootItems, e)
            elseif e.winner and e.wonAt and now - e.wonAt < 1800 then
                e.otherCorpse = true
                table.insert(self.lootItems, e)
            end
        end
    end
end

-- Einträge der gerade geöffneten Leiche (ohne die aus anderen Leichen)
function LC:CurrentCorpseItems()
    local out = {}
    for _, e in ipairs(self.lootItems) do if not e.otherCorpse and not e.inBags then out[#out + 1] = e end end
    return out
end

------------------------------------------------------------------------
-- Ohne Light Council spielen (z. B. mit vielen Randoms): Loot läuft ganz normal, das Addon mischt sich nicht ein.
-- Gilt für die aktuelle Gruppe (auch nach /reload); nach dem Verlassen ist Light Council von selbst wieder an.
------------------------------------------------------------------------
function LC:IsPaused()
    return self.db ~= nil and self.db.paused == true
end

function LC:SetPaused(on)
    on = on and true or false
    if on == self:IsPaused() then
        self:Print(on and L["Light Council ist bereits aus."] or L["Light Council ist bereits an."])
        return
    end
    local master = self:IsMasterLooter()
    if on then
        self.db.paused = true
        self.db.pausedInGroup = IsInGroup() and true or nil
        if self.active or self.roll or #self.queue > 0 then self:CancelAll() end
        -- Offene Items loslassen. Feste Gewinner und Items in Verwahrung bleiben, die müssen noch verteilt werden.
        for _, e in pairs(self.itemState) do
            if not e.winner and not e.inBags then e.held, e.heldAt, e.autoStarted = nil, nil, nil end
        end
        for i = #self.lootItems, 1, -1 do
            local e = self.lootItems[i]
            if not e.winner and not e.inBags then table.remove(self.lootItems, i) end
        end
        self:Print(L["Light Council ist aus, Loot läuft normal. Wieder an: Häkchen auf der Loot-Seite, /lc an oder von selbst beim Verlassen der Gruppe."])
        if master then self:Announce(L["Light Council ist für diese Gruppe aus: Loot wird normal verteilt, Reservierungen zählen nicht."]) end
    else
        self.db.paused, self.db.pausedInGroup = nil, nil
        self:Print(L["Light Council ist wieder an."])
        if master then
            self:Announce(L["Light Council ist wieder an: Reservierungen und Council gelten."])
            if (GetNumLootItems() or 0) > 0 then self:LootOpened() end   -- Leiche ist noch offen
        end
    end
    self:RefreshUI()
end

-- Gruppe verlassen: wieder einschalten (kurz warten, beim Laden ist die Gruppe manchmal einen Moment weg)
local pauseCheck
local function CheckPaused()
    if pauseCheck or not LC:IsPaused() then return end
    if IsInGroup() then LC.db.pausedInGroup = true return end
    if not LC.db.pausedInGroup then return end
    pauseCheck = true
    C_Timer.After(8, function()
        pauseCheck = nil
        if LC:IsPaused() and not IsInGroup() then LC:SetPaused(false) end
    end)
end
LC:On("GROUP_ROSTER_UPDATE", CheckPaused)
LC:On("PLAYER_LOGIN", function()
    C_Timer.After(6, function()
        if not LC:IsPaused() then return end
        if IsInGroup() then LC:Print(L["Light Council ist für diese Gruppe aus (einschalten: /lc an)."]) end
        CheckPaused()
    end)
end)

LC:On("LOOT_OPENED", function(self)
    if self:IsMasterLooter() and not self:IsPaused() then self:LootOpened() end
end)

-- Leiche geöffnet (nur Plündermeister)
function LC:LootOpened()
    self:ScanLoot()
    if self.LearnLoot then pcall(self.LearnLoot, self) end   -- neue Items in die Loot-Tabelle (neue Raids)
    local here = self:CurrentCorpseItems()
    if #here == 0 then return end
    self:ShowMainFrame("loot")
    self:NetLoot(here)   -- Raider-Fenster bei allen Addon-Nutzern (nur diese Leiche)
    local cfg = self.db.config
    for _, entry in ipairs(here) do
        -- Council-Items (autoStart) und – falls gewünscht – alle anderen gleich auswürfeln.
        -- Items unter der Plündergrenze nicht: die lassen sich nicht per Plündermeister zuteilen.
        local start = (entry.isCouncil and cfg.autoStart) or (not entry.isCouncil and cfg.autoRollAll)
        if start and not entry.belowThreshold and entry.status == "offen" and not entry.winner and not entry.autoStarted then
            entry.autoStarted = true
            self:Enqueue(entry)
        end
    end
    -- Gewinner steht schon fest, Lootfenster war aber zu: jetzt automatisch übergeben.
    -- Nach einem Fehlschlag höchstens einmal automatisch neu versuchen, bei „einzigartig“ gar nicht.
    if cfg.autoAward then
        C_Timer.After(0.3, function()
            for _, entry in ipairs(here) do
                if entry.winner and not entry.awarded and not entry.pending and not entry.looted then
                    local retry = true
                    if entry.giveFailed then
                        retry = not entry.giveFailedHard and not entry.autoRetried
                        entry.autoRetried = true
                    end
                    if retry then LC:AwardLoot(entry, true) end
                end
            end
        end)
    end
    -- Alles einsammeln: Loot in die eigenen Taschen, verteilt wird später per Handel
    if cfg.collectAll then self:CollectLoot(here) end
    self:RefreshUI()
end

LC:On("LOOT_SLOT_CLEARED", function(self, slot)
    -- Wartet ein Item auf die Bestätigung der Übergabe? Dann ist sie hiermit erfolgt.
    local pending = self:PendingForSlot(slot)
    if pending then self:ConfirmAward(pending) end
    -- In Verwahrung genommen?
    for _, entry in ipairs(self.lootItems) do
        if entry.taking and entry.taking.slot == slot then self:ConfirmTake(entry) end
    end
    for _, entry in ipairs(self.lootItems) do
        if entry.slot == slot and not entry.test and not entry.awarded and not entry.otherCorpse and not entry.inBags then entry.looted = true end
    end
    self:RefreshUI()
end)

LC:On("LOOT_CLOSED", function(self)
    self:RefreshUI()
end)

-- Platzhalter wie "Item #19019" durch den echten Itemlink ersetzen, sobald die Itemdaten geladen sind
function LC:FixEntryLink(entry)
    if entry and entry.itemID and not (entry.link or ""):find("|H") then
        entry.link = self:ItemLink(entry.itemID)
    end
    return entry and entry.link
end

------------------------------------------------------------------------
-- Warteschlange
------------------------------------------------------------------------
function LC:Enqueue(entry)
    for _, e in ipairs(self.queue) do
        if e == entry then return end
    end
    if self.active and self.active.entry == entry then return end
    if self.roll and self.roll.entry == entry then return end
    entry.status = "wartet"
    entry.winner = nil
    entry.held, entry.heldAt = nil, nil
    entry.de = nil   -- neu gewürfelt: nicht mehr „entzaubert“
    entry.dupe = nil
    table.insert(self.queue, entry)
    self:ProcessQueue()
end

function LC:ProcessQueue()
    if self.active or self.roll then return end
    local entry = table.remove(self.queue, 1)
    if not entry then self:RefreshUI() return end
    self:FixEntryLink(entry)
    -- Reservierer im Raid, aber offline: anhalten (warten oder trotzdem verwürfeln)
    local force = entry.forceRoll
    entry.forceRoll = nil
    if not entry.test and not force then
        local absent = self:AbsentReservers(entry)
        if #absent > 0 then
            self:HoldForAbsent(entry, absent)
            return self:ProcessQueue()
        end
    end
    if entry.isCouncil then
        self:StartCouncil(entry)
    elseif not entry.test and self:FairnessCheck(entry) then
        -- Fairness-Grenze erreicht: bei diesem Item entscheidet der Council (wie bei einem Council-Item)
        self:StartCouncil(entry)
    else
        self:StartNormal(entry)
    end
    self:RefreshUI()
end

------------------------------------------------------------------------
-- Reservierer offline: Item anhalten
------------------------------------------------------------------------
-- Reservierer, die im Raid sind, aber gerade offline (wer gar nicht mitraidet, zählt nicht)
function LC:AbsentReservers(entry)
    local out = {}
    if entry.test then return out end
    local members = self:GetGroupMembers()
    for _, r in ipairs(self:GetReservers(entry.itemID)) do
        local m = self:FindByName(members, r.name)
        if m and not m.online then out[#out + 1] = m.name end
    end
    return out
end

local askQueue = {}
local function AskNext()
    while askQueue[1] and not askQueue[1].held do table.remove(askQueue, 1) end
    local e = askQueue[1]
    if not e or (StaticPopup_Visible and StaticPopup_Visible("LIGHTCOUNCIL_ABSENT")) then return end
    table.remove(askQueue, 1)
    local dlg = StaticPopup_Show("LIGHTCOUNCIL_ABSENT", e.link, table.concat(e.held, ", "))
    if dlg then dlg.data = e end
end

StaticPopupDialogs["LIGHTCOUNCIL_ABSENT"] = {
    text = "%s\n\n%s",   -- wird beim Anzeigen gesetzt (siehe unten)
    button1 = "", button2 = "",
    OnAccept = function(self, entry) if entry then LC:RollAnyway(entry) end end,
    OnHide = function() C_Timer.After(0.3, AskNext) end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}
LC:On("PLAYER_LOGIN", function()
    local d = StaticPopupDialogs["LIGHTCOUNCIL_ABSENT"]
    d.text = L["Light Council: %s\n\nReserviert, aber offline: %s\n\nWarten, bis der Spieler wieder da ist (das Item startet dann von selbst), oder trotzdem verwürfeln?"]
    d.button1, d.button2 = L["Trotzdem würfeln"], L["Warten"]
end)

function LC:HoldForAbsent(entry, absent)
    entry.status = "offen"
    entry.held = absent
    entry.heldAt = entry.heldAt or GetTime()
    local names = table.concat(absent, ", ")
    self:NetItem(entry, "RH", self:CleanText(names, 180))
    if self.db.config.chatVerbose then self:Announce(L("%s wartet: %s hat reserviert, ist aber offline.", entry.link, names)) end
    self:Info(self.T.HEX.warn .. L("%s wartet auf %s (offline).", entry.link, names) .. "|r "
        .. L["Kommt der Spieler wieder, startet das Item von selbst – sonst auf der Loot-Seite „Trotzdem würfeln“."])
    askQueue[#askQueue + 1] = entry
    AskNext()
    self:RefreshUI()
end

-- Nicht mehr warten: mit den Anwesenden auswürfeln
function LC:RollAnyway(entry)
    if not entry or not entry.held or entry.awarded or entry.winner then return end
    entry.held, entry.heldAt = nil, nil
    entry.forceRoll = true
    self:AddLog({ itemID = entry.itemID, link = entry.link, result = L("Trotz offline Reservierer verwürfelt (%s).", self:PlayerName()) })
    self:Enqueue(entry)
end

-- Kommt ein Spieler zurück, wartende Items automatisch starten (höchstens 30 Minuten lang)
local heldPending
local HELD_MAX = 1800
local function CheckHeld()
    heldPending = nil
    if not LC:IsMasterLooter() then return end
    for _, e in pairs(LC.itemState) do
        if e.held and not e.inBags and not e.awarded and not e.winner and not e.looted and GetTime() - (e.heldAt or 0) > HELD_MAX then
            -- zu alt: die Leiche ist vermutlich weg – nicht mehr von selbst starten
            e.held, e.heldAt = nil, nil
            LC:Print(LC.T.HEX.warn .. L("%s wartet nicht mehr (älter als 30 Min.) – bei Bedarf von Hand starten.", e.link) .. "|r")
            LC:RefreshUI()
        elseif e.held and not e.awarded and not e.winner and not e.looted and (e.inBags or not LC:IsPaused()) then
            local absent = LC:AbsentReservers(e)
            if #absent == 0 then
                e.held = nil
                LC:Info(LC.T.HEX.good .. L("Alle Reservierer für %s sind wieder da – das Item startet.", e.link) .. "|r")
                LC:Enqueue(e)
            elseif #absent ~= #e.held then
                e.held = absent
                LC:RefreshUI()
            end
        end
    end
end
local function QueueCheckHeld()
    if heldPending then return end
    heldPending = true
    C_Timer.After(1.5, CheckHeld)
end
LC:On("GROUP_ROSTER_UPDATE", QueueCheckHeld)
LC:On("UNIT_CONNECTION", QueueCheckHeld)

------------------------------------------------------------------------
-- Fairness: ab N Items in dieser Raid-ID entscheidet der Council auch bei normalen Items
------------------------------------------------------------------------
-- Rückgabe: true, wenn mindestens ein anwesender Reservierer die Grenze erreicht hat
function LC:FairnessCheck(entry)
    local limit = tonumber(self.db.config.fairLimit) or 0
    if limit <= 0 or #self:GetCouncilList() == 0 then return false end
    local members = self:GetGroupMembers()
    local over = {}
    for _, r in ipairs(self:GetReservers(entry.itemID)) do
        local m = self:FindByName(members, r.name)
        if m and m.online then
            local n = self:RaidLootCount(m.name)
            if n >= limit then over[#over + 1] = m.name .. " (" .. n .. ")" end
        end
    end
    if #over == 0 then return false end
    entry.fairCouncil = true
    self:Announce(L("Fairness: %s – bei %s entscheidet der Council.", table.concat(over, ", "), entry.link), false, true)
    return true
end

------------------------------------------------------------------------
-- Kandidaten
------------------------------------------------------------------------
function LC:BuildCandidates(entry)
    local test = entry.test
    local members = self:GetGroupMembers()
    -- nur Reservierer, die gerade im Raid sind (online oder offline)
    local reservers = test and entry.testReservers or self:ActiveReservers(entry.itemID)
    local list = {}
    for _, r in ipairs(reservers) do
        local m = self:FindByName(members, r.name)
        local c = { name = m and m.name or r.name, note = r.note }
        c.key = self:NameKey(c.name)
        c.present = test or (m ~= nil and m.online)
        if entry.isCouncil then
            if test then
                c.cooldown = r.cooldown
            else
                c.cooldown = self:IsOnCooldown(c.name)
                c.sitout = self:IsSittingOut(c.name, entry.itemID)
            end
        elseif not test then
            -- „Aussetzen“ gilt für das Item, egal ob Council-Item oder Fairness-Abstimmung (kein Loot-Cooldown)
            c.sitout = self:IsSittingOut(c.name, entry.itemID)
        end
        c.score, c.att, c.parse, c.eng = self:GetScore(c.name)
        if test then
            c.att = c.att or r.att
            c.parse = c.parse or r.parse
            c.eng = c.eng or r.eng
            local w = self.db.config.weights
            c.score = c.score or math.floor((c.att * w.attendance + c.parse * w.parse + (c.eng - 1) / 4 * 100 * w.engagement)
                / (w.attendance + w.parse + w.engagement) + 0.5)
        end
        list[#list + 1] = c
    end

    local anyEligible, relaxed = false, false
    for _, c in ipairs(list) do
        c.eligible = c.present and not c.cooldown and not c.sitout
        anyEligible = anyEligible or c.eligible
    end
    if not anyEligible then
        -- Alle Anwesenden im Cooldown: Cooldown ausnahmsweise ignorieren
        for _, c in ipairs(list) do
            c.eligible = c.present and not c.sitout
            if c.eligible and c.cooldown then relaxed = true end
            anyEligible = anyEligible or c.eligible
        end
    end
    if not anyEligible then
        for _, c in ipairs(list) do c.eligible = c.present end
    end
    table.sort(list, function(a, b) return (a.score or -1) > (b.score or -1) end)
    return list, relaxed
end

local function ExcludedText(list)
    local out = {}
    for _, c in ipairs(list) do
        if not c.eligible then
            local why = (not c.present) and L["nicht anwesend"] or (c.sitout and L["setzt diese Woche aus"]) or (c.cooldown and L["Loot-Cooldown"]) or L["ausgeschlossen"]
            out[#out + 1] = c.name .. " (" .. why .. ")"
        end
    end
    return out
end

-- Hinweise für Spieler, die durch Regeln (Loot-Cooldown / Aussetzen) ausgeschlossen sind
function LC:RuleNotices(cand)
    local out = {}
    for _, c in ipairs(cand) do
        if c.present and not c.eligible and (c.sitout or c.cooldown) then
            out[#out + 1] = { name = c.name, kind = c.sitout and "SIT" or "CD", reason = "" }
        end
    end
    return out
end

------------------------------------------------------------------------
-- Council-Abstimmung starten (Leitung)
------------------------------------------------------------------------
function LC:StartCouncil(entry)
    local test = entry.test
    local link = entry.link
    local cand, relaxed = self:BuildCandidates(entry)
    local eligible = NamesOf(cand, function(c) return c.eligible end)
    local excluded = ExcludedText(cand)

    if #cand == 0 or #eligible == 0 then
        local why = (#cand == 0) and L["keine Reservierung"] or L["kein Reservierer anwesend"]
        self:Announce(L["Council-Item "] .. link .. ": " .. why .. L[" – freies Würfeln."], test, true)
        local log = self:AddLog({ itemID = entry.itemID, link = link, result = why .. L[" – freies Würfeln"], test = test, excluded = excluded })
        return self:StartRoll(entry, nil, log)
    end

    -- Abstimmende Council-Mitglieder bestimmen (Befangene ausgeschlossen)
    local members = self:GetGroupMembers()
    -- Bei mehreren Councils (Gildeninfo) stimmt der Council dieser Gruppe ab
    local councilList = test and { self:PlayerName() } or (self:ActiveCouncil())
    local voters, recused, nVoters = {}, {}, 0
    for _, n in ipairs(councilList) do
        local m = self:FindByName(members, n)
        local memberName = m and m.name or n
        local reserved = false
        for _, c in ipairs(cand) do
            if self:NamesMatch(c.name, memberName) then reserved = true break end
        end
        if reserved and not test then
            recused[#recused + 1] = { name = memberName, target = m and m.online and m.fullName }
        elseif m and m.online then
            local key = self:NameKey(m.name)
            if not voters[key] then
                voters[key] = { name = m.name, target = m.fullName }
                nVoters = nVoters + 1
            end
        end
    end

    local need = test and 1 or self:CouncilMajority()
    if nVoters < need then
        local text = L["Council nicht beschlussfähig – alle Reservierer würfeln normal"]
        self:Announce(L["Council-Item "] .. link .. ": " .. text .. ".", test, true)
        local log = self:AddLog({
            itemID = entry.itemID, link = link, result = text, test = test,
            recused = NamesOf(recused), excluded = excluded, rollers = eligible,
        })
        self:NotifyExcluded(entry, self:RuleNotices(cand))
        return self:StartRoll(entry, eligible, log)
    end

    local timeout = self.db.config.voteTimeout or 30
    local sid = NewSid()
    self.active = {
        sid = sid, entry = entry, cand = cand, voters = voters, nVoters = nVoters,
        recused = recused, votes = {}, voteOrder = {}, need = need, test = test,
        excluded = excluded, relaxed = relaxed, endsAt = GetTime() + timeout,
    }
    entry.status = L["Council stimmt ab"]
    self:NetItem(entry, "CS")

    -- Kandidaten in möglichst wenige Nachrichten packen
    local chunks, cur = {}, ""
    for _, c in ipairs(cand) do
        local flags = (c.eligible and "E" or "") .. (c.cooldown and "C" or "") .. (c.sitout and "S" or "") .. (c.present and "" or "A")
        local s = string.format("%s:%s:%s:%s:%s:%s", c.name, c.score or "-", c.att or "-", c.parse or "-", c.eng or "-", flags)
        if #cur + #s + 1 > 200 then
            chunks[#chunks + 1] = cur
            cur = s
        else
            cur = (cur == "") and s or (cur .. ";" .. s)
        end
    end
    if cur ~= "" then chunks[#chunks + 1] = cur end

    local function SendSession(target, isRecused)
        self:SendTo(target, "S", sid, tostring(timeout), isRecused and "1" or "0", link,
            tostring(need), tostring(test and 1 or self:GetCouncilSize()))
        for _, chunk in ipairs(chunks) do self:SendTo(target, "C", sid, chunk) end
        self:SendTo(target, "G", sid)
    end
    for _, v in pairs(voters) do SendSession(v.target, false) end
    for _, r in ipairs(recused) do
        if r.target then SendSession(r.target, true) end
    end

    self:Announce(L["Council-Item: "] .. link .. L[" – der Council entscheidet ("] .. timeout .. L[" Sek.)"], test, true)
    -- Wartende Nachrichten verzögern das Popup beim Council – die Zeit wird hier draufgerechnet
    local delay = self:SendBacklog()
    self.active.endsAt = self.active.endsAt + delay
    self.active.timer = C_Timer.NewTimer(timeout + 3 + delay, function() LC:ResolveCouncil() end)
    self:RefreshUI()
end

------------------------------------------------------------------------
-- Stimmen sammeln und auswerten (Leitung)
------------------------------------------------------------------------
function LC:OnVote(sender, sid, decision, names, reason)
    local a = self.active
    if not a or a.sid ~= sid then return end
    local voter, key = self:FindExact(a.voters, sender)
    if not voter or a.votes[key] then return end
    if decision ~= "OPEN" and decision ~= "LIMIT" and decision ~= "SKIP" then return end
    if decision ~= "OPEN" and #names == 0 then return end

    local v = { name = a.voters[key].name, decision = decision, names = names, reason = self:SafeText(reason, 120) }
    a.votes[key] = v
    table.insert(a.voteOrder, v)
    self:RefreshUI()
    if #a.voteOrder >= a.nVoters then
        self:ResolveCouncil()
    end
end

function LC:ResolveCouncil()
    local a = self.active
    if not a then return end
    if a.timer then a.timer:Cancel() end
    self.active = nil

    local entry, test, link = a.entry, a.test, a.entry.link

    -- Stimmen zählen: gleiche Entscheidung + gleiche Spieler = gleiche Stimme
    local tally = {}
    for _, v in ipairs(a.voteOrder) do
        local sig = v.decision
        if v.decision ~= "OPEN" then
            local keys = {}
            for _, n in ipairs(v.names) do keys[#keys + 1] = self:NameKey(n) end
            table.sort(keys)
            sig = sig .. ":" .. table.concat(keys, ",")
        end
        tally[sig] = tally[sig] or { count = 0, vote = v }
        tally[sig].count = tally[sig].count + 1
    end
    local best
    for _, t in pairs(tally) do
        if t.count >= a.need and (not best or t.count > best.count) then best = t end
    end

    local eligible = NamesOf(a.cand, function(c) return c.eligible end)
    local rollers, result = eligible, nil

    if best then
        local v = best.vote
        if v.decision == "OPEN" then
            result = L["Freigegeben – alle Reservierer würfeln"]
        elseif v.decision == "LIMIT" then
            local allowed = {}
            for _, n in ipairs(v.names) do allowed[self:NameKey(n)] = true end
            rollers = NamesOf(a.cand, function(c) return c.eligible and allowed[c.key] end)
            if #rollers == 0 then
                rollers = eligible
                result = L["Eingrenzung ohne berechtigte Spieler – alle Reservierer würfeln"]
            else
                result = L["Nur "] .. self:JoinNames(rollers) .. L[" würfeln"]
            end
        elseif v.decision == "SKIP" then
            -- Den Namen über die Kandidaten auflösen: nur ein echter Reservierer kann aussetzen
            local byKey = {}
            for _, c in ipairs(a.cand) do byKey[c.key] = c end
            local c = self:FindByName(byKey, v.names[1])
            if not c then
                result = L["Aussetzen für einen Spieler, der nicht reserviert hat – alle Reservierer würfeln"]
            else
                if not test then self:AddSitout(c.name, entry.itemID) end
                rollers = NamesOf(a.cand, function(x) return x.eligible and x.key ~= c.key end)
                result = self:ShortName(c.name) .. L[" setzt bei diesem Item diese Woche aus"]
                if #rollers == 0 then
                    rollers = nil
                    result = result .. L[" – keine weiteren Reservierer, freies Würfeln"]
                end
            end
        end
    else
        if #a.voteOrder < a.nVoters then
            result = L["Zeit abgelaufen – alle Reservierer würfeln normal"]
        else
            result = L["Keine Mehrheit – alle Reservierer würfeln normal"]
        end
    end

    self:Announce(L["Council "] .. link .. ": " .. result, test, true)
    local announceExcluded = {}
    for _, c in ipairs(a.cand) do
        if c.present and not c.eligible then
            announceExcluded[#announceExcluded + 1] = c.name .. (c.sitout and L[" (setzt aus)"] or L[" (Loot-Cooldown)"])
        end
    end
    -- Ausgeschlossene bekommen ihren Hinweis persönlich; die Liste im Raidchat nur ausführlich
    if #announceExcluded > 0 and self.db.config.chatVerbose then
        self:AnnounceList(L["Council: nicht berechtigt –"], announceExcluded, test)
    end
    if a.relaxed and self.db.config.chatVerbose then
        self:Announce(L["Council: alle Anwesenden sind im Loot-Cooldown – Cooldown wird für dieses Item ignoriert."], test)
    end

    local log = self:AddLog({
        itemID = entry.itemID, link = link, result = result, test = test, council = true,
        votes = a.voteOrder, recused = NamesOf(a.recused), excluded = a.excluded,
        rollers = rollers or {},
    })

    -- Ausgeschlossene Spieler anonym informieren (mit der Begründung der Mehrheit)
    local notices = self:RuleNotices(a.cand)
    if best and rollers then
        local reasons, seen = {}, {}
        for _, v in ipairs(a.voteOrder) do
            if v.decision == best.vote.decision and v.reason and v.reason ~= "" and not seen[v.reason] then
                -- nur Stimmen, die genau dieser Entscheidung entsprechen
                local same = (v.decision == "OPEN")
                if not same then
                    local k1, k2 = {}, {}
                    for _, n in ipairs(v.names) do k1[#k1 + 1] = self:NameKey(n) end
                    for _, n in ipairs(best.vote.names) do k2[#k2 + 1] = self:NameKey(n) end
                    table.sort(k1) table.sort(k2)
                    same = table.concat(k1, ",") == table.concat(k2, ",")
                end
                if same then
                    seen[v.reason] = true
                    reasons[#reasons + 1] = v.reason
                end
            end
        end
        local reasonText = table.concat(reasons, " / ")
        local rollerSet = {}
        for _, n in ipairs(rollers) do rollerSet[self:NameKey(n)] = true end
        for _, c in ipairs(a.cand) do
            if c.present and c.eligible and not rollerSet[c.key] then
                local kind = (best.vote.decision == "SKIP") and "SKIP" or "LIMIT"
                notices[#notices + 1] = { name = c.name, kind = kind, reason = reasonText }
            end
        end
    end
    self:NotifyExcluded(entry, notices)

    local endText = self:CleanText(result, 180)
    for _, v in pairs(a.voters) do self:SendTo(v.target, "E", a.sid, endText) end
    for _, r in ipairs(a.recused) do
        if r.target then self:SendTo(r.target, "E", a.sid, endText) end
    end

    self:StartRoll(entry, rollers, log)
end

------------------------------------------------------------------------
-- Normales SoftRes-Item (Leitung)
------------------------------------------------------------------------
function LC:StartNormal(entry)
    local test = entry.test
    local cand = self:BuildCandidates(entry)
    local rollers = NamesOf(cand, function(c) return c.eligible end)
    self:NotifyExcluded(entry, self:RuleNotices(cand))
    local log = self:AddLog({
        itemID = entry.itemID, link = entry.link, test = test,
        result = (#rollers > 0) and L["Reservierer würfeln"] or L["keine Reservierung – freies Würfeln"],
        rollers = rollers,
    })
    self:StartRoll(entry, (#rollers > 0) and rollers or nil, log)
end

------------------------------------------------------------------------
-- Würfeln
------------------------------------------------------------------------
-- offspecTie = true: Stechen zwischen Off-Spec-Würfen (Gewinner bleibt als Off Spec markiert)
-- tieRoll: Stechen nach Gleichstand mit diesem Wurf (die Betroffenen werden deutlich gewarnt)
function LC:StartRoll(entry, rollers, logEntry, offspecTie, tieRoll)
    local test = entry.test
    local link = entry.link
    if rollers and #rollers == 1 then
        return self:FinishRollWith(entry, rollers[1], nil, logEntry, L["einziger Berechtigter"])
    end

    local allowed
    if rollers then
        allowed = {}
        for _, n in ipairs(rollers) do allowed[self:NameKey(n)] = n end
    end
    local t = self.db.config.rollTimeout or 20
    -- Freies Würfeln (keine Reservierung): Main Spec = /roll, Off Spec = /roll 99
    self.roll = { entry = entry, allowed = allowed, rollers = rollers, rolls = {}, count = 0, log = logEntry,
        endsAt = GetTime() + t, free = (rollers == nil), offspecTie = offspecTie or nil }
    entry.status = L["Würfeln"]

    if rollers then
        self:AnnounceNames(L["Würfelt jetzt (/roll) für "] .. link .. " – " .. t .. L[" Sek.:"], rollers, test)
    else
        self:Announce(L["Freies Würfeln für "] .. link .. L[" – Main Spec: /roll · Off Spec: /roll 99 – "] .. t .. L[" Sek."], test, true)
    end
    self:NetRollStart(entry, rollers, t, tieRoll)
    -- Wartende Nachrichten verzögern den Start bei den Raidern – die Zeit wird draufgerechnet (wie beim Council)
    local delay = test and 0 or self:SendBacklog()
    self.roll.endsAt = self.roll.endsAt + delay
    self.roll.timer = C_Timer.NewTimer(t + delay, function() LC:FinishRoll() end)

    if test and rollers then
        local roll = self.roll
        for _, n in ipairs(rollers) do
            if not self:IsMe(n) then
                C_Timer.After(1 + math.random() * 4, function()
                    if LC.roll == roll then LC:HandleRoll(n, math.random(1, 100), 1, 100) end
                end)
            end
        end
    end
    self:RefreshUI()
end

function LC:HandleRoll(name, roll, minRoll, maxRoll)
    local r = self.roll
    if not r then return end
    if minRoll ~= 1 then return end
    local offspec = false
    if maxRoll == 99 and r.free then
        offspec = true
    elseif maxRoll ~= 100 then
        return
    end
    local key = self:NameKey(name)
    local displayName = self:ShortName(name)
    if r.allowed then
        local allowedName, allowedKey = self:FindByName(r.allowed, name)
        if not allowedName then return end
        key, displayName = allowedKey, allowedName
    end
    -- Freies Würfeln: nur Würfe aus der eigenen Gruppe (im Systemchat stehen je nach Server auch Spieler in der Nähe)
    if not r.allowed and not self:IsMe(name) and not self:FindExact(self:GetGroupMembers(), name) then return end
    if r.rolls[key] or (r.passes and r.passes[key]) then return end
    -- full = Name genau wie im Systemchat (für die eindeutige Vergabe per Plündermeister)
    r.rolls[key] = { name = displayName, full = name, roll = roll, os = offspec or nil }
    r.count = r.count + 1
    self:RefreshUI()
    if r.rollers and r.count >= #r.rollers then
        self:FinishRoll()
    end
end

function LC:FinishRoll()
    local r = self.roll
    if not r then return end
    if r.timer then r.timer:Cancel() end
    self.roll = nil
    local entry = r.entry

    -- Main Spec geht vor Off Spec: OS-Würfe zählen nur, wenn niemand für Main Spec gewürfelt hat
    local anyMS = false
    for _, x in pairs(r.rolls) do if not x.os then anyMS = true break end end
    local wantOS = r.free and not anyMS
    local best, tied = -1, {}
    for _, x in pairs(r.rolls) do
        if (x.os and true or false) == wantOS then
            if x.roll > best then
                best, tied = x.roll, { x.name }
            elseif x.roll == best then
                tied[#tied + 1] = x.name
            end
        end
    end
    if best < 0 then
        self:Announce(L["Niemand hat für "] .. entry.link .. L[" gewürfelt."], entry.test)
        entry.status = "offen"
        self:NetItem(entry, "RN")
        self:RefreshUI()
        if entry.test then C_Timer.After(4, function() LC:RemoveTestEntry(entry) end) end
        C_Timer.After(1.5, function() LC:ProcessQueue() end)
        return
    end
    if #tied > 1 then
        self:Announce(L["Gleichstand ("] .. best .. L[") zwischen "] .. self:JoinNames(tied) .. L[" – bitte erneut würfeln (/roll)!"], entry.test, true)
        return self:StartRoll(entry, tied, r.log, wantOS, best)
    end
    local isOS = wantOS or r.offspecTie
    local full
    for _, x in pairs(r.rolls) do if x.name == tied[1] then full = x.full end end
    self:FinishRollWith(entry, tied[1], best, r.log, isOS and L["Off Spec"] or nil, isOS, full)
end

-- offspec = true: der Gewinner hat für Off Spec gewürfelt
-- fullName: Name des Gewinners genau wie im Spiel (aus dem Wurf), sonst nil
function LC:FinishRollWith(entry, winner, roll, logEntry, note, offspec, fullName)
    winner = self:ShortName(winner)
    -- Dasselbe Item in dieser Raid-ID schon gewonnen (z. B. mehrere gleiche Set-Köpfe)? Nur den Plündermeister warnen.
    entry.dupe = (not entry.test and self:HasWonItem(winner, entry.itemID)) or nil
    entry.winner = winner
    entry.winnerFull = fullName
    entry.giveFailed, entry.giveFailedHard, entry.autoRetried = nil, nil, nil
    entry.wonAt = GetTime()
    entry.winRoll = roll
    entry.winOS = offspec or nil
    entry.status = L["Gewinner: "] .. winner
    local msg = entry.link .. L[" geht an "] .. winner
    if roll then msg = msg .. " (" .. roll .. ")" end
    if note then msg = msg .. " – " .. note end
    self:Announce(msg, entry.test, true)   -- Gewinner immer per Raidwarnung
    self:NetItem(entry, "RW", self:CleanText(winner, 40), roll and tostring(roll) or "", offspec and "1" or "")
    if logEntry then logEntry.winner = winner end
    if entry.dupe then
        local warn = L("%s hat %s in diesem Raid schon gewonnen!", winner, entry.link)
        self.LocalRaidWarning(warn)   -- nur auf dem eigenen Bildschirm
        self:Print(self.T.HEX.warn .. warn .. "|r"
            .. (entry.inBags and "" or (" " .. L["Es wird nicht automatisch vergeben. Trotzdem geben: „An …“. Neu auswürfeln: „•••“ → „Neu starten“."])))
    end
    -- Loot-Cooldown erst, wenn das Item wirklich übergeben ist (MarkAwarded)
    self:RefreshUI()
    -- Automatisch vergeben (Einstellung auf der Loot-Seite); klappt nur bei geöffnetem Lootfenster
    if entry.inBags and not entry.test then
        C_Timer.After(1, function() if entry.winner and not entry.awarded then LC:EscrowWinner(entry) end end)
    elseif self.db.config.autoAward and (entry.test or self:IsMasterLooter()) then
        C_Timer.After(1, function()
            if entry.winner and not entry.awarded and not entry.looted and not entry.pending then LC:AwardLoot(entry, true) end
        end)
    end
    C_Timer.After(1.5, function() LC:ProcessQueue() end)
end

-- Würfelergebnisse aus dem Systemchat lesen (sprachunabhängig über RANDOM_ROLL_RESULT)
local rollPattern
local function GetRollPattern()
    if rollPattern then return rollPattern end
    local p = RANDOM_ROLL_RESULT or "%s rolls %d (%d-%d)"
    -- Positions-Platzhalter ("%1$s") zuerst vereinfachen – nach dem Maskieren wären sie nicht mehr zu erkennen
    p = p:gsub("%%%d%$([sd])", "%%%1")
    p = p:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    rollPattern = "^" .. p .. "$"
    return rollPattern
end

-- Gibt Name, Wurf, Minimum, Maximum zurück, wenn die Systemnachricht ein /roll-Ergebnis ist
function LC:ParseRoll(msg)
    local name, roll, minRoll, maxRoll = (msg or ""):match(GetRollPattern())
    if not name then return nil end
    return name, tonumber(roll), tonumber(minRoll), tonumber(maxRoll)
end

LC:On("CHAT_MSG_SYSTEM", function(self, msg)
    if not self.roll then return end
    local name, roll, minRoll, maxRoll = msg:match(GetRollPattern())
    if name then
        self:HandleRoll(name, tonumber(roll), tonumber(minRoll), tonumber(maxRoll))
    end
end)

------------------------------------------------------------------------
-- Loot vergeben (Plündermeister)
------------------------------------------------------------------------
-- Test-Einträge aus der Loot-Liste entfernen (außer dem, der gerade läuft)
function LC:RemoveTestEntry(entry)
    if self.active and self.active.entry == entry then return end
    if self.roll and self.roll.entry == entry then return end
    for i = #self.queue, 1, -1 do
        if self.queue[i] == entry then return end
    end
    for i = #self.lootItems, 1, -1 do
        if self.lootItems[i] == entry then table.remove(self.lootItems, i) end
    end
    self:RefreshUI()
end

function LC:ClearTestEntries()
    for i = #self.lootItems, 1, -1 do
        local e = self.lootItems[i]
        if e.test then self:RemoveTestEntry(e) end
    end
end

-- Vergabe abschließen: Status, Historie, Raider informieren
function LC:MarkAwarded(entry, winner)
    winner = self:ShortName(winner)
    entry.winner = entry.winner or winner
    entry.status = L["vergeben an "] .. winner
    entry.awarded = true
    if entry.inBags then
        entry.inBags, entry.awaitTrade = nil, nil
        self:RemoveEscrow(entry)
    end
    -- Wurf und Off Spec gehören nur dazu, wenn der Würfelgewinner das Item auch bekommt
    local same = self:NamesMatch(winner, entry.winner)
    local isOS = (same and entry.winOS) and true or nil
    if not entry.test then
        local h = {
            id = (entry.lid or entry.key or "?") .. "#" .. tostring(entry.idx or entry.slot or 0),
            itemID = entry.itemID, winner = winner,
            roll = same and entry.winRoll or nil,
            council = entry.isCouncil and true or nil,
            reserved = (not entry.de and self:WasReserved(entry.itemID, winner)) or nil,
            offspec = isOS,
            de = entry.de or nil,
        }
        if self:AddHistory(h) then self:ShareHistoryEntry(h) end
        -- Loot-Cooldown für den tatsächlichen Empfänger (die Historie trägt ihn zusätzlich zum Council)
        if entry.isCouncil and not entry.de then self:AddCouncilWin(winner, entry.itemID) end
    end
    self:NetItem(entry, "RA", self:CleanText(winner, 40), isOS and "1" or "", entry.de and "1" or "")
    self:RefreshUI()
    -- Test erledigt: nach kurzer Zeit aus der Liste nehmen
    if entry.test then
        C_Timer.After(4, function() LC:RemoveTestEntry(entry) end)
    end
end

-- Übergabe abwarten: erst wenn das Spiel sie bestätigt (Loot-Platz leer oder „X erhält Beute“),
-- gilt das Item als vergeben. Sonst nach CONFIRM_TIME Sek. Hinweis, das Item bleibt offen.
local CONFIRM_TIME = 4
-- Alle wartenden Übergaben, unabhängig davon, welche Leiche gerade offen ist
LC.pendingAwards = {}

function LC:ConfirmAward(entry)
    local p = entry and entry.pending
    if not p then return end
    if p.timer then p.timer:Cancel() end
    entry.pending = nil
    self.pendingAwards[entry] = nil
    entry.giveFailed, entry.giveFailedHard, entry.autoRetried = nil, nil, nil
    self:MarkAwarded(entry, p.winner)
end

function LC:BeginAward(entry, slot, winner)
    if entry.pending and entry.pending.timer then entry.pending.timer:Cancel() end
    local p = { winner = winner, slot = slot, link = entry.link, at = GetTime() }
    entry.pending = p
    self.pendingAwards[entry] = true
    entry.giveFailed, entry.bagReady = nil, nil
    p.timer = C_Timer.NewTimer(CONFIRM_TIME, function()
        if entry.pending == p then LC:FailAward(entry, nil) end
    end)
    self:RefreshUI()
end

-- Übergabe gescheitert: Plündermeister und Gewinner informieren, Item bleibt offen (erneut vergeben möglich).
-- reason: Text aus der Fehlermeldung des Spiels (z. B. Taschen voll) oder nil (keine Bestätigung)
-- hard = true: erneut versuchen hilft nicht (z. B. einzigartiges Item schon vorhanden)
function LC:FailAward(entry, reason, hard)
    local p = entry and entry.pending
    if not p then return end
    if p.timer then p.timer:Cancel() end
    entry.pending = nil
    self.pendingAwards[entry] = nil
    entry.giveFailed = reason or L["keine Bestätigung"]
    if hard then entry.giveFailedHard = true end
    local why = reason or L["Taschen voll, zu weit weg oder Lootfenster zu?"]
    self:Print(self.T.HEX.warn .. L("Vergabe von %s an %s hat nicht geklappt (%s). Bitte erneut vergeben.", entry.link, p.winner, why) .. "|r")
    -- Gewinner informieren: mit Addon per Nachricht (Hinweis auf dem Bildschirm), sonst per Flüstern
    self:NetItem(entry, "RF", self:CleanText(p.winner, 40), self:CleanText(why, 80), hard and "1" or "")
    local key = self:NameKey(p.winner)
    if not entry.test and key and not (self.versions and self.versions[key]) and not self:IsMe(p.winner) then
        local m = self:FindByName(self:GetGroupMembers(), p.winner)
        local target = (type(m) == "table" and m.fullName) or p.winner
        pcall(SendChatMessage, (hard and L("[Light Council] Du hast %s gewonnen, es konnte aber nicht übergeben werden (%s). Bitte mit dem Plündermeister klären.", entry.link, why)
            or L("[Light Council] Du hast %s gewonnen, es konnte aber nicht übergeben werden (%s). Mach Platz in den Taschen und antworte mir mit „!lc ok“.", entry.link, why)), "WHISPER", nil, target)
    end
    self:RefreshUI()
end

-- Gewinner meldet „wieder Platz“: Knopf „Platz frei“ (lid, idx) oder Flüstern „!lc ok“ (ohne lid).
-- Liegt das Item im offenen Lootfenster, wird gleich erneut übergeben, sonst beim nächsten Öffnen der Leiche.
function LC:OnBagReady(lid, idx, sender)
    local entry
    for _, e in pairs(self.itemState) do
        if e.giveFailed and e.winner and not e.awarded and not e.pending and self:NamesMatch(e.winner, sender)
            and (not lid or (e.lid == lid and e.idx == idx)) then
            entry = e
            break
        end
    end
    if not entry then return false end
    if entry.giveFailedHard then
        self:Print(self.T.HEX.warn .. L("%s meldet Platz, hat %s aber schon (einzigartig) – bitte klären.", entry.winner, entry.link) .. "|r")
        return true
    end
    entry.autoRetried = nil   -- beim nächsten Öffnen der Leiche wieder automatisch versuchen
    entry.bagReady = true
    local inWindow = false
    for s = 1, GetNumLootItems() do
        if GetLootSlotLink(s) == entry.link then inWindow = true break end
    end
    local auto = self.db.config.autoAward
    local hint = (inWindow and auto) and "" or (auto and L[" Öffne die Leiche, dann wird automatisch übergeben."] or L[" Jetzt auf „Erneut“ klicken."])
    self:Print(self.T.HEX.good .. L("%s hat wieder Platz für %s.", entry.winner, entry.link) .. "|r" .. hint)
    if inWindow and auto then self:AwardLoot(entry, true) end
    self:RefreshUI()
    return true
end

-- Fehlermeldungen des Spiels beim Vergeben (kommen beim Plündermeister an)
local GIVE_ERRORS = {
    { g = "ERR_LOOT_MASTER_INV_FULL",    text = "Taschen voll" },
    { g = "ERR_LOOT_MASTER_UNIQUE_ITEM", text = "hat das Item schon (einzigartig)", hard = true },
    { g = "ERR_LOOT_MASTER_OTHER",       text = "kann das Item nicht erhalten" },
}
LC:On("UI_ERROR_MESSAGE", function(self, a, b)
    local msg = (type(b) == "string" and b) or (type(a) == "string" and a) or nil
    if not msg then return end
    for _, e in ipairs(GIVE_ERRORS) do
        if _G[e.g] and msg == _G[e.g] then
            -- betrifft die zuletzt begonnene Übergabe
            local last
            for entry in pairs(self.pendingAwards) do
                if entry.pending and (not last or entry.pending.at > last.pending.at) then last = entry end
            end
            if last then self:FailAward(last, L[e.text], e.hard) end
            return
        end
    end
end)

-- Kandidat für den Gewinner suchen: erst exakt (voller Name), sonst ein eindeutiger Vornamen-Treffer.
-- Rückgabe: Index, Name – oder nil, Grund ("none" / "ambiguous")
function LC:FindLootCandidate(slot, entry)
    local full = entry.winnerFull
    if not full then
        local m = self:FindByName(self:GetGroupMembers(), entry.winner)
        if type(m) == "table" then full = m.fullName or m.name end
    end
    -- 1. exakt gleicher Name (ohne Vornamen-Regel), 2. sonst nur ein eindeutiger Vornamen-Treffer
    local want = self:NameKey(full or entry.winner)
    local partial = {}
    for i = 1, 40 do
        local cand = GetMasterLootCandidate(slot, i)
        if cand then
            if self:NameKey(cand) == want then return i, cand end
            if self:NamesMatch(cand, full or entry.winner) or self:NamesMatch(cand, entry.winner) then
                partial[#partial + 1] = { i = i, name = cand }
            end
        end
    end
    if #partial == 1 then return partial[1].i, partial[1].name end
    return nil, (#partial > 1) and "ambiguous" or "none"
end

-- auto = true: automatische Vergabe direkt nach dem Würfeln (leisere Meldungen)
function LC:AwardLoot(entry, auto)
    if not entry or not entry.winner or entry.awarded or entry.pending or entry.taking then return end
    -- Gewinner hat das Item schon: nie von selbst vergeben, erst nach Klick des Plündermeisters
    if entry.dupe then
        if auto then return end
        entry.dupe = nil
    end
    if entry.test then
        self:Print(L["Test: "] .. entry.link .. L[" würde "] .. (auto and L["automatisch "] or "") .. L["an "] .. entry.winner .. L[" vergeben."])
        self:MarkAwarded(entry, entry.winner)
        return
    end
    if entry.inBags then return self:EscrowWinner(entry) end
    if entry.otherCorpse then
        self:Print(L("%s liegt in einer anderen Leiche – öffne sie, dann wird an %s vergeben.", entry.link, entry.winner))
        return
    end
    if entry.belowThreshold then
        self:Print(L("%s liegt unter der Plündergrenze und lässt sich nicht zuteilen – %s kann es selbst plündern.", entry.link, entry.winner))
        return
    end
    local slot
    if entry.slot and GetLootSlotLink(entry.slot) == entry.link then
        slot = entry.slot
    else
        for s = 1, GetNumLootItems() do
            if GetLootSlotLink(s) == entry.link then slot = s break end
        end
    end
    if not slot then
        if auto then
            self:Print(entry.link .. L[" geht an "] .. entry.winner .. L[" – Lootfenster ist zu. Öffne die Leiche erneut, dann wird automatisch vergeben."])
        else
            self:Print(L["Das Item liegt nicht im geöffneten Lootfenster. Bitte die Leiche erneut öffnen."])
        end
        return
    end
    local index, cand = self:FindLootCandidate(slot, entry)
    if not index then
        if cand == "ambiguous" then
            self:Print(L("Mehrere Spieler passen zu „%s“ – bitte %s von Hand über das Plündermeister-Menü vergeben.", entry.winner, entry.link))
        else
            self:Print(entry.winner .. L[" kann das Item nicht erhalten (nicht in Reichweite oder nicht berechtigt)."]
                .. (auto and L[" Bitte von Hand vergeben."] or ""))
        end
        return
    end
    self:BeginAward(entry, slot, self:ShortName(cand))
    self.awarding = true
    GiveMasterLoot(slot, index)
    self.awarding = nil
end

-- Vergabe am Addon vorbei (Blizzard-Plündermeister-Menü) trotzdem erfassen – ebenfalls erst nach Bestätigung
if GiveMasterLoot then
    hooksecurefunc("GiveMasterLoot", function(slot, index)
        if LC.awarding or not LC.db then return end
        local cand = GetMasterLootCandidate(slot, index)
        local link = GetLootSlotLink(slot)
        if not cand or not link then return end
        local match
        for _, entry in ipairs(LC.lootItems) do
            if not entry.test and not entry.awarded and not entry.pending and not entry.otherCorpse and not entry.inBags and entry.link == link then
                if entry.slot == slot then match = entry break end
                match = match or entry
            end
        end
        if match then LC:BeginAward(match, slot, LC:ShortName(cand)) end
    end)
end

-- Bestätigung 1: der Loot-Platz wird leer (Item hat die Leiche verlassen)
function LC:PendingForSlot(slot)
    for _, entry in ipairs(self.lootItems) do
        if entry.pending and not entry.otherCorpse and entry.pending.slot == slot then return entry end
    end
end

-- Bestätigung 2: Systemchat „X erhält Beute: [Item]“ (falls das Lootfenster schon zu ist)
local lootPatterns
local function FormatToPattern(fmt)
    local p = fmt:gsub("%%%d%$([sd])", "%%%1")
    p = p:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1")
    p = p:gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)")
    return "^" .. p .. "$"
end
local function LootPatterns()
    if lootPatterns then return lootPatterns end
    lootPatterns = {}
    for _, g in ipairs({ "LOOT_ITEM", "LOOT_ITEM_MULTIPLE" }) do
        if type(_G[g]) == "string" then lootPatterns[#lootPatterns + 1] = { p = FormatToPattern(_G[g]), self = false } end
    end
    for _, g in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE" }) do
        if type(_G[g]) == "string" then lootPatterns[#lootPatterns + 1] = { p = FormatToPattern(_G[g]), self = true } end
    end
    return lootPatterns
end

LC:On("CHAT_MSG_LOOT", function(self, msg)
    if not msg then return end
    if not next(self.pendingAwards) then return end
    for _, lp in ipairs(LootPatterns()) do
        local a, b = msg:match(lp.p)
        if a then
            local who, item = a, b
            if lp.self then who, item = self:PlayerName(), a end
            for e in pairs(self.pendingAwards) do
                local p = e.pending
                if p and item and item:find(self:ItemIDFromLink(p.link) and ("item:" .. self:ItemIDFromLink(p.link) .. ":") or p.link, 1, true)
                    and self:NamesMatch(who, p.winner) then
                    self:ConfirmAward(e)
                    return
                end
            end
            return
        end
    end
end)

------------------------------------------------------------------------
-- Abbrechen
------------------------------------------------------------------------
function LC:CancelAll()
    local any = false
    if self.active then
        local a = self.active
        if a.timer then a.timer:Cancel() end
        self.active = nil
        a.entry.status = "offen"
        for _, v in pairs(a.voters) do self:SendTo(v.target, "E", a.sid, L["Abstimmung abgebrochen"]) end
        for _, r in ipairs(a.recused) do
            if r.target then self:SendTo(r.target, "E", a.sid, L["Abstimmung abgebrochen"]) end
        end
        self:Announce(L["Council-Abstimmung für "] .. a.entry.link .. L[" abgebrochen."], a.test)
        self:NetItem(a.entry, "RC")
        any = true
    end
    if self.roll then
        local r = self.roll
        if r.timer then r.timer:Cancel() end
        self.roll = nil
        r.entry.status = "offen"
        self:Announce(L["Würfelrunde für "] .. r.entry.link .. L[" abgebrochen."], r.entry.test)
        self:NetItem(r.entry, "RC")
        any = true
    end
    for _, e in ipairs(self.queue) do e.status = "offen" end
    wipe(self.queue)
    -- Wartende Items (Reservierer offline) starten danach nicht mehr von selbst
    for _, e in pairs(self.itemState) do
        if e.held then
            e.held, e.heldAt = nil, nil
            any = true
        end
    end
    self:ClearTestEntries()   -- abgebrochene Tests verschwinden aus der Liste
    if not any then self:Print(L["Nichts aktiv."]) end
    self:RefreshUI()
end

------------------------------------------------------------------------
-- Testmodus
------------------------------------------------------------------------
function LC:StartTest(arg)
    arg = arg or ""
    self:ClearTestEntries()   -- alte, liegengebliebene Tests entfernen
    -- Ohne Angabe: ein eigenes Council-Item (19019 gibt es in Forever evtl. nicht)
    local anyCouncil
    for id in pairs(self.db.councilItems or {}) do
        id = tonumber(id)
        if id and (not anyCouncil or id < anyCouncil) then anyCouncil = id end
    end
    local itemID = self:ItemIDFromLink(arg) or tonumber(arg) or anyCouncil or 19019
    local link = arg:match("|c.-|r") or self:ItemLink(itemID)
    local entry = {
        key = "test:" .. GetTime(), itemID = itemID, link = link, isCouncil = true,
        status = "offen", test = true,
        testReservers = {
            { name = "Anna", att = 100, parse = 82, eng = 5 },
            { name = "Ben",  att = 88,  parse = 64, eng = 4 },
            { name = "Carl", att = 75,  parse = 91, eng = 3, cooldown = true },
            { name = "Dora", att = 50,  parse = 45, eng = 2 },
            { name = self:PlayerName(), att = 63, parse = 70, eng = 3 },   -- du selbst, damit du würfeln kannst
        },
    }
    table.insert(self.lootItems, entry)
    self:Print(L["Testmodus: Council-Ablauf für "] .. link .. L[" (Ansagen erscheinen nur lokal). "]
        .. L["Tipp: Stimme mit „Aussetzen“ für dich selbst, um den Hinweis für ausgeschlossene Spieler zu sehen."])
    self:ShowMainFrame("loot")
    self:NetLoot({ entry }, true)
    self:Enqueue(entry)
end

------------------------------------------------------------------------
-- Council-Mitglied: Abstimmung empfangen und Stimme abgeben
------------------------------------------------------------------------
function LC:VoteSessionBegin(sender, sid, timeout, recused, link, need, size)
    self.voteSession = {
        owner = sender, sid = sid, timeout = timeout, recused = recused, link = link,
        itemID = self:ItemIDFromLink(link), candidates = {}, voted = false,
        need = need or 2, size = size or 3,
    }
end

function LC:VoteSessionCandidates(sender, sid, payload)
    local s = self.voteSession
    if not s or s.sid ~= sid or self:NameKey(sender) ~= self:NameKey(s.owner) or not payload then return end
    for item in payload:gmatch("[^;]+") do
        local name, score, att, parse, eng, flags = strsplit(":", item)
        table.insert(s.candidates, {
            name = self:CleanText(name, 40), score = tonumber(score), att = tonumber(att),
            parse = tonumber(parse), eng = tonumber(eng), flags = flags or "",
        })
    end
    -- Kommt die Liste erst nach dem Popup an (verlorene Reihenfolge im Netz), Fenster neu aufbauen
    if s.expires then self:ShowVoteFrame(s, true) end
end

function LC:VoteSessionShow(sender, sid)
    local s = self.voteSession
    if not s or s.sid ~= sid or self:NameKey(sender) ~= self:NameKey(s.owner) then return end
    s.expires = GetTime() + s.timeout
    self:ShowVoteFrame(s)
    if SOUNDKIT and SOUNDKIT.READY_CHECK then pcall(PlaySound, SOUNDKIT.READY_CHECK, "Master") end
    if FlashClientIcon then pcall(FlashClientIcon) end
end

function LC:SubmitVote(decision, names, reason)
    local s = self.voteSession
    if not s or s.voted or s.recused or s.ended then return false, L["Keine offene Abstimmung."] end
    if s.expires and GetTime() > s.expires then return false, L["Die Zeit ist abgelaufen."] end
    if decision == "LIMIT" and #names == 0 then return false, L["Für „Eingrenzen“ mindestens einen Spieler anhaken."] end
    if decision == "SKIP" and #names ~= 1 then return false, L["Für „Aussetzen“ genau einen Spieler anhaken."] end
    s.voted = true
    s.myVote = { decision = decision, names = names, reason = reason }
    self:SendTo(s.owner, "V", s.sid, decision, table.concat(names, ","), self:CleanText(reason, 120))
    return true
end

function LC:VoteSessionEnd(sender, sid, text)
    local s = self.voteSession
    if not s or s.sid ~= sid or self:NameKey(sender) ~= self:NameKey(s.owner) then return end
    s.ended = true
    s.result = text
    -- Council-Mitglieder führen ein eigenes Protokoll (die Leitung protokolliert selbst ausführlich)
    if not self:IsMe(sender) then
        local votes = {}
        if s.myVote then
            votes[1] = { name = self:PlayerName(), decision = s.myVote.decision, names = s.myVote.names, reason = s.myVote.reason }
        end
        self:AddLog({ itemID = s.itemID, link = s.link, result = text, council = true, votes = votes,
            recused = s.recused and { self:PlayerName() } or nil })
    end
    self:UpdateVoteFrame()
    C_Timer.After(6, function()
        if LC.voteSession == s then LC:HideVoteFrame() end
    end)
end

------------------------------------------------------------------------
-- Verwahrung: Item eines offline Reservierers selbst nehmen und später per Handel verteilen
--   entry.inBags = true   Item liegt in den Taschen des Plündermeisters (zählt NICHT als seins)
--   entry.bagsTime        Zeitpunkt (time()), ab dem die 2 Stunden für den Handel laufen
--   entry.awaitTrade      Gewinner steht fest, Handel steht aus
-- Damit ein /reload nichts vergisst, liegt die Verwahrung zusätzlich in db.escrow.
------------------------------------------------------------------------
local TRADE_WINDOW = 7200   -- seelengebundene Raid-Items lassen sich 2 Stunden lang handeln

function LC:SaveEscrow(e)
    if not e or e.test then return end
    self.db.escrow = self.db.escrow or {}
    self.db.escrow[e.key] = {
        itemID = e.itemID, link = e.link, held = e.held, time = e.bagsTime, winner = e.winner,
        winnerFull = e.winnerFull, isCouncil = e.isCouncil, lid = e.lid, idx = e.idx, warned = e.tradeWarned,
        holder = e.holder, holderFull = e.holderFull,
    }
end

function LC:RemoveEscrow(e)
    if e and self.db.escrow then self.db.escrow[e.key] = nil end
end

-- Wartendes Item aus der Leiche in die eigenen Taschen nehmen
-- collect = true: „Alles einsammeln“ (auch ohne wartenden Reservierer, leise Meldungen)
function LC:TakeIntoBags(entry, collect)
    if not entry or (not entry.held and not collect) or entry.inBags or entry.awarded or entry.taking or entry.pending then return end
    local slot
    for s = 1, GetNumLootItems() do
        if GetLootSlotLink(s) == entry.link then slot = s break end
    end
    if not slot then
        if not collect then self:Print(L["Das Item liegt nicht im geöffneten Lootfenster. Bitte die Leiche erneut öffnen."]) end
        return
    end
    -- Ziel beim Einsammeln (z. B. jemand mit viel Taschenplatz); nicht erreichbar: ich selbst
    local want = collect and self.db.config.collector or nil
    if want and self:IsMe(want) then want = nil end
    local index, holderFull
    for i = 1, 40 do
        local cand = GetMasterLootCandidate(slot, i)
        if cand and want and self:NamesMatch(cand, want) then index, holderFull = i, cand break end
    end
    if want and not index then
        self:Print(self.T.HEX.warn .. L("%s kann %s gerade nicht erhalten (nicht in Reichweite?) – du nimmst es selbst.", want, entry.link) .. "|r")
    end
    if not index then
        for i = 1, 40 do
            local cand = GetMasterLootCandidate(slot, i)
            if cand and self:IsMe(cand) then index = i break end
        end
    end
    if not index then
        self:Print(collect and L("%s kannst du nicht selbst erhalten – es bleibt in der Leiche.", entry.link)
            or L["Du kannst dieses Item nicht selbst erhalten."])
        return
    end
    local t = { slot = slot, collect = collect, holderFull = holderFull, holder = holderFull and self:ShortName(holderFull) }
    entry.taking = t
    t.timer = C_Timer.NewTimer(4, function()
        if entry.taking == t then
            entry.taking = nil
            LC:Print(LC.T.HEX.warn .. (t.holder and L("%s konnte nicht an %s gegeben werden (Taschen voll?).", entry.link, t.holder)
                or L("%s konnte nicht genommen werden (Taschen voll?).", entry.link)) .. "|r")
            LC:RefreshUI()
        end
    end)
    self.awarding = true
    GiveMasterLoot(slot, index)
    self.awarding = nil
    self:RefreshUI()
end

-- Der Loot-Platz ist leer: das Item ist in meinen Taschen
function LC:ConfirmTake(entry)
    local t = entry.taking
    if t and t.timer then t.timer:Cancel() end
    entry.taking = nil
    entry.inBags = true
    entry.bagsTime = time()
    entry.holder, entry.holderFull = t and t.holder or nil, t and t.holderFull or nil
    self:SaveEscrow(entry)
    if not (t and t.collect) then
        local names = table.concat(entry.held or {}, ", ")
        if self.db.config.chatVerbose then self:Announce(L("%s nimmt der Plündermeister in Verwahrung, bis %s wieder da ist.", entry.link, names)) end
        self:Print(L("%s ist in deiner Verwahrung. Gewinnt jemand anderes, handel es ihm innerhalb von 2 Stunden.", entry.link))
    end
    -- Gewinner stand schon fest (z. B. Würfeln lief, während eingesammelt wurde): jetzt handeln
    if entry.winner and not entry.awarded then self:EscrowWinner(entry) end
    self:RefreshUI()
end

-- Freie Taschenplätze (nur normale Taschen, keine Spezialtaschen)
local function FreeBagSlots()
    local get = (C_Container and C_Container.GetContainerNumFreeSlots) or GetContainerNumFreeSlots
    if not get then return nil end
    local n = 0
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        local ok, free, family = pcall(get, bag)
        if ok and free and (not family or family == 0) then n = n + free end
    end
    return n
end

-- „Alles einsammeln“: Items dieser Leiche nacheinander in die eigenen Taschen nehmen.
-- Gewürfelt wird wie gewohnt (sofort oder später); den Gewinnern handelt der Plündermeister die Items.
function LC:CollectLoot(here)
    local auto = self.db.config.autoAward
    local list = {}
    for _, e in ipairs(here or {}) do
        -- Steht der Gewinner schon fest und wird automatisch vergeben, bekommt er es direkt
        local direct = e.winner and auto and not e.dupe
        if not e.test and not e.belowThreshold and not e.inBags and not e.awarded and not e.pending
            and not e.taking and not e.looted and not direct then
            list[#list + 1] = e
        end
    end
    if #list == 0 then return end
    local other = self.db.config.collector and not self:IsMe(self.db.config.collector)
    local free = (not other) and FreeBagSlots() or nil
    if free and free < #list then
        self:Print(self.T.HEX.warn .. L("Nur %d freie Plätze in den Taschen – %d Item(s) bleiben in der Leiche.", free, #list - free) .. "|r")
        for i = #list, free + 1, -1 do list[i] = nil end
        if #list == 0 then return end
    end
    self:Print(other and L("%d Item(s) gehen an %s. Gewinner bekommen sie per Handel (2 Stunden Zeit).", #list, self.db.config.collector)
        or L("Sammle %d Item(s) ein. Gewinner bekommen sie per Handel (2 Stunden Zeit).", #list))
    local i = 0
    local function step()
        i = i + 1
        local e = list[i]
        if not e or (GetNumLootItems() or 0) == 0 then return end
        LC:TakeIntoBags(e, true)
        C_Timer.After(0.2, step)
    end
    step()
end

-- Einstellung „Alles einsammeln“ umschalten (Loot-Seite)
-- Beim Einschalten fragen, wer den Loot bekommt (leer = ich selbst)
function LC:SetCollectAll(on)
    if on and not self.db.config.collectAll then
        if not StaticPopup_Show("LIGHTCOUNCIL_COLLECTOR", L["Light Council: Wer bekommt den eingesammelten Loot?\n\nLeer lassen = du selbst. Sonst Vor- und Nachname oder den Spieler vorher anvisieren (z. B. jemand mit viel Taschenplatz)."]) then
            self:SetCollector(self.db.config.collector)
        end
        self:RefreshUI()   -- Häkchen erst nach der Bestätigung
        return
    end
    self.db.config.collectAll = on and true or false
    if on then
        self:SetCollector(self.db.config.collector)
    else
        self:Print(L["Alles einsammeln ist aus: Gewinner bekommen ihr Item wieder direkt aus der Leiche."])
    end
    self:RefreshUI()
end

-- Ziel festlegen (nil/"" = ich selbst) und „Alles einsammeln“ einschalten
function LC:SetCollector(name)
    name = name and strtrim(name):gsub("%s+", " ") or ""
    if name == "" or self:IsMe(name) then name = nil end
    self.db.config.collector = name
    self.db.config.collectAll = true
    if name and IsInGroup() and not self:FindByName(self:GetGroupMembers(), name) then
        self:Print(self.T.HEX.warn .. L("%s ist nicht in deiner Gruppe – bis dahin nimmst du die Items selbst.", name) .. "|r")
    end
    if name then
        self:Print(L("Alles einsammeln ist an: Beim Öffnen einer Leiche gehen die Items an %s und werden den Gewinnern innerhalb von 2 Stunden gehandelt.", name))
    else
        self:Print(L["Alles einsammeln ist an: Beim Öffnen einer Leiche kommen die Items in deine Taschen. Den Gewinnern handelst du sie innerhalb von 2 Stunden."])
    end
    if self:IsMasterLooter() then
        self:Announce(name and L("Der Loot wird bei %s gesammelt und per Handel verteilt. Gewürfelt wird wie gewohnt.", name)
            or L["Der Plündermeister sammelt den Loot ein und verteilt ihn per Handel. Gewürfelt wird wie gewohnt."])
        if (GetNumLootItems() or 0) > 0 and not self:IsPaused() then self:CollectLoot(self:CurrentCorpseItems()) end
    end
    self:RefreshUI()
end

StaticPopupDialogs["LIGHTCOUNCIL_COLLECTOR"] = {
    text = "%s", button1 = OKAY, button2 = CANCEL, hasEditBox = true, editBoxWidth = 260,
    OnShow = function(self)
        local eb = self.editBox or self.EditBox or _G[self:GetName() .. "EditBox"]
        if not eb then return end
        local name = (UnitIsPlayer("target") and not UnitIsUnit("target", "player")) and LC:UnitFullName("target")
            or LC.db.config.collector or ""
        eb:SetText(name or "")
        eb:HighlightText()
    end,
    OnAccept = function(self)
        local eb = self.editBox or self.EditBox or _G[self:GetName() .. "EditBox"]
        LC:SetCollector(eb and eb:GetText() or "")
    end,
    OnCancel = function() LC:RefreshUI() end,
    EditBoxOnEnterPressed = function(self) local p = self:GetParent() p.button1:Click() end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

-- Gewinner eines Items in Verwahrung: handeln (oder gleich verbuchen, wenn ich selbst gewinne)
function LC:EscrowWinner(entry)
    local holder = entry.holder
    if holder and self:IsMe(holder) then holder = nil end
    if (holder and self:NamesMatch(entry.winner, holder)) or (not holder and self:IsMe(entry.winner)) then
        self:MarkAwarded(entry, entry.winner)   -- hat es schon in den Taschen
        return
    end
    entry.awaitTrade = true
    self:SaveEscrow(entry)
    local m = self:FindByName(self:GetGroupMembers(), entry.winner)
    local target = (type(m) == "table" and m.fullName) or entry.winnerFull or entry.winner
    if holder then
        -- Ein anderer hat das Item: ihn bitten zu handeln; mit Addon meldet er den Handel zurück
        local ht = entry.holderFull or holder
        self:Print(LC.T.HEX.warn .. L("%s liegt bei %s: Handel an %s steht aus.", entry.link, holder, entry.winner) .. "|r")
        pcall(SendChatMessage, L("[Light Council] Bitte handel %s an %s.", entry.link, entry.winner), "WHISPER", nil, ht)
        self:SendTo(ht, "KT", tostring(entry.itemID), self:CleanText(target, 60))
        pcall(SendChatMessage, L("[Light Council] Du hast %s gewonnen – %s handelt es dir.", entry.link, holder), "WHISPER", nil, target)
    else
        self:Print(LC.T.HEX.warn .. L("%s ist in deiner Verwahrung: handel es an %s.", entry.link, entry.winner) .. "|r")
        pcall(SendChatMessage, L("[Light Council] Du hast %s gewonnen – der Plündermeister handelt es dir.", entry.link), "WHISPER", nil, target)
    end
    self:RefreshUI()
end

-- Sammler-Seite: Auftrag vom Plündermeister merken und beim Handel zurückmelden
LC.collectTasks = {}
function LC:OnCollectTask(sender, p)
    if not self:IsTrustedLeader(sender) then return end
    local itemID, winner = tonumber(p[2]), self:CleanText(p[3] or "", 60)
    if not itemID or winner == "" then return end
    table.insert(self.collectTasks, { itemID = itemID, winner = winner, from = sender, at = time() })
    self:Print(LC.T.HEX.warn .. L("Light Council: Bitte handel %s an %s (innerhalb von 2 Stunden).", self:ItemLink(itemID), self:ShortName(winner)) .. "|r")
end

-- Plündermeister: der Sammler meldet einen abgeschlossenen Handel
function LC:OnCollectDone(sender, p)
    local itemID, partner = tonumber(p[2]), self:CleanText(p[3] or "", 60)
    if not itemID or partner == "" then return end
    for _, e in pairs(self.itemState) do
        if e.inBags and e.winner and not e.awarded and e.itemID == itemID and e.holder
            and self:NamesMatch(e.holder, sender) and self:NamesMatch(e.winner, partner) then
            self:MarkAwarded(e, e.winner)
            self:Print(LC.T.HEX.good .. L("%s hat %s an %s gehandelt – verbucht.", e.holder, e.link, e.winner) .. "|r")
            return
        end
    end
end

-- Handel erkennen: was habe ich angeboten, an wen, und ist der Handel abgeschlossen?
local trade = {}
local function TradeItems()
    local ids = {}
    for i = 1, 6 do
        local link = GetTradePlayerItemLink and GetTradePlayerItemLink(i)
        local id = link and LC:ItemIDFromLink(link)
        if id then ids[#ids + 1] = id end
    end
    return ids
end
LC:On("TRADE_SHOW", function(self)
    trade = { partner = self:UnitFullName("NPC") or UnitName("NPC"), items = {} }
end)
LC:On("TRADE_PLAYER_ITEM_CHANGED", function() if trade.partner then trade.items = TradeItems() end end)
LC:On("TRADE_ACCEPT_UPDATE", function() if trade.partner then trade.items = TradeItems() end end)
LC:On("UI_INFO_MESSAGE", function(self, a, b)
    local msg = (type(b) == "string" and b) or (type(a) == "string" and a) or nil
    if not msg or not ERR_TRADE_COMPLETE or msg ~= ERR_TRADE_COMPLETE or not trade.partner then return end
    for _, id in ipairs(trade.items or {}) do
        local done
        for _, e in pairs(self.itemState) do
            if e.inBags and e.winner and not e.awarded and e.itemID == id and (not e.holder or self:IsMe(e.holder))
                and self:NamesMatch(e.winner, trade.partner) then
                self:MarkAwarded(e, e.winner)
                self:Print(LC.T.HEX.good .. L("%s an %s gehandelt – verbucht.", e.link, e.winner) .. "|r")
                done = true
                break
            end
        end
        -- Ich sammle für den Plündermeister: Handel zurückmelden
        if not done then
            for i, k in ipairs(self.collectTasks) do
                if k.itemID == id and self:NamesMatch(k.winner, trade.partner) then
                    self:SendTo(k.from, "KD", tostring(id), self:CleanText(trade.partner, 60))
                    self:Print(LC.T.HEX.good .. L("%s an %s gehandelt – dem Plündermeister gemeldet.", self:ItemLink(id), self:ShortName(k.winner)) .. "|r")
                    table.remove(self.collectTasks, i)
                    break
                end
            end
        end
    end
    trade = {}
end)

-- Nach /reload: Verwahrung wiederherstellen; kurz vor Ablauf der 2 Stunden erinnern
LC:On("PLAYER_LOGIN", function(self)
    local now = time()
    for key, s in pairs(self.db.escrow or {}) do
        if type(s) ~= "table" or not s.itemID or now - (s.time or 0) > TRADE_WINDOW + 3600 then
            self.db.escrow[key] = nil
        elseif not self.itemState[key] then
            self.itemState[key] = {
                key = key, itemID = s.itemID, link = s.link or self:ItemLink(s.itemID), status = "offen",
                isCouncil = s.isCouncil, inBags = true, bagsTime = s.time, held = s.held,
                winner = s.winner, winnerFull = s.winnerFull, awaitTrade = s.winner and true or nil,
                lid = s.lid, idx = s.idx, tradeWarned = s.warned, autoStarted = true,
                holder = s.holder, holderFull = s.holderFull,
            }
            table.insert(self.lootItems, self.itemState[key])   -- gleich auf der Loot-Seite sichtbar
        end
    end
    C_Timer.NewTicker(60, function()
        for _, e in pairs(LC.itemState) do
            if e.inBags and not e.awarded and e.bagsTime and not e.tradeWarned and time() - e.bagsTime > TRADE_WINDOW - 900 then
                e.tradeWarned = true
                LC:SaveEscrow(e)
                LC:Print(LC.T.HEX.warn .. L("%s ist seit fast 2 Stunden in deiner Verwahrung – bald lässt es sich nicht mehr handeln.", e.link) .. "|r")
            end
        end
    end)
end)

------------------------------------------------------------------------
-- Passen: ein berechtigter Raider will das Item nicht (zählt wie ein Wurf, damit die Runde früher endet)
------------------------------------------------------------------------
function LC:OnRaidPass(lid, idx, sender)
    local r = self.roll
    if not r or not r.entry or r.entry.lid ~= lid or r.entry.idx ~= idx then return end
    local key = self:NameKey(sender)
    if r.allowed then
        local n, k = self:FindByName(r.allowed, sender)
        if not n then return end
        key = k
    end
    r.passes = r.passes or {}
    if not key or r.rolls[key] or r.passes[key] then return end
    r.passes[key] = true
    r.count = r.count + 1
    self:RefreshUI()
    if r.rollers and r.count >= #r.rollers then self:FinishRoll() end
end

------------------------------------------------------------------------
-- Entzaubern: Item an den Entzauberer geben (zählt nicht als Loot eines Spielers)
------------------------------------------------------------------------
StaticPopupDialogs["LIGHTCOUNCIL_ENCHANTER"] = {
    text = "%s", button1 = OKAY, button2 = CANCEL, hasEditBox = true, editBoxWidth = 260,
    OnShow = function(self)
        local eb = self.editBox or self.EditBox or _G[self:GetName() .. "EditBox"]
        if not eb then return end
        local name = UnitIsPlayer("target") and LC:UnitFullName("target") or LC.db.config.enchanter or ""
        eb:SetText(name or "")
        eb:HighlightText()
    end,
    OnAccept = function(self, entry)
        local eb = self.editBox or self.EditBox or _G[self:GetName() .. "EditBox"]
        local name = eb and strtrim(eb:GetText() or ""):gsub("%s+", " ") or ""
        LC.db.config.enchanter = (name ~= "") and name or nil
        if name ~= "" then
            LC:Print(L("Entzauberer: %s", name))
            if entry then LC:Disenchant(entry) end
        end
        LC:RefreshUI()
    end,
    EditBoxOnEnterPressed = function(self) local p = self:GetParent() p.button1:Click() end,
    EditBoxOnEscapePressed = function(self) self:GetParent():Hide() end,
    timeout = 0, whileDead = true, hideOnEscape = true,
}

function LC:AskEnchanter(entry)
    local dlg = StaticPopup_Show("LIGHTCOUNCIL_ENCHANTER", L["Light Council: Wer entzaubert? (Vor- und Nachname – oder den Spieler vorher anvisieren)"])
    if dlg then dlg.data = entry end
end

function LC:Disenchant(entry)
    if not entry or entry.awarded or entry.pending or entry.test then return end
    if (self.active and self.active.entry == entry) or (self.roll and self.roll.entry == entry) then return end
    local ench = self.db.config.enchanter
    if not ench or ench == "" then return self:AskEnchanter(entry) end
    -- aus der Warteschlange nehmen, falls dort
    for i, e in ipairs(self.queue) do if e == entry then table.remove(self.queue, i) break end end
    entry.held, entry.heldAt = nil, nil
    entry.de = true
    entry.dupe = nil
    entry.winner, entry.winnerFull = self:ShortName(ench), ench
    entry.winRoll, entry.winOS = nil, nil
    entry.wonAt = GetTime()
    entry.giveFailed, entry.giveFailedHard, entry.autoRetried = nil, nil, nil
    entry.status = L["wird entzaubert"]
    self:Announce(L("%s wird entzaubert (%s).", entry.link, entry.winner))
    self:NetItem(entry, "RD", self:CleanText(ench, 40))
    self:AddLog({ itemID = entry.itemID, link = entry.link, winner = entry.winner,
        result = L("Entzaubert von %s (Plündermeister: %s).", entry.winner, self:PlayerName()) })
    if entry.inBags then
        self:EscrowWinner(entry)
    else
        self:AwardLoot(entry)
    end
    self:RefreshUI()
end

------------------------------------------------------------------------
-- Splitter: Der Entzauberer meldet, was beim Entzaubern herauskam (Protokoll beim Council)
--   SL~zeit~itemID:anzahl,…
------------------------------------------------------------------------
local function IsEnchantingMat(id)
    local getInstant = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not getInstant then return false end
    local _, _, _, _, _, classID, subID = getInstant(id)
    return classID == 7 and subID == 12   -- Handwerkswaren: Verzauberkunst
end

function LC:RecordShards(who, parts)
    local texts, first = {}, nil
    for _, p in ipairs(parts) do
        local id, n = p:match("^(%d+):(%d+)$")
        id, n = tonumber(id), tonumber(n)
        if id and n then
            first = first or id
            texts[#texts + 1] = n .. "× " .. self:ItemLink(id)
        end
    end
    if #texts == 0 then return end
    self:AddLog({ kind = "de", itemID = first, link = L["Entzauberung"],
        result = L("%s hat entzaubert: %s", self:ShortName(who), table.concat(texts, ", ")), winner = self:ShortName(who) })
    self:RefreshUI()
end

LC:On("LOOT_OPENED", function(self)
    if (self.pendingDE or 0) <= 0 then return end
    -- Entzaubern nicht passiert (z. B. von Hand vergeben): nach 30 Minuten nicht mehr als Splitter werten
    if GetTime() - (self.pendingDEAt or 0) > 1800 then self.pendingDE = 0 return end
    local guid = GetLootSourceInfo and GetLootSourceInfo(1)
    local parts, allMats = {}, true
    for slot = 1, GetNumLootItems() do
        local id = self:ItemIDFromLink(GetLootSlotLink(slot))
        local _, _, qty = GetLootSlotInfo(slot)
        if id then
            parts[#parts + 1] = id .. ":" .. (qty or 1)
            if not IsEnchantingMat(id) then allMats = false end
        end
    end
    -- Entzaubern öffnet ein Lootfenster mit dem Item als Quelle (bzw. nur Verzauberkunst-Material)
    if #parts == 0 or not ((guid and guid:match("^Item")) or allMats) then return end
    self.pendingDE = self.pendingDE - 1
    self:RecordShards(self:PlayerName(), parts)
    local msg = strjoin("~", "SL", tostring(time()), table.concat(parts, ","))
    if IsInGuild() then self:SendLow(msg, "GUILD") end
    if IsInRaid() then self:SendLow(msg, "RAID") end
end)
