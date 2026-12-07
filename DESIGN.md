# CoAPlanner — Phase 2 design (MVP)

Chosen look: **B · Compact Ledger** (https://claude.ai/artifact/HgXQQFC2aYej9pnANRqhcv, boards B-Talents / B-Specs).

## MVP scope

A restyled replacement for the CoA talent window, for the logged-in character's class:

1. Talent view: class tree + active spec tree side by side, level passives rail, point counters.
2. Change talents: left-click adds a rank, right-click removes one (staged, like the official window).
3. Reset: class tree, spec tree, all, or one talent (right-click to 0).
4. Live respec cost of the staged changes (Runes of Ascension / gold) and Runes held.
5. Apply / Undo.
6. Spec selection view and switching spec.
7. Share: copy a coa-core.org calculator link of the current (staged) build.
8. Import a coa-core.org link into the staged build (stretch goal inside MVP; see Risks).

Out of scope for now: Vanity, Wardrobe, Hero Architect lists, planning for a future level, other classes,
saved plans.

## Principle: drive the official API, own only the look

No rules engine and no generated data in the MVP. Every rule check, every change and the cost come from the
same `C_CharacterAdvancement` calls the official window uses (see NOTES.md → Official flow). Consequences:

- What the addon allows is exactly what the official window allows, and the server still validates on Apply.
- The client/server rule disagreements from Phase 1 (adjacency, paid choice groups) do not need a decision for
  the MVP: the client's `CanAddByEntryID` decides, as it does today.
- No DBC generator is needed until we plan future levels or other classes. The DBC findings stay in NOTES.md.

## Files

```
CoAPlanner/
  CoAPlanner.toc        Interface 30300, SavedVariables CoAPlannerDB, file order below
  Bindings.xml          "Toggle CoA Talents" key binding
  Core.lua              addon table, event dispatcher, slash command, SavedVariables defaults
  Theme.lua             colours, fonts, sizes (the B palette), small widget factories (button, chip, panel)
  Api.lua               the only file that calls C_CharacterAdvancement / C_ClassInfo; normalises results
  State.lua             builds the view model (nodes, ranks, states, points, gates, changes, cost)
  Share.lua             coa-core.org URL build + parse, clipboard copy
  Ui/Frame.lua          main window: header, footer, view switching, open/close, ESC handling
  Ui/Tree.lua           one tree widget: node pool, connector lines, gates, passives rail
  Ui/Node.lua           node button: square icon, rank badge, state colours, choice (split) node, tooltip
  Ui/Footer.lua         reset group, change chips, cost, Undo/Apply
  Ui/SpecView.lua       spec list rows, switch + confirm
  Ui/SharePopup.lua     link strip with highlighted EditBox; import box
```

One global: `CoAPlanner` (plus `CoAPlannerDB`, and the `SLASH_COAPLANNER1` / `BINDING_*` globals WoW requires
by name). Each file starts `local _, ns = ...` and uses `ns`; `CoAPlanner = ns` is set once in Core.lua.

## Data flow

```
events ──► Core dispatcher ──► State:MarkDirty() ──(next OnUpdate, once)──► State:Build() ──► Ui:Render(model)
clicks ──► Ui ──► Api (AddByEntryID / RemoveByEntryID / ClearPendingBuildByTab / …) ──► server/client ──► events
```

Events listened to: CHARACTER_ADVANCEMENT_PENDING_BUILD_UPDATED, ASCENSION_KNOWN_ENTRIES_UPDATED,
ASCENSION_KNOWN_ENTRY_UPDATED / _REMOVED, ASCENSION_CA_SPECIALIZATION_ACTIVE_ID_CHANGED,
CHARACTER_ADVANCEMENT_ENTRY_PATCHED (rebuild tree), CHARACTER_ADVANCEMENT_UPDATE_ENTRIES_RESULT (apply result
message), PLAYER_LEVEL_UP, BAG_UPDATE (Runes held), PLAYER_REGEN_DISABLED / ENABLED (combat lock).

### Api.lua (thin, testable wrapper)

| Function | Calls |
|---|---|
| `GetTree(tab)` | `C_CharacterAdvancement.GetEntriesByClass(classToken, tabToken, false)`; tokens from `CharacterAdvancementUtil.GetClassDBCByFile(classFile)` / `GetSpecDBCByFile(specInfo.Spec)`, class tab token `"Class"` |
| `GetActiveSpec()`, `GetSpecs()` | `GetActiveChrSpec()`, `C_ClassInfo.GetAllSpecs(classFile)`, `C_ClassInfo.GetSpecInfo(classFile, spec)` |
| `Rank(id)` | pending: `GetPendingRankByEntryID(id)`; known: `GetTalentRankByID(id)` → rank, maxRank |
| `CanAdd(id)`, `Add(id)` | `CanAddByEntryID(id, 1)`, `AddByEntryID(id, 1)` |
| `CanRemove(id)`, `Remove(id)` | `CanRemoveByEntryID(id)`, `RemoveByEntryID(id)` |
| `ResetTab(tab)`, `ResetAll()` | `ClearPendingBuildByTab(class, tab, Const.CharacterAdvancement.OnlyClearAllowed)`, `ClearPendingBuild(OnlyClearAllowed)` (same args as the official buttons) |
| `Undo()` | `CancelPendingBuild()` |
| `ApplyInfo()` | `CanApplyPendingBuild()` → ok, reason, traversalError, entryID, entryRank, marksCost, goldCost, tokenType, tokenCost |
| `Apply()` | `CharacterAdvancementUtil.ConfirmApplyPendingBuild()` (the official path: shows the official cost popup, then `ApplyPendingBuild`) |
| `Points()` | `GetPendingRemainingAE/TE()`, `GetPendingTabAEInvestment(class, "Class", 0)`, `GetPendingTabTEInvestment(class, tab, 0)` |
| `SwitchSpec(id)` | `CanSwitchActiveChrSpec(id)`, `SwitchActiveChrSpec(id)` |
| `ImportUrl(text)` | see Share |

### State.lua view model (per tree)

For each entry: id, name, icon (`GetSpellInfo(entry.Spells[1])`), grid x/y (`PositionX/Y`), links
(`ConnectedNodes`), group, gate (`RequiredTabAEInvestment` / `RequiredTabTEInvestment`), cost, rank, max, known
rank, and one state:

| State | Rule | Colour (Theme) |
|---|---|---|
| added | pending rank > known rank | blue #4ea8ff |
| removed | pending rank < known rank | orange #ff9a3d |
| learned | rank > 0, unchanged | gold #e2b84f |
| available | rank < max and `CanAddByEntryID` | green #4ecb71 |
| locked | otherwise | grey |

Entries sharing a grid cell and a Group → one split choice node. Entries with cost 0 and no group in the far
column → passives rail. Gates: lowest row per distinct gate value, open when tab investment ≥ gate.
Changes list = entries whose pending rank ≠ known rank. Cost = `marksCost` / `goldCost` from `ApplyInfo()`.

## UI layout (B, in-game sizes)

- Main frame ~1180×740 at UI scale 1, movable, scalable (Ctrl+wheel), position saved; ESC closes
  (`UISpecialFrames`); closing with staged changes asks Apply / Discard / Go back (same as the official window).
- Header: class icon, name, spec button (opens spec view), level, CLASS x/14 AE and SPEC x/14 TE chips,
  Share, Import, Close.
- Body: two tree panels. Nodes 38 px squares, grid step 52 px; connectors drawn with the client's `LineMixin`
  (`SharedXML\Util\DrawUtil.lua`) on plain textures; gate rule line + label.
- Footer: Reset [Class | Spec | All], change chips (scroll if many), "Respec cost N Runes of Ascension"
  (+ gold line when Runes are short, + "You have N" from `GetItemCount(375250)`), Undo, Apply (disabled with a
  tooltip giving `CanApplyPendingBuild`'s reason, like the official Save button).
- Spec view: three rows (art from `CharacterAdvancementUtil.GetThumbnailAtlas(class, spec)`, name, roles,
  primary stat, complexity, description, `ExampleSpells` icons), "View talents" on the active one, "Switch to X"
  + inline confirm on the others.
- Tooltip on nodes: `GameTooltip:SetSpellByID(next-rank spell)` + rank line + "Left-click: learn / Right-click:
  unlearn" + gate text, matching the official tooltip.
- Fonts: game fonts (Friz Quadrata for headings, Arial Narrow for numbers) so we ship no font files. Optional
  later: bundle Barlow (OFL) for the exact mockup look.

## Opening the window

- `/adv` (and `/advplus`), plus a key binding in the Key Bindings menu.
- Setting `replaceDefault` (off by default): when on, the Talents key and micro button open CoAPlanner instead
  of the Character Advancement tab. Implemented by wrapping the global `ToggleCollections` only for the
  Character Advancement case. Off by default because replacing a Blizzard global can cause taint; the official
  window stays one click away via a small "Classic view" button in our header.

## Share and import

- Share URL: `https://coa-core.org/talents/<ClassSlug>?spec=<tabId>&level=<level>&build=<id>[xN],…`
  - `ClassSlug`: the site's class name (e.g. `Ranger`, `WitchDoctor`?); a small table in Share.lua, to verify.
  - `tabId`: the spec's `CharacterAdvancementTabTypes` id (Ranger Brigand = 55); taken from the entry's
    `TabType` field if it is numeric, else a small map. Verify with a /dump.
  - `build`: ids with pending rank > 0 in the class tree and the active spec tree, `idxN` when N > 1.
    Which entries the site includes (auto-granted passives? free choice nodes?) is to be verified against a real
    site link.
- Copy: `Internal_CopyToClipboard(url)` (exists in this client) with a chat confirmation; fallback: the link
  strip's EditBox is focused and highlighted for Ctrl+C.
- Import: parse `build=`, check the class and spec match, `CancelPendingBuild()`, then add entries in tree order
  (row, then column) with retries until no progress, each via `CanAddByEntryID` / `AddByEntryID`; report the ones
  that could not be added. Nothing is applied until the player clicks Apply.

## Risks and things that may be rejected or protected

- No call here is a protected (secure) function in 3.3.5; all are plain Lua APIs the official addon calls.
  Unknown: whether `ApplyPendingBuild` / `SwitchActiveChrSpec` require a hardware event. We only call them from
  clicks, so it does not matter.
- The server refuses changes in combat (`CA_LEARN_NOT_IN_COMBAT`): the addon disables editing in combat.
- Apply can be refused by the server (`CA_UPDATE_ENTRIES_*`): we show the result event's reason.
- Removing talents costs Runes or gold: Apply always goes through the official confirmation popup when there is
  a cost.
- Import ordering: `AddByEntryID` checks links and gates against the staged build, so order matters; the
  retry loop handles that. Paid choice groups: the first one added wins.
- Clicking far ahead fast fires many events: State rebuilds at most once per frame.

## Open questions (need in-game answers)

1. `/dump C_CharacterAdvancement.GetEntryByInternalID(34184)`: exact keys (Tab/TabType format, Icon, Spells).
2. `/dump C_ClassInfo.GetSpecInfo(select(2,UnitClass("player")), C_ClassInfo.GetAllSpecs(select(2,UnitClass("player")))[1])`
3. `/dump C_CharacterAdvancement.CanApplyPendingBuild()` after staging one removal of a known talent (cost
   fields).
4. A coa-core.org link of a build you have (to confirm which entries the site lists) and the site's class slugs.
5. Spec art behind the trees: muted background or plain (as in the mockup)?
6. Lowering a rank without removing the talent appears free in the server code: show it as free?
