# Dropit (WoW Forever 1.60.1)

Smart bag-space drop helper, Ctrl+Shift+Click item locker, full-bag Loot Swap card, and AH/Vendor sell colorizer built for **World of Warcraft: Forever 1.60.1** (`Interface: 16001`).

## Features

### 1. Low Bag Space Drop Highlight + Animated Themes + Quest Intelligence
- **Never opens popups automatically while questing** — highlights the cheapest item stack directly inside your general bags (**Reagent Bag & specialty bags are strictly excluded from drop suggestions**, so dropping an item always frees a real general bag slot).
- Activates whenever general bag free slots drop below your configured threshold (**default `< 5`**, configurable from `1` to `100` / *Always*, e.g. `20` free slots), with an optional **Low Bag Space Loot Alert** (on-screen & chat, toggleable via Settings or `/dropit alert`).
- Always evaluates **total stack value** (`unit value × stack count`), factoring in Auction House prices for tradeable items.
- Automatically protects active Quest items, Soul Shards, Hearthstone, Keys, First Aid (bandages & anti-venom), Consumables (potions, food, drink, scrolls — never flagged for Vendor), Engineering bombs/explosives, classic & Forever profession tools, and class spell reagents.
- **Smart Quest Item Intelligence (`QuestieDB` + Live Quest Log + Bank Tooltips):**
  - Automatically detects **leftover items from completed quests** (e.g., *Quest completed: A Taste of the Sea*) and **abandoned grey quests** not in your log, ranking them **#1 to drop** (0 value) before any item worth gold!
  - Protects **active quest items** in your log (including custom WoW Forever delivery quests) and shows clean quest status & price lines in both **Bag** and **Bank** item tooltips.
- **Selectable Drop Themes** (with live animated preview in Settings):
  - *Soft Red Highlight*
  - *Blue Orbit (Animated)* — glowing blue sparks orbiting the item perimeter
  - *Red Orbit (Animated)*
  - *Gold Orbit (Animated)*
  - *Blue Pulse (Animated)*
  - *Red Pulse (Animated)*

### 2. Floating Quick-Drop HUD Button & Full-Bag Loot Swap Card
- **Floating Quick-Drop Icon Button:** When general bag space drops below your threshold (and you're not at a Shop/AH), a compact draggable icon appears showing the cheapest stack to drop (with stack count & free slots badge):
  - **Left-Click twice** (4s red `DEL?` safety confirmation) to delete it instantly without even opening your bags.
  - **Right-Click** to cycle to the next cheapest item; **`Ctrl + Shift + Left-Click`** to lock it; **Drag** to move anywhere (use **Settings → Drop & Loot → `Move / Preview`** or `/dropit quickdrop move` to position it anytime).
- **Full-Bag Loot Swap Card:** When your bags are **completely full** while looting and an item won't fit, a compact **Loot Swap** card appears right beside the loot window (configurable in Settings or `/dropit lootswap`):
  - **Zero-Loss First:** Automatically detects if you can free a slot with **zero items lost** — by **combining partial stacks** (`x4 + x7 -> x11`) or **moving a crafting reagent / specialty item** into an empty slot in your Reagent Bag or specialty bag (`Combine & Loot` / `Move & Loot`).
  - **Value Comparison:** Otherwise compares the incoming loot stack against your cheapest bag stack (using full stack Vendor/AH value) and tells you clearly whether it's **`Worth making room (+12s)`**, **`Even trade`**, or **`Not worth it (-4s loss)`**, with safe confirmation for valuable items and a **`Next Bag Item`** button to cycle options.

### 3. Item Locking (`Ctrl + Shift + Left-Click`)
- **`Ctrl + Shift + Left-Click`** any bag item to lock or unlock it (keeps plain `Ctrl + Left-Click` free for Dressing Room preview and `Shift + Left-Click` for stack splitting/chat links).
- Displays a **small gold padlock** in the bottom-left corner of the slot.
- Locked items are excluded from both drop highlights and AH/Vendor sell highlights, and locks persist per character across bag sorts and reloads.

### 4. Vendor Quick-Sell Side Panel, Auto Shop/AH Mode & Context Orbit
- **Vendor Quick-Sell Side Panel:** Opening any Shop/Vendor automatically docks a compact item grid beside the shop showing **only** your unlocked `Vendor`-flagged items (with total value). Click any icon to sell immediately, `Ctrl + Shift + Click` to lock it, or use **`Sell All`** (safe batching + 2-click safety confirmation when Uncommon+ items are included). Toggleable in Settings or `/dropit vendorpanel`.
- Opening **any Shop/Vendor** or the **Auction House** (including **Auctionator's Selling tab**) automatically highlights sellable, unlocked items across your main bags **and Reagent Bag** — and in shops, also highlights profitable vendor items worth flipping on the Auction House (plus Buyback items).
- **Context Animated Orbit** (configurable in Settings, ON by default):
  - At a **Shop/Vendor**: all **Vendor-recommended** items in your bags get an animated orbiting glow in your configured Vendor color!
  - At the **Auction House**: all **AH-recommended** items in your bags get an animated orbiting glow in your configured AH color!
- Toggle anytime outside shops using the **`AH / V`** button next to your bag's close button (or `/dropit sell`):
  - **Cyan** *(configurable)*: Sell on the **Auction House** (net AH price beats vendor by at least **+10%** AND at least your **minimum copper/silver profit**, default **20c**).
  - **Yellow** *(configurable)*: Sell to a **Vendor** (Soulbound, below Min AH Quality, expired on AH, or AH doesn't beat both thresholds).
  - **Uncolored**: Unsellable, consumables (potions/food/drink), protected, or locked items.
- **Item Rarity Indicator Styles** (*Settings → Appearance*):
  - **Top Fade** *(default)*: AH / Vendor color fades from top down both sides while a boosted **50%** bottom-up rarity veil preserves the item's native rarity color below.
  - **Outer Rarity**, **Tag Only (AH/V)**, or **Off** — all selectable with live previews.
- **Minimum AH Quality Selector** (*Settings → Sell & AH* or `/dropit ahquality`): Choose between `Poor+`, `Common+`, `Common (Mats)` *(default — grey & white gear go to Vendor while white Trade Goods/Recipes/Bags/Reagents check AH)*, or `Uncommon+`.
- **AH Expired Auction Auto-Vendor Tracking:** Automatically tracks non-stackable items returned from expired AH mails per character and switches `<= Uncommon` items to Vendor after `2x` expirations (configurable; Rare/Epic items stay protected on AH).
- Configurable **AH & Vendor Colors**, **Min Profit (Gold/Silver/Copper)**, **Tint Opacity** (`10%–75%`, default `15%`), and **Highlight Style** (*Tint + Border*, *Tint Only*, *Border Only*), plus optional `AH` / `V` corner tags.
- **AH Price Sources:** Auctionator API v1 → TradeSkillMaster (TSM) → Built-in passive Dropit AH Cache.

### 5. Minimap Button & Structured 4-Tab Settings Page
- Draggable **Minimap button** (`LibDBIcon-1.0` compatible) with optional animated red comet orbit:
  - **Left-Click**: Open structured 4-tab Settings (`Drop & Loot`, `Sell & AH`, `Appearance`, `General & Data`)
  - **Right-Click**: Toggle Dropit list window (`/dropit`)
  - **Shift + Left-Click**: Toggle bag `AH / V` highlight ON/OFF
  - **Drag**: Reposition around the Minimap

## Installation (WoW Forever 1.60.1)

Copy the `Dropit` files into your WoW Forever AddOns directory:

```text
World of Warcraft\_forever_\Interface\AddOns\Dropit\
```

Make sure `Dropit.toc` is directly inside `...\AddOns\Dropit\Dropit.toc`.

## Slash Commands

| Command | Description |
|---|---|
| `/dropit` or `/di` | Toggle list & quick-settings window |
| `/dropit settings` | Open Blizzard Settings page (`Esc → Options → AddOns → Dropit`) |
| `/dropit sell` | Toggle bag sell highlight ON/OFF |
| `/dropit limit <1-150>` | Set free-slot trigger threshold (default: `5`) |
| `/dropit theme` | Cycle drop highlight theme |
| `/dropit count <1-5>` | Set how many cheapest items to highlight (default: `1`) |
| `/dropit ah <%>` | Set minimum AH profit margin over vendor % (default: `10`) |
| `/dropit ahquality <mode>` | Set Min AH quality (`poor`, `common`, `mats`, `uncommon`; default: `mats`) |
| `/dropit minprofit <val>` | Set minimum AH profit in copper or `g/s/c` (e.g. `20`, `2s50c`; default: `20c`) |
| `/dropit alert` | Toggle low bag space loot alert (on-screen & chat) |
| `/dropit quickdrop [move\|reset]` | Toggle or reposition the floating Quick-Drop button |
| `/dropit vendorpanel` | Toggle the Vendor quick-sell panel beside Shop windows |
| `/dropit lootswap` | Toggle full-bag Loot Swap card & zero-loss combine/move helper |
| `/dropit contextorbit` | Toggle animated orbit in Shop (Vendor) & Auction House (AH) |
| `/dropit ahcut` | Toggle 5% AH fee deduction |
| `/dropit alpha <10-75>` | Set tint opacity % (default: `15`) |
| `/dropit style` | Cycle style (*Tint + Border* / *Tint Only* / *Border Only*) |
| `/dropit expired <0-10>` | Switch non-stackable `<= Uncommon` to Vendor after N AH expires (default: `2`) |
| `/dropit resetexpired` | Clear AH expired history for this character |
| `/dropit minimap` | Toggle Minimap button visibility |
| `/dropit resetlock` | Unlock all `Ctrl+Shift+Click` locked items |
| `/dropit resetignore` | Clear protected drop list |
| `/dropit resetpos` | Reset window position |
