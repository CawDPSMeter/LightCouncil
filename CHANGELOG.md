# Changelog

## 0.35.0
Collect all loot and hand it out later by trade.

- **Collect all loot:** new checkbox on the loot page (also `/lc collect [name]` and `/lc collect off`). The items of every corpse go straight to the master looter – or to a chosen player with lots of bag space – so the raid can move on. Rolls work as usual, now or later; winners get their items by trade within 2 hours. The addon detects the trade and records it; a chosen collector reports the trade back if they have the addon, otherwise click “Traded ✓”. If your bags are too full, the remaining items stay in the corpse; if the collector is out of range, you take the item yourself.

## 0.34.0
Play a raid without Light Council, and a warning for repeated wins.

- **Without Light Council:** new checkbox on the loot page (also `/lc off` and `/lc on`) for groups with many pugs. No vote, no automatic rolls, no loot window – loot works as usual. The raid is told in chat when the master looter switches it. It applies to the current group only (also after `/reload`) and switches back on when you leave the group. Items handed out this way are not in the loot history and do not count for the loot cooldown.
- **Same item again:** if the winner already won the same item in this raid (e.g. several identical tier heads), the master looter gets an on-screen warning with sound. The item is not awarded automatically; the master looter decides. The loot page also marks reservers who already have the item.

## 0.33.1
New raids and a combat fix.

- **New raids:** Hyjal Summit (11 bosses) and The Barrow Deeps (5 bosses) are built in with their loot and drop chances, so everyone can reserve them – also without Naowh Forever. AtlasLoot placeholders without loot no longer show up as empty bosses. Bosses whose loot is still unknown are learned while looting, as before.
- **Fix:** “AddOn 'LightCouncil' tried to call the protected function” in combat. The guild info (council line) is no longer read during combat but right after it; the known council stays valid meanwhile.
- If an action is ever blocked again, the addon names the event and code location in chat so it can be fixed quickly.

## 0.33.0
Several raids at once, a calmer interface and the council vote in the main window.

- **Several councils:** the guild info can hold `[LC] Council 1: …`, `[LC] Council 2: …` and so on. Each group automatically uses the council with the most members in it; the loot page lets you pick one by hand.
- **Closing reservations per group:** closing in a raid only locks the players of that raid. The player list goes to the whole council, so no council member accepts their reservations any more – even from someone who was offline at the time.
- **Council vote in the main window:** the separate vote window is gone. The vote opens on the loot page (after combat, if you are fighting) and folds away when it is over. Gear set and equipped item are shown when hovering a player; with more than 5 candidates the rest is behind “+ N more”.
- **Disenchant:** its own button in the loot row again, usable after a roll too (as long as the item is not awarded). The disenchanter is set once under *Settings → Options*.
- **Ties:** the tie announcement is a raid warning, and players who must roll again get a large on-screen message, a warning sound and a red row in the loot window.
- **Cleaner interface:** page titles with a “?” instead of description text, raid selection as a dropdown, one-line status, lists without boxes, one main button per loot row plus “•••” for the rest, less purple. The loot window and all other windows use the same plain style.
- Fixes from a full review: reservation confirmations are spread out so several councils do not answer at once, long council lists are split across messages, and group locks expire after 20 hours.

## 0.32.0
Less clutter during the raid.

- **Loot window:** finished items (awarded, disenchanted, decided, nobody rolled) collapse to a slim line with the winner; only items being rolled or waiting are shown in full. When everything is done, the window closes by itself after 10 seconds (not while the mouse is over it). New option “Loot window: 85 %” sets its size independently of the main window.
- **Chat:** new option “Detailed chat messages” (off by default). Off: rolls in one line (long name lists shortened), winners, council decisions and errors only. On: also learned items, recorded attendance, waiting items and lists of excluded players.
- Settings page scrolls, so everything fits with 5 council members.

## 0.31.0
Disenchanting, passing, ignored items and reservations only for the raid group.

- **Disenchant:** “DE” on the loot page hands an item nobody won to the disenchanter (asked on first use, shift-click to change). It does not count as anyone's loot (no raid-ID counter, no loot cooldown) and shows as “Disenchanted” in the history. The disenchanter's addon reports the resulting shards to the council log.
- **Pass:** raiders can pass on an item in the loot window without closing it; the round ends as soon as everyone has rolled or passed.
- **Ignored items (blacklist):** “×” on the loot page or *My gear → Council items → Ignored items*. Ignored items are not offered, rolled or learned (unless someone in the raid reserved them); the list is synced within the council.
- **Only reservers in the raid count:** for loot, council votes and the raider window only players in the raid group (online or offline) are considered – a second raid team no longer shows up.
- **Compact loot window:** narrower, lower rows, Main Spec / Off Spec / Pass side by side.
- My reservation: hint when raids are missing (single loot source selected or none installed).

## 0.30.3
- Reservations page: the button now reads “Close reservations …” and sizes to its text; the status line ends before it.

## 0.30.2
- Change requests are no longer silently dropped when council members have different “Reservations per raider” values: the request arrives in full, and the council member gets a one-time notice to align the value (change it once so the rules sync).

## 0.30.1
- Reservations table: all reserved items are shown below each other again (0.30.0 cut the list off after the first item).

## 0.30.0
- **Reservations table:** every reserved item is shown on its own line; rows grow with the number of items, so nothing is cut off anymore.
- **Attendance only for guilds:** new council rule under Settings → Rules & score. Only members of the listed guilds (comma-separated, e.g. for an alliance) are counted for attendance and shown on the Players page; empty = everyone in the raid. The rule is synced within the council. The addon now remembers each raid member's guild.

## 0.29.1
- Reservations: the status shows a short “locked · 3×”; hovering a player row lists all reserved items, an open request and what the change count means.
- Open change requests show the full request (current items, requested items, reason) in a tooltip instead of being cut off.

## 0.29.0
The addon learns the loot table of new raids.

- **Loot table learning:** when the master looter opens a corpse in a raid, every item not yet in any loot list is remembered under the right boss (or “Trash mobs”): from bosses rare and better, from trash epics only. Raids that no loot source knows yet are created automatically.
- Learned items are shared with the guild and the raid; the council passes them on in the normal sync. From the second week they can be reserved like any other item.
- When AtlasLoot or Naowh add the raid later, both lists are merged and existing reservations move along.

## 0.28.4
- Upper Blackrock Spire: items missing from the Naowh data added from AtlasLoot – Chromatic Carapace (Gyth), Pristine Hide of the Beast and Ace of Beasts (The Beast), Unforged Rune Covered Breastplate, Plans: Demon Forged Breastplate and Bottom Half of Advanced Armorsmithing: Volume I (Goraluk Anvilcrack), Darkstone Tablet (trash).

## 0.28.3
- **Fix “LightCouncil was blocked”:** addons may not write the guild info. “Save” in Settings now shows the finished council line to copy into the guild info instead.
- **Fix lost favorites and gear sets:** right after a reload the game can briefly report the character name without the last name; favorites and gear sets were then stored under the first name. The name is now only remembered once complete, and entries stored under the first name are brought back automatically.
- **Rules synced within the council:** vote/roll time, loot cooldown, attendance weeks, score weights, reservations per raider and fairness limit – the most recently changed version applies to the whole council (and raid lead / master looter). A council member with older values can no longer reset them or cut reservations down to an old limit. Editing the rules is limited to council members.

## 0.28.2
- Getting started: the “Start everything automatically” text is shorter and no longer cut off.

## 0.28.1
- Settings: the Save button now sits in the council section (it was covered by the options with 5 council members) and only appears when you may change the council.
- Settings: rules & score are shown read-only for raiders (they only take effect for the council and the master looter); options are personal and saved right away.

## 0.28.0
Keep items for offline reservers.

- **“Take it myself”:** if an item waits for an offline reserver, the master looter can take it into their bags *in keeping* instead of waiting at the corpse. It does not count as theirs; the roll happens once the reserver is back (or “Roll anyway”), and the winner gets a whisper.
- **Trade detection:** when the master looter trades the item to the winner, the addon records it automatically (loot history, counter, raider window). “Traded ✓” records it by hand if needed. Items in keeping survive a /reload, and a reminder comes shortly before the 2-hour trade window ends.
- Fix: the council from the guild info is no longer lost when the game briefly returns an empty guild info; the last council line is remembered per guild.

## 0.27.0
Council from the guild info.

- **Council in the guild info:** add a line `[LC] Council: Firstname Lastname, …` to the guild information. Every member's addon reads it automatically, and only ranks allowed to edit the guild info can change it – nobody can make themselves council anymore. Whoever may edit the guild info can also save the council under Settings; the addon then writes exactly this line and leaves the rest of the text alone.
- Without the line (or outside a guild) everything works as before; a first council list is now only accepted from the raid leader, the guild master or officers.
- README: new overview of what runs automatically and what you do by hand.

## 0.26.1
- Loot page: the “Award automatically” / “Start everything automatically” checkboxes stay inside the window in every language.
- Raid days can be set while setting up (before a council is known); afterwards only council members set them, as before.
- Raid days no longer get overwritten by a council member who never set any: the most recently saved setting wins and the other council members take it over (same for “Offer reserving from gear sets”).

## 0.26.0
Offline reservers, fairness, Upper Blackrock Spire trash loot.

- **Offline reservers:** if a reserver is in the raid but offline when an item starts, the item waits. The master looter chooses “Wait” (the item starts by itself once the player is back, for up to 30 minutes) or “Roll anyway”.
- **Items in this raid ID:** shown next to the reservers on the Loot page and in the council vote window.
- **Fairness limit** (Settings → Rules & score, off by default): once a present reserver has that many items in this raid ID, the council decides on normal items too. Sit-outs now also apply to normal items.
- **Upper Blackrock Spire:** trash loot added (16 items, “Trash mobs” at the end of the boss list).
- **Getting started:** new recommended step “Start everything automatically” with an on/off button.
- **Favorites:** the star is now a labeled “Favorite” control next to “Reserve” / “Upgrade”.
- Fixes: the reminder and closed state now reach raiders with an older round; the council records attendance when a raid lead closes reservations, and a timer that ran out during a reload is caught up; “Cancel” also stops waiting items; raids without a loot list show “Loot coming” again; the raid-ID counter uses the instance ID (independent of game language).

## 0.25.0
Closing reservations, favorites and class filter, “Space free” after full bags.

- **Close reservations** (Reservations page, council / raid leader / master looter): close now or in 5–30 minutes, reopen, or just remind. Everyone in the raid without a reservation is reminded right away and one minute before closing (raid chat, a pop-up with the addon, a whisper without). Closing records attendance; afterwards the council accepts no new reservations or change requests (entering for players still works). “New round” reopens.
- **Favorites:** a star on every item icon in the loot lists; “★ Favorites” at the top of the boss list shows all bookmarked items of the raid.
- **Class filter** in the loot lists: show only items a class can wear or use (armor type, weapons, class-restricted items).
- **Search:** results have “Set” and “Upgrade” buttons (and “Show” in the item overview), so an item can be marked as upgrade right from the search.
- **“Space free”:** a winner whose bags were full clicks “Space free” in the loot window (or whispers “!lc ok” without the addon); the master looter gives the item again right away or when the corpse is next opened.

## 0.24.3
- **“My reservation” is back in the menu** for everyone. Since 0.23.0 it was only reachable from “My gear”, and not at all without a gear set – reserving any item works again without a set.
- “My gear” with an empty set now also links to “My reservation”.

## 0.24.2
Safer automatic loot awarding.

- **Confirmed awarding:** an item only counts as given once the game confirms it (loot slot empties or “X receives loot”). Otherwise you get a notice and the item stays open (“Again: name”).
- **Full bags & co.:** if giving fails (bags full, unique item, cannot receive), the master looter sees why; the winner gets an on-screen warning (with addon) or a whisper (without).
- **Right player:** the winner is matched by full name; a first-name match is only used if it is unique. The award button shows the full name.
- **Open the corpse – done:** if the loot window was closed, the winner gets the item the next time the corpse is opened. Winners from other corpses stay visible (“open other corpse”).
- **New option “Start everything automatically”** (Loot page): normal items are rolled right away too, not just council items.
- Items below the loot threshold are marked and not started or awarded automatically.
- Loot cooldown is recorded only when the item actually arrives, and is also read from the synced loot history – it now works with a different master looter. Sit-outs are shared with council and raid lead.
- Roll time accounts for queued addon messages, so raiders get the full time.
- Attendance and raid name also work in Upper Blackrock Spire if the game reports it as a dungeon.
- Simultaneous reservation edits by two council members no longer leave clients out of sync.

## 0.24.1
- **Upper Blackrock Spire** is now built in as a 10-player raid with all bosses and their loot (Forever runs it as a raid, AtlasLoot and Naowh list it as a dungeon). Trash loot follows later.
- **Upgrade** is called “Upgrade” in every language now. Clicking the upgrade icon only shows upgrade options (no more “Important”).
- Raider and vote windows stay on screen when they grow while open.
- Removing an item or upgrade from a slot only affects that slot.
- “Now” on the 3D model updates after changing gear.
- Winter decor pauses in combat and uses less CPU.
- Drop-down menus no longer swallow the first click into the game world.
- Group leaders without a council land on *Getting started*.

## 0.24.0
- **Winter decor:** snowflakes and colorful twinkling string lights along the edge of the main, vote and raider windows. *Settings → Options → Winter decor*: Auto (November 20 to January 6), On or Off.

## 0.23.0
Calmer, more guided main window – step 1 of the UI overhaul.

- **Menu by role:** raiders only see *My gear*, *Loot history* and *Settings*. Council, master looter and raid lead (and anyone while no council is set up yet) also see *Getting started*, *Loot*, *Reservations*, *Players* and *Log*.
- **My gear** replaces “Gear sets” and looks like the character window: a 3D model of your character with the slots around it (armor left, hands to trinkets right, weapons below). The model wears your set – drag to rotate, wheel to zoom, “Now” shows what you wear today. Next to it, a list of all slots with boss and reserve dice.
- **Reserve with the dice** in the list (like “Need” when looting); the slot in the character sheet shows a small dice once it is picked. Clicking a slot opens its options: important, reserve the upgrade, remove the upgrade, choose another item, remove.
- **Next step:** one line at the top says what to do now (pick items, reserve with the dice, save, change request pending …) with at most one main button. It replaces the description, the summary line, the hint at the bottom and the reservation bar.
- Switching, creating, renaming and deleting sets moved into one drop-down. *My reservation* no longer has its own menu entry – it opens from the hint (“View”, “Full raid list”).
- **Bigger windows:** the main window is wider, and all Light Council windows are shown at 120 % by default (*Settings → Options → Window size*: 100–130 %; never larger than your screen). Rows in *My gear* are taller with bigger icons; an upgrade is shown in the list with an arrow next to its icon (no longer in the character sheet).

## 0.22.2
Fixes from a code review (also released as 0.22.1 on GitHub only).

- **Reserve by whisper:** while a change request is still open, `!lc` replies that the council has to decide first. Before, a second request only reached one council member, and another member could approve the old one.
- **Equipped item:** a player who doesn't answer inspect no longer blocks everyone else – they are retried after 90 seconds. Ranged weapons are shown from the main hand on clients without a separate ranged slot. Addon data always wins over inspect data, even if the name arrives in a different format.
- Smoother vote window while a raid forms; whisper commands no longer scan the guild roster several times per message.

## 0.22.0
- **Upgrade per slot:** next to the best item, every slot in a gear set can hold an **upgrade** – a second choice that is not as good, but still better than what you wear now. Tick “Upgrade” in the “Items” view; it shows up under the slot in “My set” and can be reserved there as well.
- The council sees “upgrade” in the vote window and tooltips (best items first: ★ important, in set, then upgrade). The raider loot window and “My reservation” show it too.
- “Take from gear set” adds upgrades last, and only if the best item for that slot is still missing.
- Upgrades don't count towards set progress (“4 of 10”). They are shared in a separate message, so older versions keep working (they just don't see upgrades). The JSON export has an `upgrade` field.

## 0.21.0
- **Reserve by whisper:** players without the addon whisper a council member `!lc [item]` and are entered automatically (same rules as in the addon: limit per raid, only items from a loot source). `!lc - [item]` removes, `!lc` shows their reservations and the commands.
- If the reservation is already locked, the whisper becomes a change request; the player gets a whisper once the council decides.
- Only council members process the commands; a raid lead without a council seat replies with the council names. Senders must be in your group or guild; at most one command every 3 seconds per player. Commands and replies are hidden from chat.
- New option under *Settings → Options*: “Reserve by whisper (!lc)” (on by default).

## 0.20.0
- **Vote window: equipped item.** A new “Equipped” column shows what each candidate currently wears in the item's slot (both slots for rings, trinkets and one-handers) with icon and item level; hovering shows the full item. Raid lead: hover the reservers in the loot window.
- Players with the addon share their equipped items with the group (only when they change). For players without the addon, council and raid lead look them up in the background via inspect (out of combat, in range); otherwise it says “unknown”. Inspect data older than 30 minutes is marked as outdated.

## 0.19.5
- **Settings are saved right away:** rules and score weights as soon as you leave a field or press Enter, the options as soon as you tick them. Before, changes were lost if you switched tabs without clicking “Save” (which is now only needed for the council names).
- Settings: the “Number of members” label no longer overlaps the 3/5 buttons, and long labels in the rules section no longer run into the next field (“Score: performance (parse) %” is now “Score: parse %”).

## 0.19.4
Security fixes.

- **First council list:** a raid lead is only accepted as the source of the first council list if they are in your guild. The lead of a pug raid can no longer set a fake council for new players (which then blocked the real council until `/lc councilreset`).
- **Own reservation:** a council member can no longer change their own locked reservation via “Enter for a player” – like a change request, another council member decides.
- **Privacy:** parse and engagement are only whispered to the raid lead if they are in your guild – no longer to the lead of a pug raid.
- Loot window messages without a valid item number are ignored instead of causing a Lua error.

## 0.19.3
Security fixes.

- **Free rolls** only count rolls from members of your own group – players standing nearby can no longer win an item.
- **Parse/engagement** from a raid lead without a council seat are only accepted if the raid lead is in your guild – the lead of a pug raid can no longer change your ratings.
- **Reservations:** if a raid is missing from the council's check (loot sources still loading after login), the list is rebuilt at most once a minute instead of rejecting valid reservations until the next reload.
- Names in council votes and in parse/engagement messages are cleaned of WoW formatting codes.

## 0.19.2
Security fixes.

- **Rolls:** a roll from a player with a similar name (e.g. “Ann Amüller” for “Anna Müller”) no longer counts as the eligible player's roll. The space-less name comparison is gone everywhere – also for score, loot cooldown, attendance and gear sets.
- **Reservations:** the council only accepts reservations for raids that exist in an installed loot source. Invented raid names can no longer fill the limit of 40 raids and block reservations for new raids.
- Names received from other players (council list, reservations, winners, reservers, vote candidates) are cleaned of WoW formatting codes.

## 0.19.1
Fixes from a code review.

- **Security:** permissions (council, raid lead, list owner, votes) no longer match names written without a space – a character called “Ann Amüller” could pass as “Anna Müller”.
- **Re-opening a corpse:** items keep their number in the raider window and their state (winner, council vote), even when loot slots move up. No more second council vote for an item that was already decided, and awards are no longer lost in the loot history.
- **Loot history:** every loot list gets a unique ID (full server time, counter and master looter), so awards from different raids can't collide and get dropped.
- **Raid evening:** syncing reservations no longer delays council votes – sync answers now use the low-priority queue.
- **Raid keys:** reservations are stored under a language-independent raid key (AtlasLoot). Players with clients in different languages now share the same raid, Russian clients can reserve with AtlasLoot, and the current raid is also recognized by instance ID. Existing reservations are moved over automatically.
- Tooltips: the Light Council block now also shows up again in comparison tooltips.
- Loot cooldown 0 weeks now really means no cooldown; the settings explain the cooldown and attendance period.
- Attendance: the sync request always fits into one message; the period is limited to 20 weeks (what the council syncs).
- Loot history sync fetches large gaps page by page instead of always sending the same 90 entries.
- Vote window: a player list that arrives late no longer clears your ticks and reason.
- Parse/engagement entered by a raid lead without a council seat now reach the council.
- Roll detection handles positional placeholders in the client's roll message; “waiting” in the raider window is translated.

## 0.19.0
- **Gear sets reworked:** sets are laid out by slot like the character window (armor, jewelry, weapons) with “4 of 10” per group and a green mark for items you already have. One item per slot (two rings, two trinkets) – a new item replaces the old one.
- Instead of ordering with arrows, mark important items with a star. The council sees “★ important”, “in set” or “has it” in the vote window and tooltips.
- **Reserve straight from your set:** every item in “My set” has a “Reserve” tick for the raid it drops in; a bar below shows the reservation for that raid and saves it (same selection as “My reservation”).
- “My reservation”: council and raid lead also get the “Council” tick on every item.
- New “Items” view in the gear sets tab: raids → bosses → items, pick items for your set with a tick; includes the item search.
- The “Raid loot” tab is gone: council and raid lead mark council items right in the “Items” view; the list of council items is under “Gear sets → Council items”.
- Existing sets are converted automatically. Older addon versions still understand the shared sets.

## 0.18.0
- New: **item search** by name or item ID across all raids of the loot source.
  - “Raid loot” and “My reservation”: search field above the boss list – picking a result jumps to the raid and boss and highlights the item.
  - “Gear sets”, “Council items” and the manual selection: type a name and pick from the list to add the item directly.
  - Arrow keys select, Enter takes the result, Escape closes. Case-insensitive, including umlauts and Cyrillic. Shift-click and typing IDs work as before.

## 0.17.1
- Fix: in the test vote (and whenever the raid lead is also on the council) the vote window could open without any players, so “Restrict” and “Sit out” were impossible. Messages to yourself are now delivered in order, and a player list that arrives late refreshes the window.
- The test vote uses one of your council items instead of an item that may not exist in Forever.

## 0.17.0
- New: **JSON export** of all data – loot history, attendance, sit-outs, players and their wins, council items, reservations, gear sets and the decision log. Open it with `/lc json` or under Loot history → Export → “JSON (all data)”.
- On logout or `/reload` the JSON is also written to the SavedVariables (`LightCouncilExport.json`), ready for a future website or upload tool. Turn it off with `/lc json auto`.
- Privacy: parse, engagement and the log are only included in a council member's export; votes are exported without voter names; test runs are left out.
- Exported texts no longer contain WoW color and link codes; one log message that was still German-only is now translated.
- Removed leftover code from the old softres.it and council item text imports (no longer used since reservations moved into the addon).

## 0.16.1
- Fairness: an item counts as owned in a gear set if the loot history shows the player received it (nobody can look needier by reporting false data).
- Other players' sets show when they were last updated; sets older than 14 days are marked “(old)” in the council window.
- Performance: “do I have this item?” is cached; set changes are only broadcast when something actually changed.
- Version requests (`/lc check`) are only answered from your own group, at most every 30 seconds.
- Long sets are no longer cut off in the middle of an item; “Rename” shows the current name.

## 0.16.0
- New: **gear sets**. Raiders build one or more named sets (e.g. one per biome) and mark the items that matter most. The addon detects what you already have (equipped, bags, bank).
- The active set is shared with everyone; “Gear sets → All sets” shows everyone's progress.
- The council vote window has a new “Set” column showing whether the item is in the player's set; tooltips show the whole set.
- “My reservation”: “+ Set” on every item; optional “Take from gear set” (the council turns this on under “Raid days” – pugs without a set reserve as usual).
- Item tooltips and the loot window show who has the item in their set and its place in your own set.

## 0.15.0
- Deleted loot history entries are synced and no longer come back.
- Version check: notice about newer versions; `/lc check` lists all versions in the raid.
- Item tooltips show council item and reservers (`/lc tooltip` to turn off).
- The language menu closes when clicking elsewhere.
- The version number lives only in the `.toc`.
- README, CHANGELOG and a translation check script; unused images removed.
- `UI_Main.lua` split into several files.

## 0.14.1
- Security: raiders can no longer raise the reservation round (previously anyone could delete all reservations).
- Votes and the raider window are accepted only from the raid leader or master looter; a loot list can only be changed by its creator.
- Sync requests throttled, raid keys limited, received texts sanitized.

## 0.14.0
- Multilingual: German, English, French, Spanish, Russian; language selection in the settings and via `/lc lang`.

## 0.13.0
- Attendance is synced between all council members.
- The first council list is only accepted from the raid lead, guild leadership or two council members; `/lc councilreset`.
- Parse/engagement are only whispered to the council and raid lead.
- Awards from the council or master looter only are added to the loot history.
- Texts are truncated UTF-8 safely.

## 0.12.0
- Configurable raid days with a login reminder to reserve.
- Loot history with sync and export, automatic awarding, Main/Off Spec rolls.
