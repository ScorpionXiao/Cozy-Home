# Cozy House: game foundation

The real game project. SwiftUI for menus, SpriteKit for the rooms, Firebase (anonymous Auth + Firestore) for multiplayer. Works with a free Apple Personal Team.

**Art: Shannon's treehouse v3 design** (merged 13 Nov). All pictures are in `CozyHouse/Assets.xcassets/Treehouse`, and every number of the design (room cameras, furniture sizes and squares, Store aisles, starting furniture, where rooms sit on the tree) is read from `CozyHouse/Config/treehouse_catalog.json`, a copy of `TreehouseV3/catalog.json`. The playable web demo the game is modelled on is `TreehouseV3/class-demo-v3.html` (open it in a browser at phone size).

What's in it:

- **One shared treehouse per group**, joined with a 6-letter code.
- **The tree is the home screen**: the storybook tree picture, scrolled to the bottom. Each room sits where it's painted; tap it (or its name plaque) to go in. Everyone in the house stands at the room they were last in (or at their own room while away).
- **Shared rooms** everyone can decorate: **the big deck**, **the café** and **the reading nook**. **One room per player**, created automatically when they join: the **peach pod**, the **cottage** or the **basket nook** (whichever is free). 3 players per tree, because the tree has 3 personal rooms painted on it.
- **Rooms are finished pictures** with furniture placed on top, each with its own camera fitted to the picture's floorboards, so furniture gets smaller toward the back exactly as in the demo.
- **New rooms start furnished** with the design's starting furniture.
- **Grid placement**: the floor is 7×8 squares of 0.5 m. Furniture covers whole squares (the loveseat is 4×2, the patchwork bed 2×3), snaps while you drag, and turns red where it doesn't fit. Rugs never block squares, so furniture stands on them. The café's counter row is blocked. Pictures, shelves and lights hang on the back wall. Pieces can be **flipped** left to right (the pictures are front views, so they don't turn).
- **Store**: the Store tab slides up a sheet like the demo's: aisles on the left (Spaces, Beds, Sofas, Chairs, Tables, Storage, Kitchen, Lighting, Rugs, Plants, Decor), cards with prices on the right, and a buy bar. Every player starts with **2,000 coins** per house. Furniture you buy goes to **your storage**.
- **Decorate**: the Decorate button in a room shows the floor squares and a short tray at the bottom with what's in your storage. Tap a tile to place it. Tap a piece in the room for **Flip** and **Put away** (back to the storage of whoever puts it away; furniture is never deleted).
- **Spaces**: nine other kinds of room (Acorn Hideaway, Mushroom Lodge...) are sold in the Store. Once bought, switch your own room to one in Decorate → Space: its inside picture and its outside on the tree change, the furniture stays.
- **Characters**: players are drawn as Sunny, Cardigan and Beanie (by join order), walking around the room; you're labelled "me".
- **Live sync**: other players' changes appear within about a second. Last write wins.
- **Permissions** enforced on the server: personal rooms only by their owner (plus players they allow), shared rooms by anyone the house owner hasn't switched off.
- **Several houses**: tap the tree's name sign for "My houses": switch, join another with a code, or create one.
- **Delete a house**: the owner can rename or delete the house in House settings (the code button).
- **Bottom tabs** from the demo: Store · Tree · Activities. Activities is empty for now, so there's no way to earn coins yet.
- **Portrait only**, to match the design.

**Firebase**: same Firebase project, same `GoogleService-Info.plist`, same anonymous sign-in, same `cozyHouses` data. **Publish `firestore.rules` again (Step 3)**: the Store added one block, `players/{uid}` (your coins and storage). Without it, buying shows "Permission denied". Houses made before the merge still open; the owner's app adds the café and reading nook to them automatically, but their old furniture doesn't exist in the new catalog, so **create a new house to test**.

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
| 1 | Set nickname, "Create a house" | | The tree: big deck, café, reading nook, "Your peach pod", and "Invite a friend" on the cottage and basket nook. You stand at your pod |
| 2 | Tap the code button (top right) → send the code | | |
| 3 | | Set nickname, type code, Join | B gets the cottage ("B's cottage" for A). One "Invite a friend" left |
| 4 | Tap the big deck | Tap the big deck | The deck picture with its starting furniture. Each sees the other walking around |
| 5 | Tap **Store** → Sofas → Loveseat → Buy. Close, tap **Decorate**, tap the loveseat tile | | Coins go from 2,000 to 1,700. Floor squares appear. The loveseat appears on both phones and leaves your tray |
| 6 | | Decorate, drag the loveseat around | Snaps square by square; red where it overlaps furniture. Rugs don't block it |
| 7 | Tap it → Flip | | Mirrored on both phones |
| 8 | | Tap it → Put away | It leaves the room on both phones and is now in B's Decorate tray |
| 8b | Buy Decor → Picture and Lighting → String lights, place them | | They hang on the back wall; drag them along the wall |
| 8c | Store → Spaces → buy Acorn Hideaway. In your pod: Decorate → Space → Acorn Hideaway | | Your room's picture changes, furniture stays. On the tree your pod is now an acorn, for both players |
| 9 | Go to the café, Decorate, drag a table to the back | | The counter row is blocked (red) |
| 10 | | Go to A's peach pod, tap Decorate | "Only A can decorate this room"; header shows where A is |
| 11 | Code button → "Who can decorate Your peach pod" → switch B on | Decorate again | B can now decorate A's pod |
| 12 | | Back to the tree | Each player stands at the room they were last in |
| 13 | Tap Activities | | "Coming soon" sheet |
| 14 | | Tap the tree's name → Create a house | B owns a second house and can switch between them |
| 15 | In A's house: code button → Delete this house | | The house disappears for both |

Watch the data live in Firebase console → Firestore → Data → `cozyHouses`.

## Where to change things

| You want to... | Edit |
|---|---|
| Furniture, prices, aisles, starting furniture, room cameras, tree spots | `Config/treehouse_catalog.json` (export a new one from Shannon's tools, or edit by hand) |
| How the catalog is read (bedroom order, wall grid) | `Config/Treehouse.swift` |
| Max players, shared rooms, presence timing | `Config/GameConfig.swift` |
| The camera math | `Game/RoomCamera.swift` (same formulas as `TreehouseV3/README.md`) |
| What a piece or player looks like | `Game/NodeFactory.swift` (only file that draws in rooms) |
| Dragging / selection | `Game/RoomScene.swift` |
| The tree home screen | `UI/HouseOverviewView.swift` |
| Room screen, Decorate tray, tab bar | `UI/HouseView.swift` |
| The Store sheet | `UI/StoreView.swift` |
| Kinds of space (names, prices) | `Treehouse.kinds` in `Config/Treehouse.swift` |
| Coins, storage, buying | "Store, coins and storage" in `Sync/HouseStore.swift` |
| Firebase data or new features | `Sync/HouseStore.swift` + `firestore.rules` |

How the files fit together: `HouseStore` (Firebase, the single source of truth) → `HouseView` builds a `RoomSnapshot` → `RoomScene.apply(snapshot)` draws it. When you drag, the scene calls back `onMove`, `HouseStore` writes to Firestore, and the change flows back down the same way for everyone.

## For the artists (send them this part)

See `TreehouseV3/README.md` for the design itself. New pictures go into `CozyHouse/Assets.xcassets/Treehouse` with the names from the catalog:

- Room pictures (`c2bg_*`) are 1024×1536, drawn on the same framing as the existing rooms so the floor squares line up.
- Furniture (`c2_*`, `c2s_*`) is a front view on a transparent background. Its real width in metres goes in the catalog (`w`); the height follows the picture.
- A new piece = a new picture + a new entry in `pieces` (and in an aisle). A new room = a new picture + a `views` entry.
- The tree (`c2bg_tree_mixed`) has 3 personal rooms painted on it. A 4th player needs a 4th pod painted on the tree plus a `tree.spots` entry; then raise `maxPlayersLimit` in `GameConfig`.

## Data model (Firestore)

```
cozyHouses/{CODE}                           name, ownerID, members:[uid], memberNames:{uid:name}, maxPlayers
cozyHouses/{CODE}/rooms/living|cafe|nook    kind:"shared", name, theme, gridCols:7, gridRows:8, wallRows:20, loftRows:0, order, blocked:[uid]
cozyHouses/{CODE}/rooms/bedroom_{uid}       kind:"bedroom", ownerID, theme, gridCols:7, gridRows:8, wallRows:20, loftRows:0, order, editors:[uid]
cozyHouses/{CODE}/rooms/{room}/items/{id}   type, surface(floor/back), col, row, rotation(0/1), placedBy, lastEditor, updatedAt
cozyHouses/{CODE}/presence/{uid}            name, roomID, activity, updatedAt   (heartbeat every 60 s)
cozyHouses/{CODE}/players/{uid}             coins, bag:{pieceID: count, "k_<kind>": 1}   (your coins and storage)
```

Bedrooms may also have `space` (a kind id like `acorn`) once their owner switched kinds.

`theme` is the room's picture: `deck`, `cafe`, `hollow` (reading nook), `pod`, `cottage`, `basket`. `type` is a piece id from the catalog (`sofa_green`, `st_rug_ring`...). Floor: `col,row` is the front-left square, row 0 at the front. Back wall: `col` across (0.5 m steps), `row` down from 5.4 m in 0.25 m steps. `rotation` 1 = flipped. The field names are the same as before the merge, so the published rules still apply.

## Ready for later

- **Earning coins**: Activities (chores, leaf piles, bentos in the demo) should add to `coins` in `players/{uid}`.
- **Activities / traces**: show what friends did while you were away. `lastEditor` and `updatedAt` on items, and `presence`, are a start.

## Troubleshooting

- **"The project is damaged" / won't open**: Xcode is older than 16. Update Xcode.
- **`No such module 'FirebaseAuth'`**: package still downloading; wait, or File → Packages → Resolve Package Versions.
- **"Permission denied" in the status line**: the new `firestore.rules` aren't published (Step 3). Publish them again whenever `firestore.rules` changes (permissions and deleting a house need the latest version).
- **"GoogleService-Info.plist is missing" screen**: Step 2. It must be inside the `CozyHouse/` folder.
- **Joined the wrong house / want a clean start**: delete `cozyHouses` in the Firestore Data tab and delete the app from the device.
- Any build error: screenshot the red error (the Issue navigator, ⌘5, shows them all) and send it over.
