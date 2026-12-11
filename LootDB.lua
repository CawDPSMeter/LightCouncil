-- Light Council – Raid-Loot-Datenbank (Raids -> Bosse -> Items), nur Raids
--   AtlasLoot Forever : AtlasLoot.ItemDB.Storage["AtlasLootClassic_DungeonsAndRaids"]
--   Naowh Forever     : NaowhForever.Journal.Dungeons()  (mit Drop-Chancen, Raids haben "raid = 10/20/40")
-- Jeder wählt die Quelle selbst (Einstellung lootSource): "auto" = alle installierten zusammengeführt.
local _, LC = ...
local L = LC.L

local ATLAS_DATA = "AtlasLootClassic_DungeonsAndRaids"

local function IsLoaded(name)
    if C_AddOns and C_AddOns.IsAddOnLoaded then return C_AddOns.IsAddOnLoaded(name) end
    return IsAddOnLoaded and IsAddOnLoaded(name)
end

local function LoadOnDemand(name)
    if C_AddOns and C_AddOns.LoadAddOn then return C_AddOns.LoadAddOn(name) end
    return LoadAddOn(name)
end

local function CleanName(s)
    s = tostring(s or "?")
    s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", "")
    return strtrim(s)
end

-- Gleiche Instanzen aus verschiedenen Quellen erkennen: "The Barrow Deeps" = "Barrow Deeps",
-- "Onyxia's Lair" = "Onyxias Lair", "Mount Hyjal" = "Hyjal Summit"
local ALIASES = {
    mounthyjal = "hyjalsummit",
    onyxia = "onyxiaslair",
    barrowdeepsraid = "barrowdeeps",
}
local function NormKey(name)
    local s = CleanName(name):lower()
    s = s:gsub("^the%s+", ""):gsub("[^%w]", "")
    return ALIASES[s] or s
end
local function NormBoss(name)
    return (CleanName(name):lower():gsub("^the%s+", ""):gsub("[^%w]", ""))
end

------------------------------------------------------------------------
-- Quellen
------------------------------------------------------------------------
LC.LOOT_SOURCES = {
    { key = "auto",  label = "Automatisch" },
    { key = "atlas", label = "AtlasLoot" },
    { key = "naowh", label = "Naowh Forever" },
}

function LC:LootSourceAvailable(key)
    if key == "auto" then return true end
    if key == "atlas" then return AtlasLoot ~= nil and AtlasLoot.ItemDB ~= nil end
    if key == "naowh" then
        local ns = _G.NaowhForever
        return ns ~= nil and ns.Journal ~= nil and type(ns.Journal.Dungeons) == "function"
    end
    return false
end

function LC:GetLootSource()
    local s = self.db.config.lootSource or "auto"
    if s ~= "auto" and not self:LootSourceAvailable(s) then return "auto" end
    return s
end

function LC:GetLootSourceLabel(key)
    for _, s in ipairs(self.LOOT_SOURCES) do
        if s.key == key then return L[s.label] end
    end
    return key
end

function LC:SetLootSource(key)
    self.db.config.lootSource = key
    self.lootCache = nil
    self:RefreshUI()
end

-- Nächste installierte Quelle (für den Umschalt-Knopf)
function LC:CycleLootSource()
    local list, cur = self.LOOT_SOURCES, self:GetLootSource()
    local idx = 1
    for i, s in ipairs(list) do if s.key == cur then idx = i end end
    for step = 1, #list do
        local s = list[(idx - 1 + step) % #list + 1]
        if self:LootSourceAvailable(s.key) then
            self:SetLootSource(s.key)
            return
        end
    end
end

------------------------------------------------------------------------
-- Sammeln: jede Quelle liefert Instanzen in einheitlicher Form
--   { name, forever, bosses = { { name, items = { id, … }, chance = { [id] = % } } } }  – nur Raids
------------------------------------------------------------------------
local function ReadAtlas(out)
    if not (AtlasLoot and AtlasLoot.ItemDB and AtlasLoot.ItemDB.Storage) then return end
    if not IsLoaded(ATLAS_DATA) then
        local ok = LoadOnDemand(ATLAS_DATA)
        if not ok then return end
    end
    local storage = AtlasLoot.ItemDB.Storage[ATLAS_DATA]
    if not storage then return end
    local ctypes = (storage.GetContentTypes and storage:GetContentTypes()) or {}
    for key, inst in pairs(storage) do
        if type(key) == "string" and key ~= "__atlaslootdata" and type(inst) == "table" and type(inst.items) == "table" and inst.ContentType then
            local ctName = ((ctypes[inst.ContentType] or {})[1] or ""):lower()
            local isDungeon = ctName:find("dungeon") or ctName:find("instanz")
            local isRaid = not isDungeon and (ctName:find("raid") or ctName:find("schlacht") or ctName:find("%d%d"))
            if isRaid then
                -- Schlüssel sprachunabhängig: englischer Name aus den Daten bzw. der Tabellenschlüssel ("MoltenCore").
                -- (Bis 0.19.0 kam er aus dem übersetzten Namen – dann landeten Reservierungen aus Clients
                -- verschiedener Sprachen unter getrennten Raids, kyrillische Namen sogar unter "".)
                local keyName = (type(inst.name) == "string" and inst.name ~= "") and inst.name or nil
                if not keyName then
                    keyName = key:gsub("(%l)(%u)", "%1 %2")
                    keyName = keyName:gsub("(%l)of ", "%1 of "):gsub(" Ahn Qiraj", " Ahn'Qiraj")
                end
                -- Anzeige in der Sprache des Clients
                local display
                if type(inst.GetName) == "function" then
                    local ok, n = pcall(inst.GetName, inst, true)
                    if ok and type(n) == "string" and n ~= "" and n ~= key then display = n end
                end
                local entry = { name = CleanName(keyName), display = CleanName(display or keyName),
                    instanceID = tonumber(inst.InstanceID),
                    forever = ctName:find("forever") ~= nil, bosses = {} }
                for _, boss in ipairs(inst.items) do
                    if type(boss) == "table" then
                        local items, seen = {}, {}
                        for dk, dv in pairs(boss) do
                            if type(dk) == "number" and type(dv) == "table" then
                                for _, e in ipairs(dv) do
                                    local id = type(e) == "table" and e[2]
                                    if type(id) == "number" and id > 0 and not seen[id] then
                                        seen[id] = true
                                        items[#items + 1] = id
                                    end
                                end
                            end
                        end
                        if #items > 0 then
                            entry.bosses[#entry.bosses + 1] = { name = CleanName(boss.name), items = items, chance = {} }
                        end
                    end
                end
                if #entry.bosses > 0 then out[#out + 1] = entry end
            end
        end
    end
end

local function ReadNaowh(out)
    local ns = _G.NaowhForever
    if not (ns and ns.Journal and type(ns.Journal.Dungeons) == "function") then return end
    local ok, list = pcall(ns.Journal.Dungeons)
    if not ok or type(list) ~= "table" then return end
    for _, d in ipairs(list) do
        if type(d) == "table" and d.raid and type(d.wings) == "table" then
            local entry = { name = CleanName(d.english or d.name or d.key), display = CleanName(d.name or d.key),
                forever = d.new == true, bosses = {} }
            for _, wing in ipairs(d.wings) do
                for _, boss in ipairs(wing.bosses or {}) do
                    if type(boss) == "table" and not boss.trash then
                        local items, chance = {}, {}
                        for i, id in ipairs(boss.loot or {}) do
                            if type(id) == "number" and id > 0 then
                                items[#items + 1] = id
                                local c = boss.chance and boss.chance[i]
                                if type(c) == "number" and c > 0 then chance[id] = c end
                            end
                        end
                        if #items > 0 then
                            entry.bosses[#entry.bosses + 1] = { name = CleanName(boss.name), items = items, chance = chance }
                        end
                    end
                end
            end
            if #entry.bosses > 0 then out[#out + 1] = entry end
        end
    end
end

-- Fest eingebaut, unabhängig von der Quelle: Instanzen, die in Forever als Raid laufen,
-- in AtlasLoot und Naowh aber als Dungeon geführt werden.
-- Item-IDs und Drop-Chancen (%, gleiche Reihenfolge wie items; 0 = unbekannt) aus Naowh Forever
-- (Dungeon Journal, UpperBlackrockSpire.lua), samt Trash-Loot; ergänzt um Items, die dort fehlen, aber in
-- AtlasLoot stehen (z. B. Chromatic Carapace bei Gyth). Ohne bekannte Chance kein Prozentwert.
local BUILTIN = {
    {
        -- display ist der L[]-Schlüssel, übersetzt beim Einlesen
        name = "Upper Blackrock Spire", display = "Obere Schwarzfelsspitze", instanceID = 229, forever = true,
        dungeonRaid = true,   -- GetInstanceInfo meldet evtl. „party“
        bosses = {
            { name = "Pyroguard Emberseer",
              items = { 12926, 12905, 16672, 12929, 12927, 249520 },
              chance = { 27, 26, 18, 13, 12, 0 } },
            { name = "Solakar Flamewreath",
              items = { 12589, 16695, 12603, 12609, 12606, 18657 },
              chance = { 19, 18, 18, 18, 17, 0 } },
            { name = "Goraluk Anvilcrack",
              items = { 13498, 18048, 18047, 13502, 12834, 12837, 228312, 12728, 12806, 12696, 18779 },   -- + Rune Covered Breastplate, Plans, Armorsmithing (AtlasLoot)
              chance = { 28, 23, 17, 8, 0, 0, 0, 0 } },
            { name = "Gyth",
              items = { 12871, 12960, 16669, 12953, 12952, 22225, 13522 },   -- 12871 Chromatic Carapace (episch, laut AtlasLoot)
              chance = { 0, 20, 19, 19, 18, 16, 0 } },
            { name = "Warchief Rend Blackhand",
              items = { 12935, 18102, 16733, 12587, 18103, 12936, 18104, 22247, 12940, 12939, 12583, 12590, 12588 },
              chance = { 22, 21, 20, 19, 19, 19, 18, 16, 12, 11, 9, 2, 1 } },
            { name = "The Beast",
              items = { 12964, 12967, 12965, 12966, 12968, 12963, 16729, 22311, 12969, 12709, 273109, 12731, 19227 },   -- + Pristine Hide of the Beast, Ace of Beasts (AtlasLoot)
              chance = { 27, 25, 20, 20, 20, 20, 18, 18, 14, 14, 0 } },
            { name = "General Drakkisath",
              items = { 13141, 22253, 22267, 13098, 13142, 12602, 22269, 16700, 16730, 16706,
                        16674, 16688, 16690, 16721, 22268, 16726, 16666, 12592, 15730, 13519 },
              chance = { 28, 26, 24, 23, 22, 22, 21, 12, 12, 12, 11, 11, 11, 10, 8, 7, 6, 2, 0, 0 } },
            { name = "Jed Runewatcher",   -- selten
              items = { 12605, 12604, 12930 },
              chance = { 33, 33, 30 } },
            { name = "Lord Valthalak",    -- optional (Beschwörung)
              items = { 22335, 22337, 22343, 22339, 22336, 22340, 22302, 22342 },
              chance = { 26, 26, 25, 24, 23, 23, 22, 22 } },
            -- Trash-Mobs (Naowh + AtlasLoot; 0 = Chance unbekannt)
            { name = "Trash", display = "Trash-Mobs", trash = true,
              items = { 16683, 16680, 16696, 16703, 16673, 16735, 16713, 13260, 16717, 13371, 16247, 16685, 16736, 16681, 16710, 16716, 12358 },   -- + Darkstone Tablet (AtlasLoot)
              chance = { 3, 3, 3, 3, 3, 3, 3, 0, 0, 0, 0, 0, 0, 0, 0, 0 } },
        },
    },
    -- Neue Forever-Raids: AtlasLoot führt sie bisher nur als Platzhalter ohne Beute. Fest eingebaut,
    -- damit jeder sie reservieren kann, auch ohne Naowh Forever. Bosse ohne bekannte Beute fehlen hier;
    -- deren Items lernt das Addon beim Looten (siehe „Loot-Tabelle lernen“).
    {
        -- Hyjal Summit (20 Spieler), Item-IDs und Chancen aus Naowh Forever 1.9.7 (Dungeon Journal)
        name = "Hyjal Summit", instanceID = 2981, forever = true,
        bosses = {
            { name = "Bandalar",
              items = { 278208, 278207, 278215, 278213, 278214, 278206, 278210, 278513, 278519, 278202, 278204, 278509, 278209, 278211, 278203, 18202, 278205, 278212, 278496 },
              chance = { 21, 15, 13, 13, 13, 12, 12, 11, 11, 10, 10, 10, 9, 8, 8, 6, 6, 6, 3 } },
            { name = "Ancient of Decay",
              items = { 278270, 279484, 278237, 278250, 278511, 279486, 278236, 278238, 278240, 278248, 278251, 278253, 279485, 278217, 278239, 278271, 278247 },
              chance = { 21, 17, 14, 14, 14, 14, 10, 10, 10, 10, 10, 10, 10, 7, 7, 7, 3 } },
            { name = "Sylvestris Dusksong",
              items = { 18203, 278220, 278272, 278273, 278275, 278278, 278280, 278294, 278546 } },
            { name = "Old Gloomlurker",
              items = { 278425, 278514, 278426, 278419, 278418, 278420, 278510, 278227, 278508, 278413, 278416, 278417, 278421, 278414, 278424, 278226, 278422, 278503 },
              chance = { 18, 18, 16, 14, 13, 13, 13, 12, 12, 11, 11, 9, 9, 8, 8, 5, 3, 1 } },
            { name = "Gharalis the Abyssal",
              items = { 278428, 278431, 278434, 278435, 278439, 278442, 278504, 278545, 279491, 279492, 280206 } },
            { name = "Kathris the Haunted",
              items = { 278229, 278449, 278445, 278453 },
              chance = { 36, 36, 9, 9 } },
            { name = "Anara Chillwind",
              items = { 278221, 278300, 278301, 278302, 278303, 278304, 278305, 278306, 278307, 278309, 278310 } },
            { name = "Elder Minderel",
              items = { 278313, 278318, 278320, 278541, 278542 } },
            { name = "Tracker Stillwind",
              items = { 278389, 278390, 278412, 16665 } },
            { name = "Council of Thorns",
              items = { 278443, 278456 } },
            { name = "Nythus the Dreambound",
              items = { 278394, 278405, 278429, 278464, 278473, 278475 } },
        },
    },
    {
        -- The Barrow Deeps (10 Spieler), Item-IDs und Chancen aus Naowh Forever 1.9.7 (Dungeon Journal)
        name = "The Barrow Deeps", instanceID = 3052, forever = true,
        bosses = {
            { name = "Deepscar Matriarch",
              items = { 278615, 278666, 278616, 278611, 278656, 278657, 278555, 278607, 279493, 18204 },
              chance = { 16, 16, 12, 10, 10, 10, 8, 6, 4, 2 } },
            { name = "Elder Tangleclaw",
              items = { 278668, 278669, 278963, 278958, 278961, 278962, 278947, 278960, 279497 },
              chance = { 17, 17, 17, 11, 11, 11, 6, 6, 6 } },
            { name = "Khalith the Dreadspinner",
              items = { 278664, 278934, 278659, 278938, 278939, 278660, 278935, 278942, 279496 },
              chance = { 19, 19, 12, 12, 12, 6, 6, 6, 6 } },
            { name = "Well of Sorrow",
              items = { 278661, 278931, 278933 } },
            { name = "Amethrax",
              items = { 278614, 278658, 278662, 278918, 278919, 278921 } },
        },
    },
}

local function ReadBuiltin(out)
    for _, inst in ipairs(BUILTIN) do
        local display = inst.display and L[inst.display]
        if not display and inst.instanceID and GetRealZoneText then
            local ok, n = pcall(GetRealZoneText, inst.instanceID)
            if ok and type(n) == "string" and n ~= "" then display = n end
        end
        local e = { name = inst.name, display = display or inst.name, instanceID = inst.instanceID,
            forever = inst.forever, dungeonRaid = inst.dungeonRaid, bosses = {} }
        for _, b in ipairs(inst.bosses) do
            local items, chance = {}, {}
            for i, id in ipairs(b.items) do
                items[i] = id
                local c = b.chance and b.chance[i]
                if c and c > 0 then chance[id] = c end
            end
            e.bosses[#e.bosses + 1] = { name = b.display and L[b.display] or b.name, items = items, chance = chance, trash = b.trash }
        end
        out[#out + 1] = e
    end
end

-- Gelernte Items (beim Looten selbst entdeckt, siehe „Loot-Tabelle lernen“ unten):
-- db.learned[instanceID] = { display = Instanzname, dungeonRaid, bosses = { [Boss] = { order, items = { id, … } } } }
-- Neue Raids, die noch in keiner Loot-Quelle stehen, bekommen den sprachunabhängigen Schlüssel „instance<ID>“.
local function ReadLearned(out)
    for iid, inst in pairs(LC.db and LC.db.learned or {}) do
        if type(inst) == "table" and type(inst.bosses) == "table" then
            local e = { name = "instance" .. tostring(iid), display = inst.display, instanceID = tonumber(iid),
                forever = true, dungeonRaid = inst.dungeonRaid, bosses = {} }
            local list = {}
            for bname, b in pairs(inst.bosses) do
                if type(b) == "table" and type(b.items) == "table" and #b.items > 0 then
                    list[#list + 1] = { name = bname, order = b.order or 99, items = b.items }
                end
            end
            -- Trash immer ans Ende, Bosse in der Reihenfolge, in der sie zuerst gelootet wurden
            table.sort(list, function(a, b)
                if (a.name == "Trash") ~= (b.name == "Trash") then return b.name == "Trash" end
                return a.order < b.order
            end)
            for _, b in ipairs(list) do
                local items = {}
                for i, id in ipairs(b.items) do items[i] = id end
                e.bosses[#e.bosses + 1] = { name = (b.name == "Trash") and L["Trash-Mobs"] or b.name, items = items, chance = {},
                    trash = (b.name == "Trash") or nil }
            end
            if #e.bosses > 0 then out[#out + 1] = e end
        end
    end
end

------------------------------------------------------------------------
-- Zusammenführen
------------------------------------------------------------------------
local function Merge(lists)
    local byKey, byID, byAlt, order = {}, {}, {}, {}
    for _, src in ipairs(lists) do
        for _, inst in ipairs(src.entries) do
            local key = NormKey(inst.name)
            local dkey = inst.display and NormKey(inst.display)
            local m = byKey[key] or (inst.instanceID and byID[inst.instanceID]) or byAlt[key]
                or (dkey and dkey ~= "" and (byKey[dkey] or byAlt[dkey]))
            if not m then
                m = { key = key, name = inst.display or inst.name, forever = inst.forever,
                    bosses = {}, bossIndex = {}, sources = {}, itemCount = 0, alt = {} }
                byKey[key] = m
                order[#order + 1] = m
            end
            m.sources[src.key] = true
            if inst.instanceID and not byID[inst.instanceID] then byID[inst.instanceID] = m end
            -- anderer Schlüssel derselben Instanz (z. B. gelernter Raid „instance<ID>“): alte Reservierungen umziehen
            if key ~= m.key then m.alt[key] = true byAlt[key] = m end
            -- Weitere Schlüssel zum Wiedererkennen: übersetzter Name (aktueller Raid, alte Reservierungen) und Instanz-ID
            local alt = NormKey(inst.display or inst.name)
            if alt ~= "" and alt ~= m.key then m.alt[alt] = true byAlt[alt] = m end
            if inst.instanceID then m.instanceID = inst.instanceID end
            if inst.forever then m.forever = true end
            if inst.dungeonRaid then m.dungeonRaid = true end
            for _, boss in ipairs(inst.bosses) do
                local bk = NormBoss(boss.name)
                local mb = m.bossIndex[bk]
                if not mb then
                    mb = { name = boss.name, items = {}, chance = {}, seen = {} }
                    m.bossIndex[bk] = mb
                    m.bosses[#m.bosses + 1] = mb
                end
                for _, id in ipairs(boss.items) do
                    if not mb.seen[id] then
                        mb.seen[id] = true
                        mb.items[#mb.items + 1] = id
                        m.itemCount = m.itemCount + 1
                    end
                    if boss.chance[id] then mb.chance[id] = boss.chance[id] end
                end
            end
        end
    end
    table.sort(order, function(a, b)
        if a.forever ~= b.forever then return a.forever end
        return a.name < b.name
    end)
    return order
end

-- Alle Raids der gewählten Quelle(n)
-- Rückgabe: Liste oder nil + Fehlertext
function LC:GetLootDB()
    local source = self:GetLootSource()
    if not self.lootCache or self.lootCache.source ~= source then
        local readers = {
            { key = "naowh", fn = ReadNaowh },   -- zuerst: liefert Drop-Chancen und lokalisierte Namen
            { key = "atlas", fn = ReadAtlas },
        }
        local lists = {}
        for _, r in ipairs(readers) do
            if (source == "auto" or source == r.key) and self:LootSourceAvailable(r.key) then
                local entries = {}
                local ok = pcall(r.fn, entries)
                if ok then lists[#lists + 1] = { key = r.key, entries = entries } end
            end
        end
        -- fest eingebaute Raids immer dazu (z. B. Obere Schwarzfelsspitze)
        local builtin = {}
        if pcall(ReadBuiltin, builtin) then lists[#lists + 1] = { key = "builtin", entries = builtin } end
        local learned = {}
        if pcall(ReadLearned, learned) then lists[#lists + 1] = { key = "learned", entries = learned } end
        self.lootCache = { source = source, all = Merge(lists) }
        self:MigrateRaidKeys(self.lootCache.all)
    end
    if #self.lootCache.all == 0 then
        return nil, L["Keine Loot-Quelle gefunden. Installiere AtlasLoot Forever oder Naowh Forever."]
    end
    return self.lootCache.all
end

-- Raid, in dem ich gerade bin (Eintrag aus der Loot-Datenbank) oder nil
function LC:GetCurrentRaid()
    local name, instanceType, _, _, _, _, _, instanceID = GetInstanceInfo()
    if not name or name == "" or (instanceType ~= "raid" and instanceType ~= "party") then return nil end
    local key = NormKey(name)
    for _, r in ipairs(self:GetLootDB() or {}) do
        -- Dungeons nur, wenn sie hier als Raid eingetragen sind (Obere Schwarzfelsspitze)
        if instanceType == "raid" or r.dungeonRaid then
            if (instanceID and r.instanceID == instanceID)
                or (key ~= "" and (r.key == key or NormKey(r.name) == key or (r.alt and r.alt[key]))) then
                return r
            end
        end
    end
    return nil
end

-- Beim Betreten eines Raids: Hinweis, falls ich dort noch nichts reserviert habe
local reminded = {}
LC:On("PLAYER_ENTERING_WORLD", function(self)
    C_Timer.After(6, function()
        local raid = LC:GetCurrentRaid()
        if not raid or reminded[raid.key] then return end
        reminded[raid.key] = true
        local rec = LC:GetReservation(raid.key)
        if not rec or #(rec.items or {}) == 0 then
            LC:Print(L["Du hast für |cffb48cff"] .. raid.name .. L["|r noch nichts reserviert. "]
                .. L["Tippe |cffb48cff/lc|r – die Auswahl öffnet sich direkt für diesen Raid."])
        end
    end)
end)

-- Drop-Chance eines Items in einem Boss (Naowh), sonst nil
function LC:GetDropChance(boss, itemID)
    return boss and boss.chance and boss.chance[itemID]
end

------------------------------------------------------------------------
-- Itemsuche (Name oder Item-ID) über alle Raids der Loot-Quelle
------------------------------------------------------------------------
-- Kleinschreibung auch für Umlaute/Akzente (Latin-1) und Kyrillisch, damit „Ä“ = „ä“ und „Щ“ = „щ“
local function Lower(s)
    s = s:lower()
    s = s:gsub("\195([\128-\158])", function(c)
        local b = c:byte()
        if b ~= 151 then return "\195" .. string.char(b + 32) end   -- 151 = × bleibt
    end)
    s = s:gsub("\208\129", "\209\145")                                -- Ё → ё
    s = s:gsub("\208([\144-\175])", function(c)
        local b = c:byte()
        if b < 160 then return "\208" .. string.char(b + 32) end      -- А–П → а–п
        return "\209" .. string.char(b - 32)                          -- Р–Я → р–я
    end)
    return s
end
LC.LowerText = Lower

local nameCache = {}    -- [itemID] = Name in Kleinbuchstaben
local requested = {}    -- Itemdaten schon beim Server angefragt

local function SearchName(id)
    local n = nameCache[id]
    if n then return n end
    local getInfo = (C_Item and C_Item.GetItemInfo) or GetItemInfo
    local name = getInfo(id)
    if name then
        n = Lower(name)
        nameCache[id] = n
        return n
    end
    if not requested[id] and C_Item and C_Item.RequestLoadItemDataByID then
        requested[id] = true
        pcall(C_Item.RequestLoadItemDataByID, id)
    end
end

-- Alle Items der Quelle (je Item der erste Fundort): { id, raidKey, raidName, boss, bossIdx, raidIdx }
local function AllItems()
    local raids = LC:GetLootDB()
    local cache = LC.lootCache
    if cache and cache.searchList and cache.searchFor == raids then return cache.searchList end
    local list, seen = {}, {}
    for ri, r in ipairs(raids or {}) do
        for bi, b in ipairs(r.bosses or {}) do
            for _, id in ipairs(b.items or {}) do
                if not seen[id] then
                    seen[id] = true
                    list[#list + 1] = { id = id, raidKey = r.key, raidName = r.name, boss = b.name, raidIdx = ri, bossIdx = bi }
                end
            end
        end
    end
    if cache then cache.searchList, cache.searchFor = list, raids end
    return list
end

-- Namen aller Items vorab anfragen, damit die Suche nach Namen sofort alles findet
function LC:WarmItemNames()
    for _, e in ipairs(AllItems()) do SearchName(e.id) end
end

-- Treffer (höchstens max): exakte ID, dann Namensanfang, dann Rest – jeweils alphabetisch.
-- Rückgabe: Liste, Anzahl aller Treffer, Anzahl Items ohne geladenen Namen
function LC:SearchItems(query, max)
    query = strtrim(query or "")
    max = max or 8
    local out = {}
    if query == "" then return out, 0, 0 end
    local numeric = query:match("^%d+$")
    local q = Lower(query)
    local exact, starts, inside, waiting = {}, {}, {}, 0
    for _, e in ipairs(AllItems()) do
        local name = SearchName(e.id)
        if not name then waiting = waiting + 1 end
        if numeric then
            local s = tostring(e.id)
            if s == query then exact[#exact + 1] = e
            elseif s:sub(1, #query) == query then starts[#starts + 1] = e end
        elseif name then
            local pos = name:find(q, 1, true)
            if pos == 1 then starts[#starts + 1] = e
            elseif pos then inside[#inside + 1] = e end
        end
    end
    -- Eingetippte ID, die in keiner Loot-Quelle steht (z. B. Quest- oder Welt-Item)
    if numeric and #exact == 0 and #query >= 3 then
        local id = tonumber(query)
        local instant = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant
        if instant and instant(id) then exact[1] = { id = id } end
    end
    local function ByName(a, b)
        local na, nb = nameCache[a.id], nameCache[b.id]
        if na and nb and na ~= nb then return na < nb end
        if (na ~= nil) ~= (nb ~= nil) then return na ~= nil end
        return a.id < b.id
    end
    table.sort(starts, ByName)
    table.sort(inside, ByName)
    local total = #exact + #starts + #inside
    for _, group in ipairs({ exact, starts, inside }) do
        for _, e in ipairs(group) do
            if #out >= max then return out, total, waiting end
            out[#out + 1] = e
        end
    end
    return out, total, waiting
end

------------------------------------------------------------------------
-- Reservierungen unter alten, übersetzten Raid-Schlüsseln (bis 0.19.0) auf den neuen Schlüssel umziehen
------------------------------------------------------------------------
function LC:MigrateRaidKeys(raids)
    local reserves = self.db and self.db.reserves
    if not reserves or not raids then return end
    local known, byAlt = {}, {}
    for _, r in ipairs(raids) do
        known[r.key] = true
        for alt in pairs(r.alt or {}) do byAlt[alt] = r.key end
    end
    local moves = {}
    for oldKey in pairs(reserves) do
        local newKey = not known[oldKey] and byAlt[oldKey]
        if newKey then moves[oldKey] = newKey end
    end
    local moved = false
    for oldKey, newKey in pairs(moves) do
        if not reserves[newKey] then
            reserves[newKey] = reserves[oldKey]
            reserves[oldKey] = nil
            if self.db.config.reminderRaid == oldKey then self.db.config.reminderRaid = newKey end
            moved = true
        end
    end
    if moved and self.RebuildReservers then self:RebuildReservers() end
end

------------------------------------------------------------------------
-- Gibt es diesen Raid-Schlüssel in einer installierten Loot-Quelle? (unabhängig von der gewählten Quelle)
-- true/false – oder nil, wenn keine Quelle installiert ist und sich das nicht prüfen lässt.
-- Der Council nimmt Reservierungen nur für bekannte Raids an: sonst könnte jemand mit erfundenen
-- Raid-Namen die Grenze von 40 Raids füllen, und für neue Raids ginge nichts mehr.
------------------------------------------------------------------------
local knownKeys, knownBuilt
function LC:IsKnownRaidKey(key)
    if key == "custom" then return true end
    -- Neu aufbauen beim ersten Mal und – höchstens einmal pro Minute – wenn ein Raid fehlt:
    -- direkt nach dem Login sind Loot-Quellen evtl. noch nicht fertig geladen.
    local stale = not knownBuilt or ((not knownKeys or not knownKeys[key]) and GetTime() - knownBuilt >= 60)
    if stale then
        knownBuilt = GetTime()
        local lists = {}
        for _, r in ipairs({ { key = "naowh", fn = ReadNaowh }, { key = "atlas", fn = ReadAtlas } }) do
            if self:LootSourceAvailable(r.key) then
                local entries = {}
                if pcall(r.fn, entries) then lists[#lists + 1] = { key = r.key, entries = entries } end
            end
        end
        local builtin = {}
        if pcall(ReadBuiltin, builtin) then lists[#lists + 1] = { key = "builtin", entries = builtin } end
        local learned = {}
        if pcall(ReadLearned, learned) then lists[#lists + 1] = { key = "learned", entries = learned } end
        local keys = {}
        for _, m in ipairs(Merge(lists)) do keys[m.key] = true end
        knownKeys = next(keys) and keys or nil
    end
    if not knownKeys then return nil end
    return knownKeys[key] == true
end

------------------------------------------------------------------------
-- Loot-Tabelle lernen: neue Raids (oder Items, die in der Loot-Quelle fehlen) beim Looten selbst eintragen.
-- Der Plündermeister merkt sich jedes neue Item beim richtigen Boss (bzw. „Trash-Mobs“) und schickt es
-- an Gilde und Raid; der Council gibt die gelernten Items beim Abgleich an alle weiter.
-- Ab der nächsten Woche lassen sie sich ganz normal reservieren.
--
-- Nachricht:  LN~instanzID~Instanzname~Boss~id,id,…   (Boss „Trash“ = Trash-Mobs)
------------------------------------------------------------------------
local MAX_RAIDS, MAX_ITEMS = 30, 80
local lastEncounter            -- { name, time } – zuletzt besiegter Boss
local assigned = {}            -- [Boss] = true: Leiche dieses Kills schon zugeordnet (pro Sitzung)

function LC:InvalidateLootDB()
    self.lootCache = nil
    knownBuilt = nil
end

LC:On("ENCOUNTER_END", function(self, _, name, _, _, success)
    if (success == 1 or success == true) and name and name ~= "" then
        lastEncounter = { name = name, time = GetTime() }
        assigned[name] = nil
    end
end)
-- Rückfall, falls ENCOUNTER_END fehlt
LC:On("BOSS_KILL", function(self, _, name)
    if name and name ~= "" and not (lastEncounter and lastEncounter.name == name and GetTime() - lastEncounter.time < 10) then
        lastEncounter = { name = name, time = GetTime() }
        assigned[name] = nil
    end
end)

-- Ein Item für einen Boss merken. Rückgabe: true, wenn es neu war
local function Remember(iid, display, dungeonRaid, boss, id)
    LC.db.learned = LC.db.learned or {}
    local inst = LC.db.learned[iid]
    if not inst then
        local n = 0
        for _ in pairs(LC.db.learned) do n = n + 1 end
        if n >= MAX_RAIDS then return false end
        inst = { display = display, dungeonRaid = dungeonRaid or nil, bosses = {} }
        LC.db.learned[iid] = inst
    end
    if display and display ~= "" then inst.display = inst.display or display end
    local b = inst.bosses[boss]
    if not b then
        local n = 0
        for _ in pairs(inst.bosses) do n = n + 1 end
        b = { order = n + 1, items = {} }
        inst.bosses[boss] = b
    end
    for _, x in ipairs(b.items) do if x == id then return false end end
    if #b.items >= MAX_ITEMS then return false end
    b.items[#b.items + 1] = id
    return true
end

-- Wem gehört die gerade geöffnete Leiche? Boss-Name oder „Trash“
local function CorpseOwner(guid, anyEpic)
    local npc = guid and tonumber((select(6, strsplit("-", guid))))
    LC.db.learnedNpc = LC.db.learnedNpc or {}
    if npc and LC.db.learnedNpc[npc] then return LC.db.learnedNpc[npc] end
    local e = lastEncounter
    if e and GetTime() - e.time < 300 and not assigned[e.name] then
        local corpseName
        for _, unit in ipairs({ "target", "mouseover" }) do
            if guid and UnitGUID(unit) == guid then corpseName = UnitName(unit) end
        end
        -- Leiche des Bosses: Name passt zum Kampf – oder (Name unbekannt) die erste Leiche mit epischem Loot
        if corpseName == e.name or (not corpseName and anyEpic) then
            assigned[e.name] = true
            if npc then LC.db.learnedNpc[npc] = e.name end
            return e.name
        end
    end
    return "Trash"
end

-- Beim Öffnen einer Leiche (Plündermeister): neue Items lernen
function LC:LearnLoot()
    local name, instanceType, _, _, _, _, _, iid = GetInstanceInfo()
    if not iid or not name or name == "" then return end
    if instanceType ~= "raid" then
        -- Dungeons nur, wenn sie hier als Raid gelten (Obere Schwarzfelsspitze)
        local cur = self:GetCurrentRaid()
        if not (instanceType == "party" and cur and cur.dungeonRaid) then return end
    end
    -- schon bekannte Items dieses Raids
    local known = {}
    local cur = self:GetCurrentRaid()
    for _, boss in ipairs(cur and cur.bosses or {}) do
        for _, id in ipairs(boss.items) do known[id] = true end
    end
    local slots, anyEpic, guid = {}, false, nil
    for slot = 1, GetNumLootItems() do
        local id = self:ItemIDFromLink(GetLootSlotLink(slot))
        local _, _, _, _, quality = GetLootSlotInfo(slot)
        if id and quality then
            slots[#slots + 1] = { id = id, quality = quality }
            if quality >= 4 then anyEpic = true end
            guid = guid or (GetLootSourceInfo and GetLootSourceInfo(slot))
        end
    end
    if #slots == 0 then return end
    local boss = CorpseOwner(guid, anyEpic)
    -- Boss: ab „selten“ (blau); Trash: nur episch – sonst landen zufällige Weltdrops in der Liste
    local minQ = (boss == "Trash") and 4 or 3
    local new = {}
    for _, s in ipairs(slots) do
        if s.quality >= minQ and not known[s.id] and not self:IsBlacklisted(s.id) and Remember(iid, name, instanceType == "party", boss, s.id) then
            new[#new + 1] = s.id
        end
    end
    if #new == 0 then return end
    self:InvalidateLootDB()
    local links = {}
    for _, id in ipairs(new) do links[#links + 1] = self:ItemLink(id) end
    self:Info(L("Neu gelernt (%s): %s – ab jetzt reservierbar.", (boss == "Trash") and L["Trash-Mobs"] or boss, table.concat(links, ", ")))
    self:ShareLearned(iid, name, boss, new)
    self:RefreshUI()
end

-- Gelernte Items verschicken (Gilde und Raid); target = nur an einen Spieler (Abgleich)
function LC:ShareLearned(iid, display, boss, ids, target)
    local head = strjoin("~", "LN", tostring(iid), (self:CleanText(display or "", 60):gsub("~", "")), (self:CleanText(boss, 40):gsub("~", "")))
    local cur = ""
    local function Flush()
        if cur == "" then return end
        local msg = head .. "~" .. cur
        if target then
            self:SendLow(msg, "WHISPER", target)
        else
            if IsInGuild() then self:SendLow(msg, "GUILD") end
            if IsInRaid() then self:SendLow(msg, "RAID") end
        end
        cur = ""
    end
    for _, id in ipairs(ids) do
        local s = tostring(id)
        if #head + #cur + #s + 2 > 240 then Flush() end
        cur = (cur == "") and s or (cur .. "," .. s)
    end
    Flush()
end

-- Alles Gelernte an einen Spieler (Antwort auf den Reservierungs-Abgleich)
function LC:SendLearnedTo(target)
    for iid, inst in pairs(self.db.learned or {}) do
        for boss, b in pairs(inst.bosses or {}) do
            if #(b.items or {}) > 0 then self:ShareLearned(iid, inst.display, boss, b.items, target) end
        end
    end
end

local baseOnComm = LC.OnComm
function LC:OnComm(msg, sender, channel)
    if msg:sub(1, 3) == "LN~" then
        if self:IsMe(sender) then return end
        -- Nur vom Council oder von Raidleitung/Plündermeister aus der eigenen Gilde
        if not (self:IsTrustedCouncil(sender) or (self:IsTrustedLeader(sender) and self:IsGuildMember(sender))) then return end
        local _, iid, display, boss, list = strsplit("~", msg)
        iid = tonumber(iid)
        boss = self:CleanText(boss or "", 40)
        if not iid or iid <= 0 or boss == "" then return end
        display = self:CleanText(display or "", 60)
        local added = false
        for id in (list or ""):gmatch("%d+") do
            id = tonumber(id)
            if id and id > 0 and id < 10000000 and Remember(iid, display, nil, boss, id) then added = true end
        end
        if added then
            self:InvalidateLootDB()
            self:RefreshUI()
        end
        return
    end
    return baseOnComm(self, msg, sender, channel)
end
