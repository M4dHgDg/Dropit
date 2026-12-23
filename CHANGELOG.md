# Changelog

All notable changes to **Dropit** (WoW Forever 1.60.1 / `Interface: 16001`) are documented in this file.

## [1.6.1] - 2026-12-23
### Fixed
- **Common (White) Miscellaneous Items on AH (`Pricing.lua`):** Tradeable white `Miscellaneous` items with a vendor sell price — such as Darkmoon Faire turn-ins (*Glowing Scorpid Blood*, *Evil Bat Eye*, *Vibrant Plume*, *Soft Bushy Tail*), Clams, Lockboxes, Pets, and custom Forever items — now check Auction House prices under the default `Common (Mats)` mode instead of being forced to Vendor. White equipment (Weapons, Armor, Ammo, Quivers) still go straight to Vendor.

---

## [1.6.0] - 2026-12-22
### Added
- **Vendor Quick-Sell Side Panel (`MerchantPanel.lua`):**
  - Automatically docks beside the Shop (`MerchantFrame`) whenever you have unlocked `VENDOR`-flagged items in your bags — no more hunting through bags!
  - **Row-by-Row List (Descending by Rarity):** Displays items sorted Epic → Rare → Uncommon → Common → Poor with both **Vendor (`V:`)** and **Auction House (`AH:`)** stack prices side-by-side on every row, and renders each item icon with your exact configured Vendor highlight style and orbiting animation!
  - **Safe `Select None` Default + Left-Click Checkboxes:** Opens with `0` items selected by default. **Left-Click** any row (or its top-left checkbox) to select/unselect items for **`Sell All Selected`**, **Right-Click** to sell a single stack immediately, or use the quick **`Select All` / `Grey` / `None`** buttons.
  - **6 Persistent Quick-Exclude Filters:** Built-in 2-row filter strip for **`No Cloth`**, **`No Reagents`**, **`No Ammo`**, **`No Food/Pots`**, **`No Mats`**, and **`No Green+`** (locked items are always excluded automatically).
  - **Native Vendor Cursor & Safe Selling:** Hovering shows Blizzard's native gold coin-bag sell cursor (`ShowContainerSellCursor`) + full tooltip + bag highlight; **`Sell All Selected`** sells checked items in safe 12-item batches with 2-click confirmation whenever Uncommon+ items are selected.
  - Toggleable under **Settings → Sell & AH** (`Show Vendor quick-sell panel beside Shops`) or `/dropit vendorpanel`.
- **Single-Hand `Alt + Left-Click` Item Locking:** You can now lock/unlock items with either **`Alt + Left-Click`** (outside the Auction House, so it never conflicts with Auctionator/TSM posting) or **`Ctrl + Shift + Left-Click`** anywhere.
- **Class-Smart Consumable & Fishing Lure Filtering:**
  - Disposable fishing lures (*Nightcrawlers*, *Shiny Bauble*, *Bright Baubles*, *Aquadynamic Fish Attractor*, *Flesh Eating Worm*) are now sellable and droppable (Fishing Poles & fishing gear stay protected).
  - Non-mana classes (**Rogue** & **Warrior**) no longer protect **Mana Potions** and pure **mana drinks/water** — they cleanly flag for Vendor/AH and can be dropped or quick-sold!

### Fixed
- **Protected Item Tooltip Wording (`BagOverlay.lua`):** Protected non-quest items with an old grey/completed quest link now display their actual protection status (`Protected (...)`) instead of a misleading `Has a use` label.

---

## [1.5.0] - 2026-12-22
### Added
- **Floating Quick-Drop HUD Button (`QuickDrop.lua`):**
  - Automatically appears as a compact, draggable `40x40` item icon on your screen whenever general bag space drops below your threshold (hidden automatically when bag space is fine or while at a Shop/Auction House).
  - Displays the cheapest droppable stack's icon, stack count, and live free-slot counter badge, with a full hover tooltip showing free slots, item name, stack value, and source (or leftover quest status).
  - **2-Click Safe Delete:** First left-click arms confirmation (`DEL?` red overlay for 4 seconds); second left-click deletes the stack directly without opening your bags and prints confirmation in chat.
  - **Quick Controls:** Right-click cycles to the next cheapest item (`#2`, `#3`, ...); `Ctrl + Shift + Left-Click` locks the item; drag freely anywhere on screen (position saved).
  - **Settings & Slash Commands:** Added `Floating Quick-Drop button on low bag space` checkbox and `Move / Preview` repositioning toggle under **Settings → Drop & Loot**, plus `/dropit quickdrop [move|reset]`.

- **AH Price Source Priority (`TSM First` by default):** Dropit now checks **TradeSkillMaster (TSM)** first (`dbminbuyout` → `dbmarket` → `dbrecent` → `dbregionmarketavg`) when installed so players running the TSM Desktop App automatically get fresh background prices, while seamlessly falling back to **Auctionator** → **Dropit AH Cache** for everyone else. Toggleable under **Settings → General & Data** (`TSM First (Auto)` vs `Auctionator First`).

### Fixed
- **Tradeable Completed Quest Item & Trade Good Drop Sorting (`Scanner.lua`, `QuestIntel.lua`):** Normal Trade Goods/Gems used in old quests (like *Jade* worth `8s+`) are no longer flagged as "safe to drop" quest leftovers, and tradeable completed quest items with real gold value (such as *Green Hills of Stranglethorn* pages worth `3s+` on the AH) are no longer forced to the #1 drop slot ahead of cheaper vendor trash (like `49c` *Fish Oil*) — only genuinely worthless `0c` leftover quest items get #1 drop priority.

---

## [1.4.3] - 2026-12-18
### Added
- **Item Rarity Indicator Styles (`Settings` → `Appearance`):** Added 4 selectable ways to preserve item rarity visibility while AH / Vendor highlighting is active, with live Green / Epic AH previews inside Settings:
  - **Top Fade** *(new default)* — Smoothly fades the AH / Vendor color from 100% along the top edge down both sides (50% at midpoint → 0% at bottom), while the inside gently fades upward from a boosted **50%** rarity veil at the bottom to clear at the top so item rarity reads effortlessly in AH / Vendor views.
  - **Outer Rarity** — Keeps the item's native rarity color on the outer frame (`Uncommon+`) while showing AH / Vendor as the inner tint and orbit.
  - **Tag Only (AH/V)** — Leaves the entire item icon and original Blizzard rarity border untouched, showing only a crisp `AH` or `V` badge in the top-left corner.
  - **Off** — Classic full-frame solid AH / Vendor border & tint.
- **New Sell Color Choices:** Added **Yellow** and **Dark Orange** swatches to the AH & Vendor color pickers.

### Changed
- **Refreshed Default Visuals (No Rarity Color Clash):** Updated default AH color to **Cyan** and Vendor color to **Yellow**, default highlight style to **Tint + Border** at **15% base opacity** (automatically boosting the **Top Fade** bottom rarity veil to **50%** in AH / Vendor views), and default rarity indicator to **Top Fade** so sell recommendations never clash with Uncommon (Green) or Rare (Blue) item borders.

### Fixed
- **White Consumables on AH (`COMMON_MATS`):** Common (white) Alchemy potions, elixirs, flasks, and buff food (like *Elixir of the Mongoose* or *Flask of the Titans*) now check AH prices under the default `Common (Mats)` mode — profitable ones highlight as **AH**, while cheap/unprofitable consumables stay unflagged (never sent to Vendor).
- **Tradeable Turn-in / Repeatable Quest Items (e.g., Darkmoon Faire *Vibrant Plume*):** Unbound quest-flagged items that are NOT actively needed in your Quest Log are now properly evaluated and highlighted for **AH** (if profitable) or **Vendor** (if not), instead of being skipped as unsellable quest items. Soulbound and active quest items remain 100% protected.
- **Consistent Merchant / Buyback & Mini-Settings Sync:** Merchant Buy-Flip and Buyback slots now pass item quality so they match your chosen rarity indicator style, and toggling options in the compact `/dropit` Settings tab stays fully synced with the main Blizzard Settings panel and Auctionator Selling tab.

---

## [1.4.2] - 2026-12-18
### Added
- **Skip Consumables for Vendor (`skipVendorConsumables`):** Potions, food, drinks, elixirs, flasks, and scrolls (`Consumable` class) are no longer flagged as Vendor items in bags, Shops, or Auctionator Selling (toggleable under **Settings → Sell & AH**).

---

## [1.4.1] - 2026-12-18
### Added
- **Minimum Auction House Quality Selector (`Settings` → `Sell & AH` & `/dropit ahquality`):** Choose which item rarities Dropit evaluates for AH recommendations:
  - `Poor+` — Check AH for all tradeable items, including grey junk.
  - `Common+` — Grey items always go to Vendor; all white and higher items check AH.
  - `Common (Mats)` *(new default)* — Grey items and white gear/consumables go straight to Vendor; white Trade Goods, Recipes, Bags & Reagents still check AH.
  - `Uncommon+` — All grey and white items go straight to Vendor; only Green+ check AH.
- **Redesigned Structured Settings UI (`Settings.lua`):** Rebuilt the Settings panel into 4 clean, spacious tabs (**Drop & Loot**, **Sell & AH**, **Appearance**, **General & Data**) with card-based sections, clear descriptions, and zero cramped rows.
- **Low Bag Space Loot Alert:** Displays a clear on-screen (`UIErrorsFrame`) and chat alert when looting with fewer general free bag slots than your threshold (e.g., `Low bag space! Only 3 free slots remaining.`), with anti-spam protection, a Settings toggle (`Alert on low bag space while looting`), and `/dropit alert`.
- **Bank Item Tooltips:** Dropit now displays full Vendor/AH recommendations, stack values, AH expiration counts, and **Quest Intelligence** (completed, active, or abandoned grey quest status) when hovering items inside your **Bank** (main bank slots, bank bags, modern bank tabs, and addon bank UIs).

### Fixed
- **Custom Forever Delivery Quest Matching (`QuestIntel.lua`):** Quest items referenced inside text/delivery objectives (such as *"Bring Tazzik's Sweaty Shirt to Friz Frazzlespark in Powderfuse Port."* for *[40] Consolation Prize*) are now automatically linked to their active quest in your Quest Log and remembered via `learnedQuests`, even when not present in QuestieDB.

---

## [1.4.0] - 2026-12-16
### Added
- **AH Expired Auction Tracking (`MailTracker.lua`):**
  - Automatically tracks non-stackable items (weapons, armor, etc.) looted back from expired Auction House mails (`Auction expired:` — works with single click, Shift-click, Blizzard Open All, Postal, TSM, and Mailworthy without double-counting).
  - Tracks random-enchant variants separately (`itemID + item name`, e.g., *of the Eagle* vs. *of the Bear*) per character.
  - **Auto-Vendor Switch (default `2x`):** Once a non-stackable item of **Uncommon (Green) quality or lower** expires on the AH `2` times (configurable in Settings: `Off`, `1x`, `2x`, `3x`, `5x` or `/dropit expired <N>`), Dropit automatically marks it for **Vendor** across your bags, Shops, Auction House, and Auctionator Selling tab so you stop losing AH deposits.
  - **Rare / Epic Protection:** Rare (Blue) and Epic (Purple) items are **never** auto-switched to Vendor — Dropit still displays their expiration count in the tooltip (`AH Expired: 2x (Rare+ kept on AH)`) while keeping them marked for the AH.
  - **Stackable Exclusion:** Stackable trade goods / consumables (`maxStack > 1`, e.g., Cloth, Ore, Herbs) are completely ignored by expired tracking.
  - **Tooltip Indicator:** Displays exact expiration status directly in item tooltips (`AH Expired: 1x (Vendor at 2x)`, `2x (switched to Vendor)`, or `2x (Rare+ kept on AH)`).
  - **Auto-Reset on Sale:** Looting gold from an `Auction successful:` mail automatically clears the expired count for that item.
  - **Settings & Slash Commands:** Added `Switch to Vendor after AH expires (non-stackable <= Uncommon)` presets (`Off` / `1x` / `2x` / `3x` / `5x`), `Clear Expired (N)` button in Settings, and `/dropit expired <0-10>` / `/dropit resetexpired` slash commands.

---

## [1.3.5] - 2026-12-15
### Added
- **Minimap Orbit Toggle Setting:** Added `Animate red orbit on Minimap button` in Settings (`Esc -> Options -> AddOns -> Dropit`) so players who prefer a clean static Minimap icon can disable the orbiting red sparks at 0% CPU.

### Fixed
- **Leatrix Plus / LibDBIcon-1.0 Minimap Compatibility:** `MinimapButton.lua` now registers via standard `LibDataBroker-1.1` + `LibDBIcon-1.0` whenever available (fixing Leatrix Plus replacing custom Minimap buttons with a blank `LeaPlusCustomIcon` placeholder), while attaching Dropit's animated circular red comet orbit directly onto the `LibDBIcon10_Dropit` button — with a clean standalone fallback when LibDBIcon is absent.

---

## [1.3.4] - 2026-12-15
### Fixed
- **Animated Circular Red Orbit Minimap Button:** Replaced the external TGA + alpha-mask Minimap icon (which rendered solid white on WoW Forever 1.60.1) with a native built-in backpack icon over a dark crimson circle surrounded by two glowing animated red comet sparks orbiting clockwise around the circular button rim — matching Dropit's signature drop highlight with zero external texture dependencies.

---

## [1.3.3] - 2026-12-15
### Added
- **Custom Dropit Icon (`Media/Icon.tga`):** Bundled the custom 128x128 Dropit artwork for both the Minimap button and WoW's AddOn List (`IconTexture`).

### Fixed
- **Blank Minimap Button Icon:** Fixed the Minimap button appearing blank on WoW Forever 1.60.1 (12.0 engine) by replacing the incompatible `Texture:SetMask` call with Blizzard's proper `CreateMaskTexture` + `AddMaskTexture` circular mask API.

---

## [1.3.2] - 2026-12-15
### Added
- **Uncommon+ Unpriced Loot Protection (`LootSwap`):** When incoming loot is **Uncommon (Green) or better** with **no AH price data** (or **Rare/Epic+**) and its vendor value is lower than your cheapest bag item, Dropit now warns you that it may be worth more on the AH instead of calling it a loss, and requires a 2-click **`Leave Behind -> Confirm Leave?`** confirmation before abandoning it.

### Changed
- **Safer "Not Worth It" Default (`LootSwap`):** On a confirmed gold loss (`Not worth it`), the primary button is now **`Skip Loot (Keep Bag)`** so fast clicks protect your higher-value bag item instead of dropping it, while **`Drop Anyway`** moves to a 2-click confirmed secondary button.

### Fixed
- **Combat Bag Actions Allowed:** Removed the unnecessary combat lockdown block in `LootSwap` and `/dropit` drop actions so you can combine stacks, move items to specialty bags, and drop & loot items even while in combat.
- **Specialty / Profession Bag Matching in Slot 5 (e.g., Mining Bag):** Fixed `FindSpaceSavers` and `CanItemFitWithoutFreeGeneralSlot` assuming any bag equipped in slot 5 (`ReagentBag`) accepts all crafting reagents. Profession bags with a specific `bagFamily` (such as Mining Bags, Herb Bags, Enchanting Bags, etc.) now strictly check `GetItemFamily` bitmask overlap so Dropit never tries to move Cloth into a Mining Bag.
- **Verified Move/Combine Feedback:** `LootSwap` now verifies that the source bag slot actually emptied or decreased before reporting a successful move/combine and looting. If the server rejects a transfer, Dropit reports the failure cleanly and skips that move instead of falsely claiming a slot was freed.

---

## [1.3.1] - 2026-12-14
### Added
- **CurseForge & GitHub Releases Packaging:** Added official CurseForge metadata (`X-Curse-Project-ID`, `Category`, `IconTexture`), `.pkgmeta`, and automated GitHub Actions packaging so each release publishes a ready-to-extract `.zip` archive to both CurseForge and GitHub Releases.

---

## [1.3.0] - 2026-12-13
### Added
- **Auctionator Selling Tab Integration:** Dropit now highlights items directly inside Auctionator's **Selling** tab (`AuctionatorSellingFrame.BagListing.View.ScrollBox`) — Blue AH tint with animated orbit for AH-worthy items, Green static tint for Vendor items, and bottom-left gold padlocks for locked items — completely taint-free without modifying Auctionator.
- **Auctionator Selling Tooltips:** Hovering items inside Auctionator's Selling tab now also displays Dropit's Vendor / AH recommendation lines.
- **Poor (Grey) Item AH Pricing Option:** Added `Include Poor (grey) items in AH pricing` (enabled by default, configurable in Settings) so Poor items with profitable Auction House prices are evaluated and displayed instead of being skipped.

### Changed
- **Reagent Bag Split Behavior:** Re-enabled the **Reagent Bag (Bag 5)** for Sell Helper overlays, Auctionator Selling tab, tooltips, and item locking, while keeping **Drop Helper, Drop List, Loot Swap, and general free-slot counting strictly restricted to general bags** so Dropit never suggests dropping a Reagent Bag item that wouldn't free a general bag slot.
- **Idle Animation Optimization:** Orbit and Pulse animations now check `IsVisible()` instead of only `IsShown()`, dropping to 0% CPU whenever parent bag or Auction House frames are hidden.

---

## [1.2.0] - 2026-12-13
### Added
- **Smart Quest Intelligence (`QuestIntel.lua`):** Integrates asynchronously with `QuestieDB` (`LibQuestieDB` v2) and live `C_QuestLog` scanning to detect leftover completed quest items and abandoned grey quest items (ranking them #1 to drop at 0 value), protect active quest items, and display quest status in tooltips.
- **Full-Bag Loot Swap Card (`LootSwap.lua`):** Appears beside `LootFrame` only when bags are completely full and incoming loot won't fit:
  - Prioritizes **zero-loss space savers** first (`COMBINE` partial stacks and `MOVE` crafting reagents / specialty items to Reagent or Specialty bags).
  - Shows side-by-side **DROP vs. LOOT** stack value comparisons (`Worth making room (+X)`, `Even trade`, `Not worth it (-X loss)`, `Quest Item`) with 2-click safety confirmation for valuable items and `Next Bag Item` cycling.
- **WoW Forever 1.60.1 Stability & Tool IDs:** Added `issecretvalue` (`Dropit.IsSecret`) combat/instance safety guards and WoW Forever profession tool IDs (`6206`, `12384`, `13503`, `259229`, `269716`, `285280`, `285281`).

### Changed
- **Lock Shortcut:** Changed item lock/unlock shortcut from `Ctrl + Left-Click` to **`Ctrl + Shift + Left-Click`** so plain `Ctrl + Left-Click` remains free for the Dressing Room and `Shift + Left-Click` remains free for stack splitting and chat links.

---

## [1.1.0] - 2026-12-13
### Added
- **Blizzard Native Settings Panel (`Settings.lua`):** Full configuration panel under `Esc -> Options -> AddOns -> Dropit` with free-slot threshold slider & presets (`5`, `10`, `20`, `40`, `Always`), live animated Drop Theme preview, AH & Vendor color swatches, opacity slider, and quick unlock/clear actions.
- **Draggable Minimap Button (`MinimapButton.lua`):** Left-Click opens Settings, Right-Click toggles `/dropit` list window, `Shift + Left-Click` toggles Sell Helper.
- **Selectable Animated Drop Themes:** Soft Red, Blue Orbit, Red Orbit, Gold Orbit, Blue Pulse, and Red Pulse.
- **Context Animated Orbit:** Automatically orbits Vendor items while a Shop is open and AH items while the Auction House is open (using your configured colors).
- **Minimum AH Copper Profit Filter:** Configurable Gold / Silver / Copper minimum total stack profit (default `20c`) alongside percentage margin (`+10%`) to avoid listing tiny-margin items on the AH.
- **Expanded Item Protections:** Protects gathering/profession tools, Rogue poisons & powders, class-specific spell reagents (Priest, Shaman, Mage, Druid, Paladin, Warlock, Hunter ammo), First Aid bandages & anti-venom, and Engineering bombs/explosives (including *Goblin Fishing Pole* without false-matching non-explosives).

### Changed
- **Default Colors & Visibility:** Swapped defaults to **Blue = AH** and **Green = Vendor**, changed default highlight style to **Tint + Border (`BOTH`)** at 35% configurable opacity, and localized the entire addon UI, tooltips, settings, and documentation to English.
- **Bag Button Layering:** Dynamically raises the in-bag `AH / V` button above `ContainerFrameCombinedBags.NineSlice` (`FrameLevel 500`) and `CloseButton` so it stays reliably visible.

---

## [1.0.0] - 2026-12-13
### Added
- Initial release for **World of Warcraft: Forever 1.60.1** (`Interface: 16001`).
- Silent in-bag cheapest-stack Drop Helper (evaluates full stack value `unit value * stack count`, never auto-opens popups).
- In-bag `AH / V` Sell Helper toggle with Auctionator, TradeSkillMaster, and passive `C_AuctionHouse` cache pricing.
- Shop & Buyback window overlays (highlighting profitable vendor-to-AH flips) and Baganator corner widget support.
- Manual `/dropit` overview window and item tooltip price breakdown.
