# Cozy House: game foundation

The real game project, built on what the Sync Test prototype proved. SwiftUI for menus, SpriteKit for the rooms, Firebase (anonymous Auth + Firestore) for multiplayer. Works with a free Apple Personal Team.

What's in it:

- **One shared house per group**, joined with a 6-letter code (same as the prototype).
- **Living room** that everyone can decorate, plus **one bedroom per player**, created automatically when a player joins. Houses start at **2 players**; the owner can raise the limit (up to 8) in House settings, and every new player gets their own bedroom.
- **Grid placement**: every room is a grid of cells. Items cover whole cells (a sofa is 3×1, a bed 2×3), snap to the grid while you drag, turn red where they don't fit, and can be rotated. Rugs are a separate layer, so furniture can stand on them.
- **Live sync**: other players' changes appear within about a second. Last write wins.
- **Permissions** enforced on the server: bedrooms only by their owner, living room by anyone, item positions must be inside the room.
- **Decorating permissions**: in House settings (the code button), you choose which players may decorate your bedroom, and the house owner can switch players off for the shared rooms.
- **Several houses**: you can be in many houses at once, owner or not. Tap the house name on the overview for "My houses": switch, join another with a code, or create one. The app reopens the house you were in last.
- **Delete a house**: the owner can rename or delete the house in House settings. Deleting removes it for everyone.
- **House overview**: the app opens on the whole house as a dollhouse cut-away (living room on the ground floor, bedrooms above, 2 per floor, more floors as players join). Each room shows a live mini picture of its furniture and who's inside. Tap a room to go in; "‹ Home" goes back.
- **Stage view inside rooms (portrait)**: each room is a tall box seen from the front, like a shoebox: ceiling with beams, back wall, two side walls and a floor going back into the screen, all toward one vanishing point. Things lower on screen are closer, so they're drawn bigger and on top.
- **Double-deck rooms**: every room has a loft along the back wall (3 rows deep) with a railing, reached by stairs on the left. Furniture can go on the floor (also under the loft) or up on the loft; drag it from one level to the other. The stairs block their floor cells.
- **Wall grids**: the back wall and both side walls have a grid from floor to ceiling. Paintings, windows, clocks, shelves and posters snap to wall cells, can't overlap each other, and can be dragged from one wall to another.
- **Screen layout from the team's mock-up**: "‹ Home" and the room name (with "Jo is away · 1d"-style status for bedrooms) on top, ‹ › arrows and dots to flip between rooms, and a bottom tab bar: Home, Decorate, Shop, Chores, Bento (the last three are placeholders for now). Grids and the item palette only show in **Decorate** mode.
- **Placeholder art everywhere**, swapped for real art just by adding images with the right names (see "For the artists").
- **Portrait only**, to match the design.

---

## Setup (about 10 minutes, reuses your prototype's Firebase project)

You need **Xcode 16 or newer** (the project uses Xcode 16's auto-synced folders, so any file you drop in the `CozyHouse` folder is added automatically).

### Step 1: Register the new app in Firebase

1. https://console.firebase.google.com → open the **same project** you used for Sync Test.
2. Project Overview → **Add app** → **iOS+** → Apple bundle ID: `com.xiuyuanqi.CozyHouse` → Register app.
3. **Download GoogleService-Info.plist**. Skip the rest of the wizard.

(Anonymous sign-in and the Firestore database are already enabled from the prototype.)

### Step 2: Put the plist in the project

In **Finder**, copy `GoogleService-Info.plist` into the `CozyHouse/` folder (next to the `App`, `Config`, ... folders). The name must be exactly `GoogleService-Info.plist`. Make sure it's the **new** one (open it: `BUNDLE_ID` should say `com.xiuyuanqi.CozyHouse`).

If it's missing, the app shows a "GoogleService-Info.plist is missing" screen instead of crashing.

### Step 3: Publish the new security rules

Left sidebar → **Firestore** (under Project shortcuts, or Databases & Storage → Firestore) → **Rules** → delete everything → paste the whole `firestore.rules` from this folder → **Publish**. It includes the prototype's rules too, so Sync Test keeps working.

### Step 4: Run

1. Double-click `CozyHouse.xcodeproj`. Wait for **Firebase to download** (progress at the top of the window; File → Packages → Reset Package Caches if it gets stuck).
2. Blue **CozyHouse** project → target **CozyHouse** → **Signing & Capabilities** → Team: your Personal Team. If the bundle ID is "not available", change it to something like `com.xiuyuanqi.CozyHouse2` and register that ID in Firebase as another app (new plist).
3. Pick an iPhone **Simulator** → ▶︎ Run. Then pick your **iPhone** → ▶︎ Run. The Simulator and the phone count as 2 different players.

## Test checklist

| # | Player A | Player B | Expected |
|---|---|---|---|
| 1 | Set nickname, "Create a house" | | House overview: Living Room on the ground floor, My Bedroom + a dashed "Empty bedroom" slot above |
| 2 | Tap the code button (top right) → Send or read the code | | |
| 3 | | Set nickname, type code, Join | Both see Living Room + both bedrooms. The empty slot disappears (house full at 2) |
| 4 | Tap Living Room | Tap Living Room | Tall room with ceiling, loft, railing and stairs. Each sees the other walking around. No grid yet |
| 5 | Tap **Decorate** (bottom bar), tap Sofa | | Grids appear on floor, loft and walls. Sofa appears on the floor on both phones |
| 6 | | Decorate, drag the sofa around, then up onto the loft | Snaps cell by cell; red where it doesn't fit (other furniture, the stairs). On the loft it's drawn in front of things under the loft and behind the railing |
| 7 | Select the sofa → rotate | | Turns 90° on both; the white dot on top shows which way it faces |
| 8 | Tap Painting, then Window | | They go on the back wall above the loft. Drag the window onto a side wall: it angles to match |
| 9 | | Tap ›, go to A's Bedroom, tap Decorate | "Only A can decorate this room"; header shows where A is ("A is in Living Room" / "A is away · 5m") |
| 10 | House settings → Max players 3 | | An empty bedroom slot appears; a 3rd device (another Simulator) can join and gets a bedroom on a new floor |
| 11 | Tap Shop / Chores / Bento | | "Coming soon" sheet |
| 12 | Code button → "Who can decorate My Bedroom" → switch B on | Go to A's Bedroom, tap Decorate | B can now decorate A's bedroom. Switch B off: B gets the "Only A can decorate" message again |
| 13 | "Who can decorate Living Room" → switch B off | Living Room, tap Decorate | B can't decorate the living room until A switches them back on |
| 14 | | Tap the house name → Create a house | B now owns a second house. Tap the house name again: both houses are listed, tap one to switch |
| 15 | Tap the house name → join B's new code | | A is in two houses and can switch between them |
| 16 | In A's own house: code button → Delete this house → confirm | | The house disappears for both; each lands in their other house (or the start screen) |

Watch the data live in Firebase console → Firestore → Data → `cozyHouses`.

## Where to change things

| You want to... | Edit |
|---|---|
| Add/change furniture (name, size in cells, color, bedroom-only) | `Config/ItemCatalog.swift` |
| Change room grid size, max players, presence timing | `Config/GameConfig.swift` |
| Change the camera, room height, loft height/depth, stairs | `stage...` values in `Config/GameConfig.swift`; the math is in `Game/StageProjection.swift` |
| Change the overview layout (rooms per floor, roof, colors) | `UI/HouseOverviewView.swift` |
| Change room colors / background names | `Config/RoomThemes.swift` |
| Change what an item or player looks like | `Game/NodeFactory.swift` (only file that draws) |
| Change dragging / selection behavior | `Game/RoomScene.swift` |
| Change Firebase data or add features (gifts...) | `Sync/HouseStore.swift` + `firestore.rules` |
| Restyle menus/buttons | `UI/` |

How the files fit together: `HouseStore` (Firebase, the single source of truth) → `HouseView` builds a `RoomSnapshot` → `RoomScene.apply(snapshot)` draws it. When you drag, the scene calls back `onMove`, `HouseStore` writes to Firestore, and the change flows back down the same way for everyone.

## For the artists (send them this part)

Rooms are tall portrait boxes seen from the front (see `ArtTemplates/example_room.png`). Art is optional: anything missing is drawn as a colored placeholder. Drop PNGs into `CozyHouse/Assets.xcassets` (in Xcode, drag onto the asset catalog; folders `Items`, `Rooms`, `Players` are there for tidiness) using **exactly** these names:

| Image name | What | Size |
|---|---|---|
| `room_living`, `room_bedroom` | The empty room: ceiling, back wall, side walls, floor. **No loft, railing or stairs** | 1536×2112 px. Draw over `ArtTemplates/room_template.png` so the floor and loft line up with the grids |
| `room_living_loft`, `room_bedroom_loft` | Only the loft floor and its front edge, transparent everywhere else | same canvas, 1536×2112 |
| `room_living_railing`, `..._railing` | Only the loft railing | same canvas |
| `room_living_stairs`, `..._stairs` | Only the stairs | same canvas |
| `item_sofa`, `item_bed`, ... | Furniture seen from the front, standing, transparent background | Width = cells wide × 192 px (sofa: 3 cells = 576 px). Any height; the bottom edge of the image is where it touches the floor at its front |
| `item_rug` | Flat items | Drawn stretched over the floor area, seen from above at an angle |
| `item_painting`, `item_window`, `item_clock`, `item_wallshelf`, `item_poster` | Wall items, drawn flat and facing you | cells wide × 192 px by cells tall × 192 px (painting 2×1 = 384×192 px). On the side walls the game bends the same image into perspective |
| `item_sofa_1`, `_2`, `_3` (optional) | The item turned 90°/180°/270° clockwise: seen from its left side, its back, its right side | Width = the turned footprint width × 192 px |
| `player_avatar` | The other players' character, standing, facing the viewer | about 150 px wide |

The loft, railing and stairs are separate images because furniture has to be able to stand in front of and behind them. Things get smaller toward the back automatically, so draw everything at front-row size. The full item list with ids and sizes is in `Config/ItemCatalog.swift`. If the camera numbers in `GameConfig` change, the template must be re-generated (ask the programmer).

## Data model (Firestore)

```
cozyHouses/{CODE}                         name, ownerID, members:[uid], memberNames:{uid:name}, maxPlayers
cozyHouses/{CODE}/rooms/living            kind:"shared", name, theme, gridCols, gridRows, wallRows, loftRows, order, blocked:[uid]
cozyHouses/{CODE}/rooms/bedroom_{uid}     kind:"bedroom", ownerID, theme, gridCols, gridRows, wallRows, loftRows, order, editors:[uid]
cozyHouses/{CODE}/rooms/{room}/items/{id} type, surface(floor/loft/back/left/right), col, row, rotation(0-3), placedBy, lastEditor, updatedAt
cozyHouses/{CODE}/presence/{uid}          name, roomID, activity, updatedAt   (heartbeat every 60 s)
```

`col,row` is the item's top-left cell on its surface. Floor: row 0 is against the back wall. Walls: row 0 is the top row; on side walls col 0 is the back corner. Loft: same as the floor, rows 0..loftRows-1 from the back wall. Rooms also store `wallRows` (11) and `loftRows` (3). `editors` = extra players allowed to decorate a bedroom; `blocked` = players not allowed to decorate a shared room. A player who leaves keeps their bedroom in the database (hidden), so it comes back if they rejoin.

## Ready for later

- **Smarter NPCs**: `presence` already has `roomID` and `activity`. Write more there (e.g. "watering plants" + a target item id) and make `RoomScene.wander` walk to that item instead of a random cell.
- **More shared rooms** (kitchen, garden): any room with `kind: "shared"` is co-op automatically. Create it like the living room in `HouseStore.createHouse` (owner only, per the rules).
- **Gifts**: add `cozyHouses/{CODE}/gifts` docs (`from`, `toUID`, `type`) and a rule that lets any member create one; the receiver places it in their bedroom.
- **Wallpaper/floor choice per bedroom**: rooms already store a `theme`; add themes to `RoomThemes.swift` and a picker that updates the room's `theme` field (the rules allow it).

## Troubleshooting

- **"The project is damaged" / won't open**: Xcode is older than 16. Update Xcode.
- **`No such module 'FirebaseAuth'`**: package still downloading; wait, or File → Packages → Resolve Package Versions.
- **"Permission denied" in the status line**: the new `firestore.rules` aren't published (Step 3). Publish them again whenever `firestore.rules` changes (permissions and deleting a house need the latest version).
- **"GoogleService-Info.plist is missing" screen**: Step 2. It must be inside the `CozyHouse/` folder.
- **Joined the wrong house / want a clean start**: delete `cozyHouses` in the Firestore Data tab and delete the app from the device.
- Any build error: screenshot the red error (the Issue navigator, ⌘5, shows them all) and send it over.
