# 0.80 handoff: the debug menu's Equipment page, Infinite grenades, an upright roll

Owner (2026-11-29): "update and polish the debug functions to accommodate the new and improved inventory system,
allowing the player to summon ALL ATTACHMENTS, specific attachment, specific body part equipment, specific item, also
the Debug will have a new menu that shows all the Equipment in the game and the player can just summon them to their
inventory or instantly dropped to the ground. Also, allow Infinite Grenades. When the player is rolling, do NOT also
roll the camera and just keep it upright as it is so dizzying it's crazy. republish everything".
Work and pictures: work/v81/ (shots/, roll/, suite/, debug_*.log).

## 1. The roll keeps the view upright (scripts/player.gd `_roll_pose`)

- `_roll_pitch` and `_roll_tilt` are always 0 now: no turn over, no lean to a shoulder. Only the eye's height moves:
  from where it was to the crouch eye, down to ROLL_EYE (0.66 m; 0.76 with Head bob Off) over the first 30%, back up
  over the last 30%. The body still tumbles for the squad (squad_pose.gd is unchanged); the gun is stowed as before.
- tests/moves_course.gd: "the view stays upright through the roll" (most 0.006 rad off, the tremor), the same going
  backward (0.007), the eye down to 0.66 m. 48/48.

## 2. The Equipment page (scripts/debug_menu.gd, "0.80: equipment")

- A tenth page between Weapons and Infected (Ctrl+6; Ctrl+0 now reaches the tenth, Stats).
- Status line: bag n / 32, what is worn (and its armour), the weapon in the hands and what is on it, drops waiting.
- Summon: All attachments / All gear to the bag or the ground, Everything to the ground, Wear a full set (a random piece
  per body part at the rarity picked), Full kit on the gun in hand (the first attachment that fits each free mount),
  Strip the gun in hand, Take everything off, Empty the bag, Clear everything.
- Gear rarity: Common / Uncommon / Rare / Legendary / Random (buttons in the rarities' colours).
- A group per body part (Head, Body, Shoulder, Lower body, Feet) and per mount (Optic, Muzzle, Underbarrel, Magazine,
  Stock): its heading with All: bag / All: ground, then a card per item (4 across): the picture (an InteriorItemCell:
  click = bag, right-click = ground), the name, its armour and fixed stats or the weapons it fits, how many are held
  ("2 in the bag · worn · on 1 gun"), and Bag / Drop / Wear (gear) or Fit (attachments; greyed with the reason when
  it does not fit the weapon in the hands). Hovering a card shows the inventory's own item card
  (`InteriorItemTip.fill`) against what is worn in its slot.
- A gear card shows the very piece the next press gives (`_eq_peek` rolls it once and keeps it until it is given or
  the rarity changes); summoned gear keeps its seed (`InteriorItems.make`), so dropping it lays the same piece.
- The ground: only in a squad game (session.drop_item now takes a spot; the host lays it within 4 m of the player).
  `_eq_free_spots`: a half-metre grid round the player out to 3.4 m, front first, then the sides, then behind, each with
  a clear line from knee height (a quarter metre short of walls) and ground under it. Laid EQ_DROPS_PER_FRAME (2) a
  frame (`_eq_tick`), never all in one (the NOW standard). Out of a squad game Drop puts it in the bag and says so.
- The bag full: the rest goes on the ground in a squad game; otherwise the log says how many were left out.
- Everything is in the finder (each item's Bag / Drop / Wear-Fit, each group's All buttons, the rarities).
- Inventory additions (scripts/inventory/inventory.gd): `add_many` (one save, one refit, one `changed` for a batch;
  `debug_fill` uses it), `wear`, `fit`, `empty_bag`, `held_of`. items.gd: `make`, `gear_for`, `attachments_for`,
  `find_id` (an id or a name, whole or its start).

## 3. Infinite grenades (scripts/grenade.gd `infinite`, Weapons page)

- Weapons > "Infinite grenades (a pin pulled takes none away)": `_pull_pin` does not take one away and there is
  always one to pull. Held on by the menu every frame (`_keep_toggles`) and carried over a rewind (carry_out / in).
- Weapons > "Attachments and gear" goes to the Equipment page.

## 4. The command line (this game's own: the inventory and the grenades are each player's)

`item <name|id> [drop|wear|fit] [common|uncommon|rare|legendary]`, `items <all|attachments|gear|<slot>|<mount>> [drop]`,
`bag clear|all`, `nades inf|off|<n>`; Tab completes them (and item ids, groups); `help` adds a line for them.

## 5. Checks

- tests/debug_menu_integration.gd (solo scene): 73/73, 26 new (every card, all attachments, a clicked card is the
  piece it showed and drops as the same piece, a body part's All, the bag filling up, Drop out of a squad game, Wear,
  a full set, Fit / full kit / strip on the Glock, the command line, Tab, the finder, the grenades box, Ctrl+0). The
  player's own bag on this computer is kept and put back.
- tests/debug_equipment.gd (new, squad game; suite row `debug_equipment`): 14/14: laid 2 a frame, all 13 attachments
  on the ground within 2.1 m, none closer than 0.5 m to another, each drawn; a Rare plate carrier on the ground is the
  piece its card showed; the bag's overflow on the ground (3); a piece taken up goes into the bag; Infinite grenades:
  four throws, the count unchanged; off again, a throw takes one. `-- --shots=<dir>` renders the page.
- tests/moves_course.gd 48/48.

## Strings added on screen (debug menu only)

Page "EQUIPMENT"; buttons "All attachments: bag", "All attachments: ground", "All gear: bag", "All gear: ground",
"Everything: ground", "Wear a full set", "Full kit on the gun in hand", "Strip the gun in hand", "Take everything off",
"Empty the bag", "Clear everything", "Random", "All: bag", "All: ground", "Bag", "Drop", "Wear", "Fit",
"Attachments and gear"; check box "Infinite grenades (a pin pulled takes none away)"; kicker "Gear rarity"; group
headings "<Optic|Muzzle|...> attachments"; the note "Click a picture: into the bag. Right-click it: on the ground in
front of you. A gear card shows the very piece the next press gives."; the hover card's hint "Click: into the bag ·
Right-click: on the ground"; the log / notice lines "Debug: ..." the actions answer; tooltips.

## Screenshots sent (this session)

| file | what |
|---|---|
| work/v81/shots/01_equipment_page.jpg | the Equipment page: status, summon buttons, rarity, head gear cards |
| work/v81/shots/03_hover_card.jpg | a card's hover: the inventory's item card against what is worn |
| work/v81/shots/02_equipment_attachments.jpg | the attachment groups (Fit greyed where it does not fit the gun in hand) |
| work/v81/shots/04_attachments_on_the_ground.jpg | All attachments: ground, spread before the player |
