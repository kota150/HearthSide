# HearthSide

<img src="docs/logo/hearthside-icon.png" width="160" alt="Hooded travellers around a campfire">

All your characters in one window, a campfire where they gather, and mail to any of them in a few clicks. For **WoW Forever**.

<img src="docs/screenshots/alts.png" width="600" alt="The Alts tab: four characters in an inn above a list of their levels, professions and gold">

An addon only sees the character you're playing, so **log in to each character once**, and open its bank and its profession windows once. HearthSide remembers the rest.

## Your characters
Click the minimap button, or type `/hs`.

- **Alts**: level, item level, professions, gold and how old the bank information is. Click a character for its gear, bags, bank and crafts. Right-click to hide or forget it.
- **Inventory**: everything everyone has. Search by name, pick a character, or look only in bags or banks. Item tooltips everywhere say who has how many.
- **Gear**: what a character is wearing, around a big picture of it. Empty slots are outlined in red.
- **To-do notes**: write one on a character's page and it appears when you log in to that character, until you tick it off.
- **Expiring mail**: a warning at login when another character's mail has less than three days left.

<img src="docs/screenshots/inventory.png" width="600" alt="The Inventory tab: every item on every character, with a search box">

## Today
Who should you play next? The **Today** tab (`/hs today`) puts the character that needs you most at the top and says why: mail about to expire, a cooldown that's ready, a to-do note, full bags, a raid that has reset or a full rested bar. **Coming up** lists everything with a time limit.

<img src="docs/screenshots/today.png" width="600" alt="The Today tab: characters sorted by who needs you, and a list of what's coming up">

Click a character and open its **Progress** tab for its cooldowns, lockouts, time played, keys and attunements, reputations and auctions. The game only shares these at certain moments: open a profession's window after using a cooldown, type `/played` once on each character, and look at your own auctions at the auction house. Keys and attunements follow the classic game's quests and items.

**Gold over time**: click the total on the Alts tab (`/hs gold`) for the last 30 days.

<img src="docs/screenshots/gold.png" width="600" alt="The gold page: a bar for each of the last 30 days">

## The Gathering
Your characters around a fire, across the top of the Alts tab. For a small window with just the scene, right-click the minimap button, type `/hs camp`, or set a key.

Signs show who needs you: **asleep** is fully rested, an **envelope** is mail waiting (**red**: it expires soon), a **hammer** is a profession cooldown that's ready, a **bag** is nearly full bags. Hover for the details.

| Spot | Unlocks when you have |
| --- | --- |
| Roadside campfire | always |
| Inn common room | 1 character at level 20 |
| Capital city square | 2 characters at level 40 |
| Harbor dock | 3 characters at level 50 |
| Festival grounds | 5 characters at level 60 |

The newest spot is used unless you pick one in Settings. Spots stay unlocked for good.

Everyone is a little character with the look of its race and class, wandering about the scene. Point at one and it stops for you. Every race and class has its own painted artwork.

Settings has two other choices: **3D models** (stand-ins of the same race and gender, because the game can't draw a character that's logged out) or **just a list**. With 3D models on, the Gear page shows your real character too.

<img src="docs/screenshots/settings.png" width="600" alt="The Settings tab">

## Quick mail
At a mailbox the Gathering opens beside the mail window (or click the **Alts** tab on it):

1. Click a character, or drop an item on one.
2. Click items in your bags. Shift-click for part of a stack.
3. **Fill** puts it all in the letter. Check it.
4. **Send**. More than 12 items? Press Fill again for the next letter.

Nothing is sent until you press Send. Only characters of the same faction and ruleset are offered, because the others can't get your mail.

**Who needs this?** Point at an item in the grid and a sign appears over everyone who could use it: a crafter with recipes for it, someone who can learn it, or someone wearing gear with a lower item level. Right-click the item to pick one of them. It's a hint, not advice: item level doesn't know about stats.

**Clean sweep** gathers scattered materials. The page behind the button on the Inventory tab shows what's spread over several characters and who should collect it: whoever crafts with it, or whoever has the most. At a mailbox, click a character and press **Clean sweep** to select what belongs with it.

<img src="docs/screenshots/sweep.png" width="600" alt="The Clean sweep page: scattered materials and who should collect them">

### Mail rules
Say once where things go, on the **Mail rules** page (`/hs rules`, or the button on the Inventory tab):

- **Where things go**: pick a character for cloth, herbs, leather and so on. For a single item, right-click it in the Inventory and choose **Always mail to**.
- **Keep stocked**: right-click an item, choose **Keep stocked on** and set how many that character should have.

At a mailbox, press **Mail rules**, then Fill and Send, and repeat until it says there's nothing left. Shortages are topped up first and the rest follows the rules. It never picks what your own crafts need, and it only knows what a character had when you last played it.

<img src="docs/screenshots/rules.png" width="600" alt="The Mail rules page: where each kind of material goes, and what to keep stocked">

## To Craft: farm on one character for another
<img src="docs/screenshots/to-craft.png" width="600" alt="The To Craft tab: what to make on the left, and the materials to buy, make and farm on the right">

1. Open each crafter's profession windows once, so HearthSide knows their recipes and materials.
2. Click a character, open its **Crafts** tab and add what you want made.
3. `/hs craft` (the **To Craft** tab) adds up the materials: what to **farm**, what to **buy** from a vendor, what to **make first**, and what you already have on any character.

Tick **Show the farming list on screen** to keep the farming part in view while you're out. Hovering an item also says if it's on the list and how many you have. Crafting something takes it off the list.

At a mailbox, click the crafter and press **To Craft items**: it picks out everything in your bags that character needs, splitting stacks to the right amount and keeping back what you need for your own crafts. Then Fill and Send as usual.

**Break down into raw materials** turns "30 Bolts of Linen" into "60 Linen Cloth" when one of your characters can make the bolts. Only characters who can mail each other are counted together.

**What can we make?** (`/hs make`, or the button on the To Craft tab) searches every recipe your characters know, with who knows it and whether you have the materials.

<img src="docs/screenshots/makers.png" width="600" alt="What can we make: a searchable list of recipes and who knows them">

## Recipe tooltips
Hover a pattern, plan, recipe, formula or schematic to see who knows it, who can learn it and who needs more skill. "Not scanned" means that character hasn't opened that profession's window yet.

## Commands
`/hs` · `/hs today` · `/hs camp` · `/hs craft` · `/hs rules` · `/hs make` · `/hs gold` · `/hs search linen` · `/hs forget Full Name` · `/hs debug`

Works beside GuildHold: only one of the two mail panels shows at a time, and the Alts tab switches between them.

## For developers
```
python3 -m venv .venv && .venv/bin/pip install lupa pillow
.venv/bin/python tests/run_tests.py                 # plays the addon in a simulated client
.venv/bin/python tests/render.py OUTDIR CACHE       # draws every window (see the top of the file for CACHE)
python3 tools/check_api.py wow-ui-source/Interface/AddOns   # needs luajit; checks every game function used exists
python3 tools/make_figures.py                      # redraws the little characters
python3 tools/make_sheets.py                       # turns the painted sheets in Art/*.png into game textures
python3 tools/make_data.py BUILD CACHE              # rebuilds RecipeData.lua and StandIns.lua for a new game build
```
Painted characters: add `Art/fantasy-adventurers-<race>-<male|female>.png` (3 x 3 on a transparent background, facing right, in the class order listed in `tools/make_sheets.py`) and run `make_sheets.py`.

Gathering spots are a table at the top of `Gathering.lua`.

## Releasing
Pushing a version tag builds the ZIP, makes a GitHub release and uploads to CurseForge:
```
git tag v0.2.0 && git push origin v0.2.0    # add -beta1 to the tag to mark it as a beta there
```
The CurseForge upload uses `## X-Curse-Project-ID` in `HearthSide.toc` and needs a `CF_API_KEY` secret on this repo. Without the secret you still get the GitHub release.

## License
Copyright (c) 2026 Kota150. All rights reserved. You may download and use HearthSide, but not modify, re-upload or redistribute it without permission. See [LICENSE](LICENSE).
