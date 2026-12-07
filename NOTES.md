# Advancement Plus — notes

Renamed 2026-12-06 (user's pick, after "Character Advancement", the game's own window): addon folder
`AdvancementPlus` (was `CoAPlanner`), title "Advancement Plus", global `AdvancementPlus`, saved variables
`AdvancementPlusDB` (install.ps1 copies an old `CoAPlanner.lua` once and removes the old addon folder). Commands
`/adv` and `/advplus` (the old `/coat` was dropped in 0.9.4). Key binding names (COAPLANNER_*) kept so existing bindings survive.
Older entries below use the old names.

Status: **v0.6.0: renamed to Advancement Plus.** Next big item (user): the Wardrobe tab. v0.4.0 (search + slots) confirmed working. v0.3.0 confirmed
working by the user. Look: B · Compact Ledger, Omarchy palette. QA of import/apply/spec switch/ESC still pending (user: later).

## Build / test procedure

```sh
python -I tools/gen_data.py --dbc extracted/files/DBFilesClient --out CoAPlanner/Data   # regenerate Data/*.lua
luacheck CoAPlanner                                                                     # lint (.luacheckrc)
lua5.1 tests/test_share.lua                                                             # offline State/Share test
```
`lua5.1` is `C:\ProgramData\chocolatey\lib\lua51\tools\lua5.1.exe`. `tests/fixture_ranger.lua` is generated from
the DBC (Ranger class + Dueling trees); regenerate it with the snippet in the conversation log if the trees change.
Install: `pwsh tools/install.ps1` (mirrors `CoAPlanner\` into `C:\Games\CoaCore\Interface\AddOns\CoAPlanner`;
user approved it running on 2026-12-05). Then /reload, or restart the client when files/folders were added. Snapshot: client files of 2025-10-28 (+ Extensions.dll 2026-12-05),
server repo `C:\Temp\coa` @ bc51eedb (2026-12-05).

## Refresh procedure (client patched)

```sh
cd C:/Code/coa-planner
rm -rf extracted/files extracted/index.tsv extracted/manifest.tsv
python -I tools/extract_client.py --data C:/Games/CoaCore/Data --mpqcli D:/Downloads/mpqcli-windows-x86_64.exe --out extracted
```
(The Extensions.dll "Usage:" scan is still a one-off command; it becomes a tool script in Phase 3.)
- `tools/mpqindex.py` — load order (copied from repo `apps/coa-dbc/client_dbc.py:archive_rank`): base < locale <
  numbered patches < `enUS/patch-enUS*` < lettered patches sorted by suffix (`patch-A` … `patch-ZZZW`). Later wins.
- `tools/extract_client.py` — selects every `Interface\**\*.lua|xml|toc` plus talent DBCs, extracts the newest copy,
  falls back to the next-newest archive when extraction fails. Writes `extracted/index.tsv` (every file of every
  archive), `extracted/manifest.tsv` (winner / overridden / failed per file).
- Last run: 1484/1485 files. `Interface\SharedXML\AnimationTemplates.lua` exists only in patch-B and does not extract.
  Some files listed in `enUS/patch-enUS.MPQ` fail and fall back to `enUS/locale-enUS.MPQ` (e.g. Blizzard_VehicleUI).
- Empty placeholder archives (only `(listfile)`/`(attributes)`): patch-4, -5, -C, -W, -WB, -WC, -P, -CZZ.
- API signature scan: `extracted/extensions_usage.txt` = all `Usage: C_…` strings from `C:\Games\CoaCore\Extensions.dll`.

## Where things are

| What | Where |
|---|---|
| CoA talent window (class + spec tree) | `Interface\AddOns\Descension_CoATalents\` (LoadOnDemand, deps Descension_TalentUI, Descension_Collections) |
| Tree base (node/connection/gate building) | `Interface\AddOns\Descension_TalentUI\TalentTreeBase.lua` |
| Node button logic (click = add/remove pending) | `Interface\FrameXML\CharacterAdvancement\CATalentBaseMixin.lua`, `CATalentChoiceBaseMixin.lua` |
| Utils (import/export URL, apply confirm) | `Interface\FrameXML\Util\CharacterAdvancementUtil.lua`, `StaticPopup.lua:66-100` |
| Hero Architect (server-hosted shared builds) | `Interface\AddOns\Descension_BuildCreator\`, `FrameXML\Util\BuildCreatorUtil.lua` |
| Older Ascension CA browser | `Descension_CharacterAdvancement`, `Descension_CharacterAdvancementSeason9` |
| C_ API implementation | `C:\Games\CoaCore\Extensions.dll` (not Ascension.exe) |
| Server rules | `src/server/coa/AscensionCoATalentData.cpp` (DBC → rules), `AscensionCompat.cpp:2040-2500` (learn + upload validation), `AscensionCoATalentState.*`, `AscensionFreepickRules.cpp:308` |

`Data\Content\CharacterAdvancementData.json` is **stale Ascension data, not CoA**: same ids mean different nodes
(31133 = "Farstrider" there, "Falconstrike" in CoA DBC). Do not use.

## Data findings

- `CharacterAdvancement.dbc`: 10255 rows, 179 fields, 692-byte records (packed, unaligned after ~byte 396).
  Dword fields (as the server reads them): 0 ID, 1 Type (string "Talent"/…), 2-4 RequiredEntry, 5-9 RankSpell,
  14 AECost, 15 TECost, 26 RequiredLevel, 29 Group, 32 ClassType, 33 Tab, 38 TabAEInvestment, 39 TabTEInvestment,
  47 Name[enUS] (string), 64 Icon? (string), 73 Flags (0x2000 free unlearn).
  Byte-addressed (found by matching the website): PositionX float @398, PositionY float @402, SizeX @406, SizeY @410,
  ConnectedNodes uint32[] @415 (slot count not yet confirmed). NodeType location not yet found.
- Website node ids == CharacterAdvancement entry ids (verified for Ranger: 31133, 30926, 7050, 34184, 6436 …).
- Website `spec=<n>` == `CharacterAdvancementTabTypes.ID` (Ranger: Survival=2 ["Farstrider" on site], Dueling=55
  ["Brigand"], Class tab = 87). `SwitchActiveChrSpec` uses `ChrSpecs.ID` (Ranger 28 Archery, 29 Survival, 30 Dueling).
- ConnectedNodes lists the node's *parents* (34184 → [7050, 30926]), same as the site's "links".
- Budget: `CharacterAdvancementEssence.dbc` rows with key=classId (12-32), flags 3-6 zero: level @1, AE @7, TE @8.
  Matches site (Ranger L37 = 14/14, L60 = 26/25, L80 = 36/35). Runtime: `GetExpectedAE(level)` / `GetExpectedTE(level)`.

## Runtime API (from Extensions.dll usage strings + FrameXML calls)

Full list with signatures: `extracted/extensions_usage.txt`. Talent-relevant subset:

- Tree: `GetEntriesByClass(className, tabName, withMasteries)` → array of entries; `GetTalentsByClass`,
  `GetSpellsByClass` (same args), `GetEntryByInternalID(id)`, `GetEntryBySpellID(spellId)`, `GetAllEntries()`,
  `GetTabName(tabType)`, `GetClassName(classType)`, `IsConnectionAllowed(fromId, toId)`,
  `KnowsConnectedNodesFor(entryId)`, `GetLowestInvestmentRequired(classType, tabType)`.
  Entry keys (DLL strings): ID, Name, Type, Spells, Class, Tab, ClassType, TabType, RequiredLevel, AECost, TECost,
  Quality, QualityCost, Column, Row, RequiredAEInvestment, RequiredTEInvestment, RequiredClass{AE,TE}Investment,
  RequiredTab{AE,TE}Investment, Points, RequiredClassPoints, Masteries, ConnectedNodes, Group, PositionX, PositionY,
  RequiredIDs, NodeType (SpendCircle/SpendSquare/SpendHex/SpendDiamond), ParentNode, SizeX, SizeY, Distance, Anchor,
  Color, SpellCastReq, Flags.
- State: `IsKnownID`, `GetTalentRankByID(id)` → rank, maxRank; `GetKnownTalentEntries()`, `GetActiveChrSpec()`,
  `GetLearnedAE/TE`, `GetRemainingAE/TE`, `GetTabTEInvestment(class, tab, min)`, `GetGlobalAE/TEInvestment`.
- Pending build (the official edit flow): `AddByEntryID(id, numRanks)`, `CanAddByEntryID(id, numRanks)` → ok, reason;
  `RemoveByEntryID(id)`, `CanRemoveByEntryID(id)`, `GetPendingRankByEntryID(id)`, `IsPending()`, `IsPendingEntryID`,
  `GetPendingRemainingAE/TE()`, `GetPendingTab{AE,TE}Investment(class, tab, min)`, `ClearPendingBuild(forReset)`,
  `ClearPendingBuildByTab(class, tab, forReset)`, `CancelPendingBuild()`,
  `CanApplyPendingBuild()` → ok, reason, traversalError, entryID, entryRank, marksCost, goldCost, tokenType, tokenCost;
  `ApplyPendingBuild()`.
- Import/export: `ExportBuild(includeREs)` → link string (format unknown, need /dump);
  `ImportPendingBuild(buildURL)` → success, traversalError, entryID, entryRank; `ImportPendingBuildID(buildID)`.
- Spec: `SwitchActiveChrSpec(specID)`, `CanSwitchActiveChrSpec(specID)`, `C_ClassInfo.GetSpecInfoByID(id)`.
- Direct (non-pending) learn: `LearnID`, `UnlearnID`, `CanLearnID`, `CanUnlearnID` (entryId or {ids}).
- Events: CHARACTER_ADVANCEMENT_PENDING_BUILD_UPDATED, CHARACTER_ADVANCEMENT_UPDATE_ENTRIES_RESULT(success, reason),
  CHARACTER_ADVANCEMENT_ENTRY_PATCHED(isNew, class, tab, entryID), ASCENSION_CA_SPECIALIZATION_ACTIVE_ID_CHANGED,
  ASCENSION_KNOWN_ENTRY_UPDATED / _REMOVED / ASCENSION_KNOWN_ENTRIES_UPDATED, CHARACTER_ADVANCEMENT_LEARN_RESULT,
  CHARACTER_ADVANCEMENT_UNLEARN_RESULT, CHARACTER_ADVANCEMENT_BUILD_LEVEL_UPDATED.

## Official flow

Left click node → `CanAddByEntryID(id,1)` → `AddByEntryID(id,1)` (pending). Right click → `RemoveByEntryID`.
Save → `CharacterAdvancementUtil.ConfirmApplyPendingBuild()` → `CanApplyPendingBuild()`; if marks/gold cost,
popup CONFIRM_APPLY_PENDING_BUILD, else `ApplyPendingBuild()`. Undo → `CancelPendingBuild()`.
Import → popup → `CharacterAdvancementUtil.GetBuildFromURL` (accepts `?talents=…` or `…/overview/<link>`) →
`ImportPendingBuild`. Share → `ExportBuild(true)` → `https://ascension.gg/v2/builder/coa/overview/<link>`.

## Rule disagreements (to resolve with the user)

1. Adjacency: client enforces ConnectedNodes (KnowsConnectedNodesFor / IsConnectionAllowed). Server apply path
   (`ApplyKnownEntriesUpload`) checks only RequiredEntry (DBC fields 2-4, nearly empty for talents), not
   ConnectedNodes.
2. Paid choice groups (e.g. Ranger 6436/11336, group 705068, 1 TE each): server enforces exclusivity only for
   free (0-cost) choice groups; client UI shows all groups as choice nodes.
3. Identity passives: server forces RequiredLevel=10 and clears requirements for spec identity entries (except
   4037, 4041); the DBC/website may show other values.

## Respec cost (server, AscensionCoATalentState.cpp:286-347, AscensionCompat.cpp:2457-2494)

- Charged per known paid talent that the new build drops entirely (rank -> 0). Lowering a multi-rank talent while
  keeping it is not in the charged list (per code; confirm in game).
- Per talent: `level * 4` Runes of Ascension (item 375250); if Runes run out, gold
  `tier * level * 0.25` copper (+ a repeat surcharge from reset credits); tier 32/71/521/1107/2221 for
  levels <=19/<=29/<=49/<=59/60+. Free at level <= 10 or when the entry has flag 0x2000 (free unlearn).
  Auto-granted and spec-signature entries are never charged.
- Runtime: `CanApplyPendingBuild()` returns marksCost and goldCost for the staged build: use that as the source of truth.

## Decisions

- In-game facts (user /dumps, 2026-12-05): entry keys as in dump 1 (Tab is a name, e.g. "Survival"; Icon is a
  file name under Interface\Icons; ConnectedNodes = parents). C_ClassInfo.GetSpecInfo has ID, Spec, Name,
  Description, SpecFilename, PassiveID (identity entry), PassiveSpell, ExampleSpells, PrimaryStats,
  DifficultyRating, role flags. CanApplyPendingBuild after one removal at level 45 -> true, marks 180, gold 0.
- Share rule (verified against the user's site link): every entry with rank > 0 in the class tree and the active
  spec tree, except specInfo.PassiveID, sorted by id, `idxN` for N > 1; spec = CharacterAdvancementTabTypes.ID.
- User: no spec art for now (plain window).
- v0.2.0 (after first in-game test): user's Omarchy palette (accent #8b75d9, bg #0d1020/#090b18, learned = accent,
  can-learn = green #4fd6a8, adding = cyan #6fe9f5, removing = red #e8566b, gate = orange #e08b72); rounded
  buttons with sheen; gate shown like the default window (only the next locked row: lock badge with points still
  needed + tooltip); "Class points / Spec points" instead of AE/TE; Share copies and flips its label to
  "Copied!"; spec view sized explicitly (first-open overlap bug); cost block right-aligned.
- v0.3.0: user chose side-by-side choice nodes ("A or B" in a bracket, untaken side fades; falls back to
  split halves when a neighbour sits in the next column of the same row) and Cinzel (titles) + Inter (body).
  Fonts are bundled in CoAPlanner\Fonts (static TTFs: Inter 4.1 from github.com/rsms/inter releases,
  Cinzel Bold from github.com/NDISCOVER/Cinzel), OFL licenses next to them; game fonts are the fallback.
- User: no git init yet.
- v0.4.0 (2026-12-06, demo board "Round 3" on the design canvas approved):
  - Talent search in a toolbar row under the header: matches name or tooltip text (GetSpellDescription, else a
    hidden tooltip scan, cached per spell); hits get a yellow ring, the rest fade; disabled on the spec screen.
  - Specialization slots ("Specialization I-XX", SPEC_SWAP_SPELLS in FrameXML Constants.lua; slot 1 always known,
    others when IsSpellKnown(spell)). Active = C_CharacterAdvancement.GetActiveSpecID() (1-based). Switch = a
    SecureActionButtonTemplate (type "spell", spell = slot spell name) laid over each menu row; casting is protected
    in 3.3.5. Secure buttons are parented to UIParent and placed by coordinates (anchoring them to our frames would
    make the main window protected); the menu never opens in combat and closes on PLAYER_REGEN_DISABLED, window
    drag and scale change. PreClick checks Slots.BlockReason (combat, locked, active, moving) and only then undoes
    staged changes. Do NOT call SpecializationUtil from the addon: ActivateSpecialization does HideUIPanel and
    GetSpecializationInfo writes the game's slot-name table, both from insecure code -> taint (the game's own
    WriteSavedSpecializations refuses insecure callers). Names: CoAPlannerDB.slotNames["Name-Realm"][i], else the
    slot spell's name. Lost vs the game helper: its stable-pet / build-draft warnings.
    Not confirmed yet that the CoA server supports slot switching (needs in-game check).
  - Point chips moved from the header to the toolbar row (header got too wide with the slot button).
- 2026-12-06 dropped: top-10 players list from coa-core.org (/api/classes/<slug> "top", /api/armory/characters/<name>
  has "talents": spec, level, build in share format). User skipped it. Constraints learned: the addon ships to other
  players, so nothing may run outside the addon (no scheduled tasks/scripts), and addons cannot go online, so web
  data would have to be snapshotted at release. The site rate-limits to ~1 request/s. In-game alternative noted:
  C_CharacterAdvancement.InspectUnit / GetInspectedBuild (copy a nearby player's build).
- User: lowering a rank must cost Runes on commit. The footer shows what CanApplyPendingBuild reports; to verify
  in game that it reports a cost for a rank decrease (server code only lists fully dropped entries).
- 2026-12-05 MVP redefined by the user: a restyled replacement of the CoA talent window (not a planner for future
  levels yet): share to coa-core.org, spec switching, add/remove talents, reset class/spec/all/individual,
  respec cost display. Vanity/Wardrobe out of scope. Two UI directions mocked up for selection:
  https://claude.ai/artifact/HgXQQFC2aYej9pnANRqhcv (A "Field Manual" with sidebar, B "Compact Ledger" with bottom bar).
- v0.5.0 (2026-12-06): Vanity page. User: talents and vanity must be ONE window with tabs, like the game's window:
  tabs under the main window (UI:SetTab, db.tab); width follows the talent trees, min height 760 on the Vanity tab;
  /coat vanity and the keybind open the window on the Vanity tab. Design: canvas
  board "Round 4" (E-Vanity). User: everything is bought with Bazaar Tokens (item 975001 = ItemData.BAZAAR_TOKENS, a bag
  item; balance = GetItemCount). Wardrobe stays out of scope.
  - Data (Descension_VanityCollection/VanityStore.lua, FrameXML StaticPopup.lua, SharedXML/Enum.lua):
    C_VanityCollection.QueryItems(search, categoryFlags, filterFlags, sort=1, offset, count) -> { total, items = {
    itemid, name, quality, icon, group (Enum.VanityCategory bits), flags, btCost, spCost, dpCost, description, artwork,
    creaturePreview (display id), contentsPreview (item ids to try on), owned } }; IsCollectionItemOwned(id);
    RequestDelivery(id) (disabled when flags has Enum.VanityFlags.CannotBeDelivered 0x4); Purchase(id,
    Enum.VanityCurrency.BazaarTokens) after StaticPopup "VANITY_PURCHASE" (data = { hasCurrency, purchase });
    IsPurchaseInProgress(). Heirloom = item quality 7. Categories: plain ones are single bits (AzzarFaire is
    0x80000000: compare band(...) ~= 0, LuaBitOp is signed); groups Weapons/Armor/Spells/Misc have prefix bits
    0x100000/0x200000/0x400000/0x800000 and sub flags = prefix + bit (armor slot and material are both subs).
  - The addon loads the whole collection (pages of 200) and filters itself, so combined filters are exact: groups AND,
    choices inside a group OR (armor slot and material are separate rows). Sidebar counts ignore the ownership filter.
  - Purchase notification is a client custom event: ASCENSION_STORE_COLLECTION_ITEM_LEARNED(itemID), delivered via
    C_Hook:Register (ns.OnCustom); used for "Deliver to bags right after buying" (db.vanityAutoDeliver, default on).
  - Saved: db.vanityFilter (not the search text), db.vanityView, db.vanityFavs[itemID] (account-wide), db.vanityPoint.
  - Preview is our own DressUpModel: SetDisplayInfo(creaturePreview) or SetUnit("player") + TryOn(contents); drag
    turns, wheel zooms (SetPosition). Unlike the game's window it never touches the uiScale CVar.
  - In game (2026-12-06): the collection's armor bits are wrong for some items (seasonal cloth/leather shoulders
    tagged Plate). Material and slot now come from GetItemInfo (subclass mapped through GetAuctionItemSubClasses(2),
    equipLoc -> slot), category bits only as fallback; uncached armor items are requested via TryCacheItem /
    Item:Query, one per 0.1 s. Enum.ItemQuality.Vanity = 6 is drawn in the same gold as Heirloom (7): not heirlooms.
    Header and sidebar counts now describe the whole collection regardless of filters.
  - Real data (/coat vanitydump 2026-12-06, 3385 items; fixture tests/fixture_vanity.lua via
    tools/gen_vanity_fixture.lua; tests/test_vanity_real.lua): query fields additionalText, allowableClass,
    allowableRace, artwork, btCost, categoryMask (= group), contentsPreview, creaturePreview, description, dpCost,
    flags, group, icon, id, itemID/itemid, learnedSpell, name, owned, quality, spCost, spellPreview. Filter flag
    totals: 0 -> 3385, Owned 0 (this account owns nothing), Unowned 3385, Purchasable 2271 (= btCost > 0), Deliverable
    3384, Heirloom 114, Manastorm 155. Only btCost is used (dp/sp 0 everywhere). Heirlooms (quality 7) are tagged
    Convenience only -> category Armor/Weapons and weapon type also come from GetItemInfo (item.kind/item.weapon).
    Armor tags: material wrong on 13, missing on 90; slot wrong on 77. Outfit boxes (item type Junk) keep their tags.
  - Missed at first: Enum.VanityCategory.TamedPets (prefix 0x1000000: Whistle, SummonStone, Vellum, Warhorn,
    Lodestone), defined below the other groups in SharedXML/Enum.lua; the "all items" query left those out (e.g.
    Dark Ranger General's Kit). Enum.VanityCurrency.BazaarTokens = 3 (SeasonalPoints 1, DonationPoints 2).
  - The game's window queries with categoryFlags = Enum.VanityCategory.All, which the client never defines (nil =
    no category restriction). A mask of all known categories drops items (Weathered Ranger's Garments, Weathered
    Tomahawk/Memento Axe). Load now queries with nil (pcall), the mask only as fallback.
  - Dump 2 (2026-12-06 10:50): no-category query = 10730 items (mask query 3385: it only returned items that
    also carry a plain category bit). 7345 were missing: weapons 3147, armor 1490 (605 outfit sets), tamed pets
    2372, spells, misc. 5266 had no cached item data at dump time. Item data loading is now prioritized: armor +
    heirlooms first (~20/s, window counter shows only these), the rest in the background for the tooltip search;
    at most 8 requests in flight, given up after 10 s. Tooltips are read only once an item's data is cached.
    tests/test_vanity_real.lua derives its expected numbers from the fixture.
  - Performance (2026-12-06, user: opening froze): the collection loads once per session in slices (one query
    page or 600 items per frame, ~72 frames), starting 5 s after PLAYER_ENTERING_WORLD (preload) or when the tab
    opens; reopening only refreshes owned status. Categories are cached per item (item.cats, recomputed when the
    item's own data arrives). Refreshes while data streams in are coalesced (MarkDirtySoon: 1 s for item data,
    0.25 s for load progress, 0.2 s for bags). One filter pass over 10730 items: ~8 ms in plain Lua 5.1.
  - Review fixes (2026-12-06): background OnUpdate jobs (loader, item-data fetcher, tooltip reader) run inside
    Guarded(): an error stops the job with one chat message instead of repeating every frame (the loader keeps what
    it loaded). Preview TryOn callbacks are skipped when another item was picked meanwhile. VData.SubCounts is
    cached (invalidated by Resolve and load). Material chips are counted only under Armor. Sorts break ties by id.
  - Unverified until in-game: what filterFlags 0 returns (we fall back to Owned|Unowned when empty), paging, whether
    QueryItems' "owned" field is set, consumables' delivery behaviour.

