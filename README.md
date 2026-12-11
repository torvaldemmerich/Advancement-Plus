# Advancement Plus

> **Beta (0.9).** Everything works in our own testing, but some parts haven't been tried by many players yet.
> If something looks wrong, please [open an issue](https://github.com/torvaldemmerich/Advancement-Plus/issues).

A better **Character Advancement** window for **Conquest of Azeroth**.

Advancement Plus replaces the default talent window with a cleaner, faster one, and adds a much easier way to
browse, buy and deliver your **Vanity** items and to change your look in the **Wardrobe**. Everything sits in one
window with three tabs: **Talents**, **Vanity** and **Wardrobe**.

![The Talents tab: class tree and spec tree side by side](images/talents.png)

---

## What's different from the default window

### Talents tab

- **Both trees side by side**, class tree and spec tree, with clear colors:
  - mint = learned, soft blue with a pulsing glow = you can put a point in it now, gold = you are adding it,
    red = you are removing it.
- **"Pick one of two" talents** are shown side by side with an "or" between them, so you see both choices at once.
- **Locked rows** show a lock with how many more points you need. Hover it for details.
- **Plain-language point counters**: "Class points" and "Spec points" instead of AE / TE. Unspent points are
  hard to miss: the counter turns into a mint "2 to spend" pill, and the Talents tab shows the count from the
  other tabs.
- **Respec cost up front.** Before you click Apply, the bottom bar shows what your changes will cost in Runes
  of Ascension, and how many Runes you have.
- **Reset with one click**: only the class tree, only the spec tree, or everything. Nothing changes until you
  click **Apply**; **Undo** throws your changes away.
- **Search talents.** Type a word like "bleed", "stun" or "crit": matching talents light up, everything else
  fades. It searches talent names and their tooltip text.
- **Specialization slots** (Specialization I, II, ...): switch between your saved builds from a drop-down
  and give them your own names.
- **Share your build.** One click copies a link to your build on the coa-core.org talent calculator, ready to
  paste in Discord or a browser.
- **Import a build.** Paste a coa-core.org talent link and the build is set up for you to review and apply.

Click your spec name at the top to see all specializations and switch between them:

![The specializations view](images/specializations.png)

### Vanity tab

![The Vanity tab: categories, filters, the item list and the preview](images/vanity.png)

- **Everything on one screen**: categories on the left, the items in the middle, a preview on the right. No
  more flipping through pages of 9 items.
- **Filters you can see.** Pick a category (Mounts, Pets, Tamed pets, Weapons, Armor, Jewelry, ...), then narrow
  it down:
  - weapon or armor type (Bow, Two-handed axe, Shoulder, ...), armor material (Cloth, Leather, Mail, Plate), or
    Neck / Ring / Trinket under Jewelry,
  - Owned / Not owned, **Heirloom**, **Vanity**, **I can afford**, and **Hide not sold** (on by default).
  - Filters combine the way you expect, for example *Heirloom + Mail + Shoulder*.
  - Every active filter shows as a little tag you can click away, or use **Clear all**.
  - When **Hide not sold** hides some of your search results, the window says so and offers to show them.
- **Search that finds more**: item names, descriptions and tooltip text. Search "experience" to find the
  heirlooms with an experience bonus.
- **Heirlooms and Vanity items are easy to tell apart**: heirlooms keep their gold name, Vanity items are shown
  in pink, and each gets a small tag.
- **Your Bazaar Tokens** are always visible, prices turn red when you can't afford them, and the Buy button
  tells you how many tokens you're missing.
- **Buy and deliver in one go.** With "Deliver to bags right after buying" on, a purchase goes straight to your
  bags. Owned items: double-click to deliver.
- **A proper preview**: drag to turn the model, scroll to zoom. Mounts and pets show their model, gear is shown
  on your own character.
- **Favourites**: right-click an item to star it.
- Your view and favourites are remembered. Filters and search start fresh each time you open the window, unless
  you tick **Remember filters and search** in Settings.

### Wardrobe tab

![The Wardrobe tab: your character with its slots, filters and a grid of looks](images/wardrobe.png)

- **Your character in the middle**, large and turnable, with a button for every slot around it (the small buttons
  under your weapons are the illusions).
- **A grid of small models**, each wearing one look, that scrolls instead of flipping through 150 pages.
- **Click a look** to see it on your character. If you have collected it, it's picked straight away and listed
  in the **Changes** bar at the bottom. Looks you haven't collected are dimmed: click them to preview them.
- **Nothing changes until Apply.** **Undo** drops your picks; right-click a slot to undo just that slot.
- **Back to your item's look**: right-click a slot with no change staged (or use the small arrow on its corner) to
  show the item you have equipped as it really looks, instead of searching for it again.
- **Slots spaced like the game's own Wardrobe**: the left column runs the full height, the right column sits
  centred beside it.
- **Filters you can see**: Collected / Not collected, quality, and armor type (weapon types on weapon slots),
  plus sort and search, and **Clear all** to start over.
- **Incarnations, Cosmetics and Sets** have their own sections. Sets show how many pieces you have.
- **Outfits**: save your look as an outfit, put one on with a click, right-click to delete.
- **Show transmog** and **Show spell visuals** switches at the top.

---

## Installing

1. **Download.** Go to the [Releases page](https://github.com/torvaldemmerich/Advancement-Plus/releases), open the
   newest release and download the file **AdvancementPlus-x.y.z.zip** (under "Assets").
2. **Open the ZIP.** It contains one folder called **AdvancementPlus**. That folder is the addon.
3. **Copy it into your game.** Go to the folder where Conquest of Azeroth is installed, then into
   **Interface**, then **AddOns**, and paste the **AdvancementPlus** folder there.

   When you're done, this file must exist (your game folder may be somewhere else):

   ```
   ...your game folder...\Interface\AddOns\AdvancementPlus\AdvancementPlus.toc
   ```

   If you see `AddOns\AdvancementPlus\AdvancementPlus\...`, the folder is one level too deep: move the inner
   **AdvancementPlus** folder up into **AddOns**.
4. **Start the game** (if it was running, close it completely first; reloading is not enough for a new addon).
5. On the character screen, click **AddOns** (bottom left) and make sure **Advancement Plus** is ticked.
6. In game, type **/adv** in chat to open the window.

**Updating:** delete the old **AdvancementPlus** folder from AddOns, then do steps 1 to 4 again. Your
settings are kept.

**Removing:** delete the **AdvancementPlus** folder from AddOns.

---

## Chat commands

Type these in the chat box.

| Command | What it does |
|---|---|
| `/adv` | Open or close the window |
| `/adv vanity` | Open the window on the Vanity tab |
| `/adv wardrobe` | Open the window on the Wardrobe tab |
| `/adv replace on` | Your Talents key (N) opens Advancement Plus instead of the default window. `/adv replace off` switches back. |
| `/adv welcome` | Show the welcome screen again |
| `/adv classic` | Open the default Character Advancement window |
| `/adv scale 0.9` | Make the window bigger or smaller (from 0.5 to 1.5); the scale slider in Settings does the same |
| `/adv help` | Shows the list of commands |

`/advplus` works as well as `/adv`. The first time you log in with the addon, a welcome screen explains how to use
it and lets you choose whether your Talents key (N) opens it. The **Settings** button at the top of the window
has the same choice, **Remember filters and search**, the window scale, and a way to see the welcome screen
again; `/adv replace on|off` switches the Talents key too.

Every text box has an **x** at its end to clear what you typed.

For troubleshooting only (you won't need these normally): `/adv debug` prints what the addon reads from the
game, and `/adv vanitydump` / `/adv wardrobedump` save the Vanity or Wardrobe data for a bug report (add
`clear` to remove it again, e.g. `/adv wardrobedump clear`).

**Key bindings:** press Esc → **Key Bindings**, scroll to **Advancement Plus**, and set keys to open the window
or the Vanity tab directly.

---

## Good to know

- **It uses the game's own functions.** Learning talents, respeccing, switching specializations, buying and
  delivering all go through the same steps as the default window, including the game's own confirmations.
  The addon doesn't change any game files.
- **Respecs and purchases cost what they cost in the default window**: Runes of Ascension for respecs, Bazaar
  Tokens for Vanity items. You always get the game's confirmation first.
- **The first time you open the Vanity tab** after logging in, the collection may need a few seconds to load
  (it starts loading quietly shortly after you log in). The first time, item details (armor type, tooltip text
  for the search) take a minute or two to arrive from the server. Conquest of Azeroth clears the game's item
  cache at every start, so Advancement Plus keeps those details itself: from the next login on, filters and
  tooltip search work right away. When the server is slow, the window shows how many items are still waiting.
- **Switching specialization slots** casts the slot's spell, so stand still. It doesn't work in combat.
- **In the Wardrobe** you can only apply looks you have collected; the others can be previewed.
- **Not affiliated** with the Conquest of Azeroth team.

## Credits

Fonts: Cinzel and Inter, both under the SIL Open Font License (license files in the `Fonts` folder).
