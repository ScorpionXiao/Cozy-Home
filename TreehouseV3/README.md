# Treehouse v3 (from Shannon)

The current version of the treehouse game design, for merging into the Xcode app. Nothing here is part of the
Xcode project yet: this folder sits outside `CozyHouse/`, so Xcode's synced folders don't pick it up.

## What's here

| | |
|---|---|
| `class-demo-v3.html` | The playable v3 treehouse. Double-click to open it in a browser (it works offline: every picture is inside the file). Best at phone size, 375 × 812. |
| `Assets.xcassets/` | Every picture v3 uses (96 images), as an Xcode asset catalog. Drag it into the project, or copy the image sets you need. Names are the game's keys, below. |
| `catalog.json` | The game's numbers, so nothing has to be measured again: every piece's size, squares and price, the Store aisles, each room's camera, the starting furniture, and where the rooms sit on the tree picture. |

## Decisions so far (team, 12 Nov)

- The home screen is **the treehouse** (the C.2 storybook art).
- **4 players** per treehouse. The tree picture has 3 personal rooms painted on it (peach pod, cottage, basket nook), so a
  4th pod still needs art. The dashed "New room" spot above the tree in the demo is where it could go.
- Show **what friends did while you were away** (traces), not who is online right now.
- Shared rooms: furniture can be **put away into storage, never deleted**. Coins belong to each player.

## Picture names (keys)

- `c2bg_tree_mixed`: the home tree (1024 × 2685). `c2bg_tree`, `c2bg_tree_phone`: earlier trees.
- `c2bg_room_lisa` (cottage), `c2bg_in_pod`, `c2bg_in_basket`, `c2bg_in_cafe`, `c2bg_in_hollow` (reading nook),
  `c2bg_nook_flat` (the big deck): the six room pictures (1024 × 1536).
- `c2bg_kind_*` / `c2s_kind_*`: the 9 kinds of space sold in the Store (inside picture / outside on the tree).
- `c2_*`: the first furniture set and the characters (`c2_you`, `c2_lisa`, `c2_jo`).
- `c2s_*`: Shannon's 32 Store pieces.

## How a room is drawn (all numbers are in `catalog.json`)

Each room is one finished picture with furniture placed on top, on a floor of **7 × 8 squares of 0.5 m**
(`grid`: x from -1.75 to 1.75 m, z from -0.75 to 3.25 m away from you). Each room picture has its own camera, fitted to
the picture's floorboards (`views`):

    k  = cam / (cam + z)
    sx = cx + u · k · x
    sy = cy + u · k · (camY − y)        # y = height above the floor, in metres

`sx, sy` are in a 1024 × 1790 drawing space. The room picture fills it with `zoom` (most rooms 1.12): its frame is
x = 512·(1 − zoom) − 85·zoom, y = 0, width 1194·zoom, height 1790·zoom. On a phone, that space is scaled to fill
the screen's height and centred.

- **Furniture:** `w` is its real width in metres, so on screen it's `w · u · k` wide (height from the picture).
  It stands with its bottom centre on (x, z); `cols × rows` is how many squares it covers. Rugs are drawn centred and
  squashed to 70 % height, and don't block squares. Wall pieces hang on the back wall at z = 3.2 with (x, y).
- **Paint order:** wall pieces first, then the furthest away (largest z) to the nearest.
- **Starting furniture** for each room is in `starters`. Rooms there are `home1` (peach pod), `home2` (cottage), `home3`
  (basket nook), and the shared `deck`, `cafe`, `nook`. Floor pieces have (x, z) in metres, wall pieces (x, y). To get
  squares: col = round((x + 1.75) / 0.5 − cols / 2), row = round((z + 0.75 − 0.1) / 0.5) (rugs: round((z + 0.75) / 0.5 − rows / 2)).
- **The tree:** `tree.spots` gives, for each room, its tap area `r` (x0, y0, x1, y1), its name plaque `p`, and where
  people stand `s`, in the tree picture's 1024 × 2685 pixels.
- **The café** blocks its back row of squares (the counter), in `views.cafe.blocked`.

The furniture pictures only have a front view, so pieces can be flipped left to right but not turned.

Made with `tools/make_handoff.py` in Shannon's `ios-dev-class-final` project.
