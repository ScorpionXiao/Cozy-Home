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

**The scrapbook (Mia, 18 Nov; `CozyHouse/Scrapbook/`):**
- **On the big deck** a pile of papers and crayons lies on the floor. Tap it: a piece of paper on the deck floor with
  crayons scattered around. Pick a crayon and draw with your finger, drag your housemates' heads off the sticker sheet
  (each one is that person's own character, `AvatarArt.face`), then **Done**.
- **Give it**: pick a housemate and you're taken to their room carrying it, like a drink or a bouquet in Shannon's café
  sim. Their **gift nook** on the trunk glows: tap it, drag the drawing onto the glowing spot, tap it to add a note,
  and the back arrow closes the blind on it. They see a red count on their nook.
- **Pin it** to the **noticeboard** painted on the deck's trunk (the painting isn't changed; a tag shows how many pages
  are up, orange when there are new ones). Tap the board to see it up close: the six painted pins stay where they are,
  the pages go underneath.
- **72 hours**: a page on the board, or a drawing waiting in a gift nook, fades 72 hours after it got there unless
  someone saves it. **Save a copy** from the board (the page stays up until its time is up), or open a gift and
  **Hang it in my room** / **Save for later** (it leaves the nook). Saved drawings are **your things** (the basket in
  the noticeboard and gift nook screens; or tap one hanging in your room): hang them on your trunk, take them down, pin
  them up again for another 72 hours, or give them away.
- How it's built: `scrapbook.html` (the drawing, the nook, the board, your things) runs in a web view like the café
  (`ScrapbookView.swift`); `ScrapbookStore.swift` keeps the drawings in Firestore; `ScrapbookProps.swift` draws the pile,
  the board's tag, the gift nook and hung drawings in the rooms (`RoomScene.onProp` for taps). **Needs the new
  firestore.rules published** (the "Scrapbook" part).

**Shannon's changes (branch `shannon/tutorial-store-characters`, 14 Nov):**
- **Five ready-made characters instead of the creator.**
  - The onboarding screen is now "Who are you?": pick one of five, plus your name.
  - Each character has a front, back, left and right picture (`Assets.xcassets/Players/ch_<id>_<view>`), so
    walking away no longer hides the face and walking left no longer flips the hair.
  - They're listed in `Config/Characters.swift`. `AvatarLook.character` holds the choice, and it travels in your
    presence like before.
  - Players who made a character with the old creator are asked to pick one of the five when they next open the app.
- **First steps with a spotlight.** The screen dims except the one thing to tap (`UI/Onboarding/Spotlight.swift`,
  `HouseView.coach`):
  - A new player starts inside their own furnished room; one tap anywhere starts the guide.
  1. Your deck has no bed yet (16 Nov): Shop → a bed (it's tried in the empty corner, back left) → ✓ buys it. Any
     purchase finishes the step. No reward: the coins leave the pill and drop into what you bought.
  2. Back to the tree → the big deck, which is shared, so anyone can decorate it.
  3. "You can decorate here too!" → "Got it".
  - The "Invite your friends" step is gone; the "Room for a friend" pills already do that.
- **Decorating:**
  - A selected piece shows a red ✕ (put away, or don't buy) and a green ✓ (done) instead of Flip / Put away.
  - The Done button at the top right is gone. Decorating ends with ✓, or with the ✓ in the tray when nothing is selected.
- **Try before you buy:**
  - Tapping furniture in the Shop puts the piece in the room you're in (or your own room), on this phone only, and
    the Shop gets out of the way.
  - Drag it, then ✓ buys it right there, or ✕ removes it and the Shop comes back at the same aisle and scroll spot
    (`HouseStore.tryOn`, `HouseView.tryingFromShop`).
  - Spaces still use the buy bar.
- **Everyone starts on a bare deck.**
  - The tree has bare decks at the three players' spots (`c2bg_tree_decks`), and a player's room is an open deck
    (`c2bg_in_deck`, same floor and camera as the other rooms).
  - Save up and buy a home from the Store's Spaces aisle: Peach Pod, Cottage and Basket Nook (300 each) are new
    there, with the other spaces after them. Switch to it in Decorate → Space, and its outside stands on your deck.
  - A room with no space (`space == ""`) is "Your deck" / "Bo's deck" (`Treehouse.bareDeckPicture`, `label(for:)`).
  - Inside, a bare deck is a frozen copy of the big deck as it looked on 14 Nov: its picture (`c2bg_in_deck`,
    with the big tree in the middle) and its camera (`Treehouse.bareDeckView`). So characters, furniture and the
    railing are the same size as on the big deck, and stay that way if the big deck is redesigned. A new player's
    deck comes furnished (see 15 Nov below).
  - The pictures are made by Shannon's `ios-dev-class-final/tools/make_tree_decks.py`.
- **New players start with 500 coins** (`startCoins` in the catalog). Wallets that already exist keep their coins.
- **Proportions are the treehouse v3 design's** (characters 0.64 m wide, furniture and railings as drawn).
  Smaller furniture, lower railings and a shallower bare deck were tried and set aside; each one is now a single
  setting: `Treehouse.furnitureScale` (1), `Treehouse.bareDeckRows` (8), and the switches in Shannon's
  `tools/make_tree_decks.py`.
- **Characters stay on screen:** rooms are cropped at the sides on phones, so `RoomScene.offScreenCells` keeps players
  off the floor squares where they'd be cut off. Furniture can still go there.
- `HouseStore.tidyFloor` moves furniture standing outside a room's floor (only possible if the bare deck is made
  shallower again) to a free spot when an editor comes in.
- The empty rooms' pill now says "Invite a friend".
- The ‹ • • • › room switcher under a room's name is gone.
- The tree leaves room for the tab bar, so the big deck isn't hidden behind it.
- **Activities (Mia's chores, merged 14 Nov):** the round Activities button under the coins (top right, with how many
  chores are waiting) lists the waiting chores room by room. A done chore leaves the list until it comes back
  (15 Nov); with nothing waiting, it says when the next one turns up.
  - Each room shows its waiting chores as "!" bubbles under its name.
  - A chore is one of Mia's 10 mini-games from the HTML version: mop, catch the leaves, fairy lights, make the bed,
    water the plant, fold the laundry, dishes, Lisa's usual, put the books back, dust bunnies. In a friend's room
    you can water their plant.
  - The games run in a web view (`UI/MiniGameView.swift`) from `Minigames/minigames.html`, which is copied out of
    `TreehouseV3/class-demo-v3.html` by Shannon's `tools/make_minigames.py`. When the games change in the HTML, run
    it again.
  - Finishing pays the game's coins (`HouseStore.completeChore`). A done chore comes back after
    `GameConfig.choreBack` (2 h).
  - Chore state is per player, on the phone (`chores_<code>_<uid>`), so each player does their own.
- **15 Nov:**
  - The bottom bar has only the Store; the Tree tab is gone, and rooms have the back button.
  - Characters are a little bigger: `avatarWidth` 0.8, about 0.94 m tall.
  - The loveseat (`sofa_green`) is retired (`ItemCatalog.retired`): not sold or drawn. Anyone who placed one, or has
    one in storage, gets 300 coins back.
  - **The café is Shannon's café sim (17 Nov, beta):**
    - Tapping the café on the tree opens `Cafe/cafe.html` full-screen (`UI/CafeSimView.swift`, a web view), starting
      on the café deck.
    - It's a copy of the design project's `cafe-deck-sim.html`; copy it again when the sim changes.
    - It runs on its own for now (stand-in friends, its own coins).
    - The back arrow on its deck returns to the tree. Activities chores still use the native café room.
  - **The drinks hut as P3 (19 Nov, Shannon):** testers tapped the "Choose a drink to make" pill instead of the drinks,
    and half the screen was the empty counter front. `UI/Cafe/CafeDrinksHutP3.swift` (on while `CafeHutModel.p3` is
    true; the old `CafeDrinksHut` is kept): the drinks and then the glasses stand on wooden stands with hanging paper
    tags (names, then prices), a chalkboard by the tree says what to do ("Tap a drink", the drink's name, "Pick a
    glass", "Add what you like", "Make it yours"), the ingredients sit on saucers along the counter in two rows you
    swipe (labels with the price on a coin badge; a picked one stays, its saucer glows and its label turns green with a
    tick, and its icon hops into the glass), and the chosen glass waits on the gingham mat in front. While you add ingredients and the straw it rises off
    the mat and stands big (152 x 186) on the counter in the middle of the screen (`CafeHutModel.P3.big`), you step
    aside to the left under the chalkboard, and the two rows sit on the counter below it (Shannon, 19 Nov: the glass is
    the main thing then). A step change clears
    the old things (lift away, stands sink) before the new ones land (`land` 0.4 s); the rows nudge sideways and
    "Swipe for more" shows once. Serving, coins, the tray and Take a sip / Give are unchanged. Art by ChatGPT:
    `cf_dk_p3_scene`, `_stand`, `_tag`, `_saucer`, `_chalkboard`. The basket is shelved (no Keep or Save for later).
    Glasses are paid for with every drink, added to "Serve drink" (`CafeHutModel.glassPrice`, `total`;
    Shannon, 19 Nov: buying one once doesn't make it yours, so no "Yours" tags; `buyCafeGlass` / `ownsCafeGlass` are no
    longer used by the hut). Brown sugar is out of the bubble tea shop for now (its swirly tiger stripes looked wrong); its data and the Tiger
    Milk Tea recipe are kept.
  - **Taking a gift to a friend's room (19 Nov, Shannon):** after you pick a friend and tap Give, you leave the café and
    you're in their room (`HouseView.takeToFriend`, `HouseStore.carrying`): your character is there, their nook glows
    with "Tap to put your … in" (`NookCarryHighlight`), and "For Ari" waits at the bottom (`NookCarryChip`; tap it to go
    back to their room). Tap the nook: the room zooms in on it like your own (`NookDropView`), and you drag the gift
    in (below); then the doors close and it zooms back out to their room, where it shows through their glass (a
    friend's nook in their room now shows what's waiting for them, `HouseStore.nookGifts(of:)`). A friend with no room
    (the pretend friends of `-cafeFakeFriends`) gets it in the café instead:
  - **Loading screen (19 Nov, Shannon):** the jump from the café to the friend's room goes through `TreeLoadingView`
    (`UI/TreeLoadingView.swift`): the treehouse picture blurred behind a cream veil, your character walking on the
    spot with what you're carrying, "Off to Ari's deck / with your …", a sage progress bar with a leaf and the %. The
    bar runs to ~60% and eases toward 86% while the room loads, fills once `currentRoomID` is theirs and their nook
    has been drawn (`nookFrame`), at least 1 s, then fades (`HouseView.takeToFriend`). Reusable for other jumps.
    Smoothness (Shannon, 19 Nov: a short lag before the loading screen): its state is `TravelModel.shared` (not
    HouseStore, so showing it redraws only `TravelOverlay`, not the game and café behind it); it fades in over the café
    the moment you tap Give (the drinks hut hands the gift over at once), timed from its first frame on screen; the
    blurred treehouse is made ahead (`TreeLoadingBackdrop.prepare()` when the café opens) and your side view warmed;
    once it covers everything (0.5 s) the café is removed with no animation (`UIView.setAnimationsEnabled(false)` + a
    transaction; the game's identical copy is underneath), and only then is their room entered and built.
  - **Putting it in (19 Nov):** their gift nook fades in over the café (`UI/Cafe/CafeDelivery.swift`,
    `CafeModel.delivery`): the glass doors open, what's already waiting for them stands on the shelves with the givers'
    faces (`HouseStore.nookGifts(of:)`, from every player's gifts), the next free place glows with a dashed outline and a
    +, and what you made waits at the bottom ("Drag it into Ari's nook"; a finger shows the way after 2 s). Drag it in:
    let go near the glowing place (or over the nook's front) and it arcs into it, your face tag pops on, hearts, the
    doors close, and you're back ("Your … is waiting in Ari's gift nook ♡"); let go elsewhere and it springs back. The
    gift is sent (`sendGift`) when it lands (`CafeModel.delivered()`). VoiceOver: an action puts it in. With four
    already waiting, it takes the fourth place and the rest show as "+N waiting".
  - **Real gifts and the gift nook (17 Nov, evening; Shannon):**
    - A drink or bouquet given in the café waits in the friend's **gift nook**, a piece that hangs on their room's back
      wall (`gift_nook`, defined in `ItemCatalog`, not the catalog JSON; drawn from `cf_nook_glass_closed`). Every
      bedroom has one: new rooms start with it, and an owner's room gets one when they open it. It moves in Decorate
      but can't be put away, and it's never in the Shop or the Decorate tray.
    - **Glass doors (18 Nov, Shannon):** the nook is a cabinet with two glass doors (art by ChatGPT, pieces
      `cf_nook_glass_*`). In your own room your waiting gifts already show through the glass (`NookRoomArt` dresses the
      SpriteKit piece: the empty cabinet, the gifts drawn as pictures, the closed doors on top; `RoomSnapshot.nookGifts`),
      so nothing pops out of nowhere in the close-up. It always has room for at least 4 gifts: two on each shelf
      (more than 4: "+N waiting" under it).
    - Tapping your own nook zooms into its close-up (`UI/Cafe/CafeGiftNook.swift`): the doors swing open as the zoom
      settles (`NookDoors`), gifts stand on the two shelves with the giver's face (and a note), tap one to open it.
      Drinks: Take a sip; bouquets: Keep it; both: Save for later (into your café basket). The back arrow closes the
      doors, then zooms out. A friend's nook just says what it's for (its shelves look empty to you).
    - A red count on your nook and on your deck's plaque while gifts wait; the giver gets a toast once per gift
      ("Bo had a sip of your bubble tea ♡").
    - Everyone in a treehouse needs this build: older builds write the whole `players` doc and would wipe its gifts.
    - Debug builds: launch with `-giftNookFakeGifts` for four pretend gifts in your nook (new ones each launch), and
      `-giftNookDemo` to skip the title, go to your room, open the nook, open a gift and close it all on its own (for
      recording it in the simulator).
  - **Spaces are smaller and sit on their branch (17 Nov, afternoon; Shannon):**
    - On bare trees a bought space is drawn at `Treehouse.spaceScale` (0.72) of the plain deck's width.
    - Its bottom middle sits at the spot's `b` (top of the branch, in tree pixels).
    - Hanging spaces' ✕/✓ go above the rope ring and the arm (`trialButtonsY`).
    - `hangLayout` takes the screen scale `s` instead of working it out from the frame.
    - Preview every kind on every spot with `ios-dev-class-final/tools/space_preview.py`.
  - **Older treehouses get the terraces too (17 Nov, afternoon):**
    - Trees made before 16 Nov had the old plaza in `living`. Its grid can't be resized (firestore.rules), so they
      never showed the big deck's changes.
    - Now the owner's app adds a second shared room, `GameConfig.terracesRoomID` ("terraces"), the first time they
      open the tree (`ensureSharedRooms`).
    - `HouseStore.rooms` then hides the plaza, and `bigDeckRoomID` (chores, the guide's spotlight) points at the
      terraces.
    - Pieces a player had placed on the plaza go back to their own storage (`reclaimPlazaPieces`). The plaza's
      starter furniture stays in the hidden room; nothing is deleted.
    - Other members see the terraces once the owner has opened the tree.
    - The rooms listener now uses `includeMetadataChanges: true`. Without it, a cache that was already up to date
      never got a "from the server" snapshot, so `ensureSharedRooms` (and the bedroom self-heal) never ran.
  - **Huang Zian's two extra sounds (17 Nov):** `ui_dice` (3 takes) and `ui_save` in `Synth`.
    - `ui_dice` plays on the naming screen's and the character screen's dice.
    - `ui_save` plays on the House settings Save buttons (and Done on the keyboard) and on the guide's "Got it".
  - **From Rumik's "UI uploads ver.2", only the start screen's sky and the tree (17 Nov, afternoon; Shannon):**
    - **Start screen** (`SplashView`): her `SkyGradient` and `SkyClouds` (copied as they are into
      `OnboardingStyle.swift`) behind the logo. Our sounds and haptics stay. Nothing else of hers was taken.
    - **Tree:** `home.img` is now `c2bg_tree_orig_bare`. It's the team's original picture (`c2bg_tree_decks`: blue
      sky, our noticeboard big deck), with bare branches only where the three player decks were.
      - The bare spots came from ChatGPT (the bare tree on the original sky). The design project's
        `bare_into_orig.py` steps are in HANDOVER.
      - Inside those spots, ChatGPT's tree pixels are used and the sky is rebuilt from the original's row colours.
      - Same spots and supports as before.
    - The blossom, "one little world" and forest pictures are still in the assets, unused.
  - **"One little world at a time" (17 Nov, late morning; Shannon's try):** `home.img` is now
    `c2bg_tree_world_bare`. It's the blossom tree below with ChatGPT's calming treatment: a smoother trunk, fewer
    leaves and flowers, no swings, less bunting, fewer mushrooms. The trunk outline, the branches under the player
    decks, and the café, nook and big deck are unchanged, so every spot still fits. To go back, set `home.img` to
    `c2bg_tree_blossom_bare`.
  - **Calm blossom hills and Decorate on the tree (17 Nov, morning; Shannon's pick):**
    - **The picture is now `c2bg_tree_blossom_bare`** (the catalog's `home.img`). It's the same bare tree as the
      forest one below, with only the background changed: blossom hills with the trees recoloured to sage and cream
      (no pink), joined from two ChatGPT screens. The forest picture (`c2bg_tree_oldforest_bare`) is still in the
      assets: put its name back in `home.img` to switch. "Cozy dusk" is saved in the design project, for later.
    - **Decorate works on the tree, for your own deck's space only** (`HouseView.decorateButton`, `decorateSheet(_:
      onTree:)`):
      - It opens a tray titled "Your deck" with your spaces (the same tiles as Decorate → Space in your room). Tap
        one you own to switch your deck to it. A space you don't own opens the Shop's Spaces aisle, where you can
        try it on.
      - Furniture shows as a locked tab ("Furniture goes inside…"), even for things you own.
      - The tree scrolls your deck into view above the tray (`HouseOverviewView.focusRoomID`). Tapping a room
        closes the tray and goes in.
      - The Bare deck tile shows `c2s_support_deck`, the plain deck seen from outside.
    - `scrollMark` is now a spacer and a dot: with the id on a padded view, `scrollTo` used to go to the top of the
      tree.
  - **Home screen since 17 Nov: our own tree with a forest background, and spaces with their own supports:**
    - **The picture:** `c2bg_tree_oldforest_bare` (1024 × 2685, scrolls like the old tree). It's the original tree
      (`c2bg_tree_decks`) with only the background changed by ChatGPT, joined from two edited screens. The three
      painted player decks were also removed, leaving bare branches.
    - **Catalog:** the `home` tree is now this picture, with `"bare": true`. Its spots are the old tree's, plus
      `t` (the trunk-edge x at each player spot). home3 was moved up to sit on its branch.
    - **Supports** (`HouseOverviewView.supports`, `Treehouse.Kind.support`):
      - With nothing bought, a player spot shows `c2s_support_deck`, a plain deck drawn on the branch.
      - Deck and log spaces draw their own picture as before.
      - Hanging spaces (basket, lantern, boat) hang from `c2s_support_hang`, a branch arm grown out of the trunk at
        their rope's height and mirrored on the left. `c2s_support_leaves` covers the join (`hangLayout`).
    - **Where people stand on player spots** (17 Nov, Shannon: never outside the railing):
      - `Treehouse.Kind.stand` gives fractions of each space's outside picture: at its door, or on the floor
        behind the front railing. `Treehouse.starterDeckStand` does the same for the plain deck.
      - `HouseOverviewView.standPoints` turns them into tree pixels on whatever is shown, including a space being
        tried on. Shared rooms keep the catalog's `s`.
    - The forest clearing below is kept in the assets (`c2bg_tree_forest`), but it's no longer used.
  - **New home-screen tree: "Forest clearing" (16 Nov, late; Shannon's pick):**
    - The picture is `c2bg_tree_forest`, a 1024 × 1536 ChatGPT redraw in the Option C.2 style. It came from 5
      calmer options (ios-dev-class-final/tree-overview-redesigns.html).
    - The catalog's new `home` tree has its own spots: home1-3, deck, cafe, nook (tap areas, plaques and standing
      points in its pixels).
    - `HouseOverviewView` fills the screen height with a one-screen tree. Its sides are cropped evenly, and scrolling
      is off; a tall tree still fills the width and scrolls.
    - Onboarding still uses `tree` (the old tall picture), because its crops are measured on it.
    - The kinds of space bought in the Store stand on the player decks as before (`outsideFrame`, sized by each
      spot's `k`). They haven't been checked on the new decks yet.
  - **The Shop drawer (16 Nov, late):**
    - While it's open, the room moves up by about the drawer's height (`HouseView.roomLift`), so the floor stays in
      view.
    - Drag it down to leave only its "Shop" bar (`shopCollapsed`). Drag it up or tap the bar to bring it back.
      Dragging down again from there closes it.
    - ✕ or a tap on the room slides it down. Only the drawer has the move transition now; before, its full-screen
      container did, which made it vanish.
  - House settings is redrawn in the game's style.
    - Simpler since 16 Nov (Shannon):
      - no "On their phone: Enter → Join a friend…" line under the house code;
      - no "Room for − N + players" row;
      - the "Who can decorate" card only appears once a friend has moved in. Before that it only said "once friends
        move in…".
  - Rooms no longer show chore bubbles (the Activities badge is enough). The coins and the Activities button are
    bigger (`CoinPill(scale: 1.3)`, 58 pt).
  - The room or tree name sign is centred on the screen.
  - Activities rows show each chore's picture (`Assets.xcassets/Chores/chore_<game>`, rendered from the HTML games'
    props), with the red "!" at its top right.
  - **No bottom bar.** "Shop" stacked above "Decorate" at the bottom right on the tree and in every room (layout B,
    ChatGPT's art: `Assets.xcassets/UI/ui_shop_pill`, `ui_decorate_pill`).
    - Where you can't decorate (the tree itself, a friend's room, a shared room you were switched off for), Decorate
      stays but turns grey with a padlock (`ui_decorate_locked`). Tapping it shows why, in a brief message under the
      title.
    - All messages now appear under the title, centred.
    - The Store sheet is titled "Shop", and the guide says "Shop".
  - The Shop opens on Beds. The Spaces aisle (Peach Pod, Cottage…) is the first chip (`StoreView.aisles`; it was
    last until the evening of 15 Nov). The Shop doesn't open on it because the guide says "tap a piece and it pops
    into your room", and spaces use the buy bar.
  - The Shop's chips and cards scroll inside the drawer's border (12 pt in, with a short fade), never under it
    (`InsideBorder` in `UI/StoreView.swift`).
  - The Activities button is the clipboard with a leaf (`ui_activities`), with the red count badge.
  - Debug builds: launch with `-cleanUI` to hide the bottom bar and the Decorate button (`GameConfig.cleanUI`), for clean
    screenshots to draw layout mockups on.
  - The status pill ("You are the owner") no longer stays on screen. Messages show for about 3 s after something
    happens (`HouseView.showToast`); state lines like "You are the owner" aren't shown at all.
  - **Furniture stays on screen:** rooms are cropped at the sides on iPhones (about 412 of 512 design units each side
    are visible), so `GridLogic.onScreen` / `canPlace` refuse spots where a piece would be cut off.
    `tidyFloor` moves pieces that already are (the big deck's monstera and snake plant) to the nearest spot that
    fits, and `starterItems` nudges new rooms' starting furniture inward.
  - **The Shop is a short drawer** (`UI/StoreView.swift`): aisle chips (Beds first) and one row of cards that
    scrolls sideways, so the room stays in view above it. `HouseView` keeps the aisle and scroll position
    (`shopAisle`, `shopScroll`), so the Shop reopens where you left it.
  - **Hand-drawn ✕ and ✓** (`Assets.xcassets/UI/ui_cancel`, `ui_ok`, the cream pair from ChatGPT), the same size
    and centred above a selected piece. The Decorate tray's finish button uses the same ✓.
  - **The gold-coin pill** from Shannon's HTML design (12 Nov) is back: a big gold coin with a sparkle overlapping
    a cream pill (`GoldCoin`, `CoinPill` in `UI/StoreView.swift`). Price coins use the same gold coin.
  - **48 new pieces in the Shop**, from six themed sets ChatGPT drew in the game's style (Woodland Burrow, Moonlit
    Nook, Strawberry Picnic, Rainy Day Retreat, Treetop Explorer, Fairy Garden). They're not sold as sets: each is
    in its usual aisle, ahead of the older pieces (`Config/treehouse_catalog.json`,
    `Assets.xcassets/Treehouse/wb_* mn_* sp_* rd_* te_* fg_*`). Added by Shannon's
    `ios-dev-class-final/tools/add_furniture_sets.py`; run it again after changing `tools/furniture_sets.py`.
  - **An Outdoor aisle** for the back of the room: a railing flower box, bunting, flowering ivy and fairy lights for
    the railing; a fairy door (a floor piece that stands against the trunk), a round window, a birdhouse and a wind
    chime for the trunk. A catalog piece can have `"at": [col, row]`, where a new one starts
    (`ItemDefinition.preferredSpot`, used by `GridLogic.freeSpot`), so railing pieces start on the railing.
  - **A nicer plain deck:** players' own decks have a repainted picture (`c2bg_in_deck`: bark texture, moss, ivy,
    layered treetops) with everything in the same place, so furniture stands where it did.
  - **New players start with a furnished deck**, the "Hangout" layout (`Treehouse.starterRoom`): a coral quilt bed
    back left, a woven rug with a low table and two cushions, a lamp, a pothos stand and a shelf on the trunk.
    `HouseStore.createMyBedroom` writes it. `GameConfig.welcomeGift` is empty now. The guide's first step asks you
    to move one of these pieces.
  - **Fix:** starting furniture in shared rooms was credited to whoever created the tree (`placedBy`), so their Shop
    showed "×2" on pieces they never bought. Now only your own room's starter pieces are yours; shared ones have
    `placedBy: ""`. Only affects trees created from now on.
  - **Chores open faster:** one web view loads the mini-games page once, in the background, when the game screen
    appears, and every chore reuses it (`MiniGames` in `UI/MiniGameView.swift`; `MiniGameLayer` is always in
    `HouseView`, hidden and letting touches through until a game starts). It used to build a new web view and load
    the 1.4 MB page on every tap. From the Activities list it now goes sheet away → room → game, about 0.9 s on a
    simulator (it was 2.6 s, 1.85 s of it a blank wait). While no game is on, the page's content is hidden too
    (`visibility: hidden`), so VoiceOver doesn't read the last game.
  - **One treehouse each for the first launch:** `GameConfig.multipleTrees = false`. The tree's name is just a sign
    (it used to open "My treehouses": switch trees, build or join another). `UI/LobbyView.swift` is kept; set the
    flag to true to bring it back. "Change my character" moved to House settings, in a "You" card with the
    nickname.
  - **Spaces are tried on the tree:** tapping a space in the Shop takes you to the tree, where it stands on your deck in
    place of what's there, with the same ✕ and ✓ as furniture (`HouseView.trySpace`, `HouseOverviewView`'s `trial`).
    ✓ buys it if needed and switches your room to it; ✕ puts your deck back and reopens the Shop. The Shop's buy bar is
    gone.
  - **Buying shows on the piece:** a bought piece hops and sprays gold sparkles (`RoomScene.celebrate`); a new space
    hops and sparkles on the tree (`SparkleBurst` in `UI/Celebrate.swift`). The coin pills count up and down instead
    of jumping (`CountingNumber`).
  - **Chore coins fly:** tapping "done" sends coins from the done card into the coin pill, which counts up and bumps as
    each lands (`FlyingCoins`, `HouseView.flyCoins`; the page posts the coin's position with "done").
  - **Painted chore objects:** every flat object in the 10 mini games (mop, basket, bulbs, bed, pillow, quilt, bunny,
    watering can, shirts, plate, mug, bowl, sponge, tap, latte glass, ingredient icons, bookcase, books, dust bunnies) is
    now painted art, swapped in by Shannon's `ios-dev-class-final/tools/minigame_art.py` when `make_minigames.py`
    builds `Minigames/minigames.html`. The Activities list's pictures use the same art (`tools/make_chore_icons.py`).
    The HTML game (`TreehouseV3/class-demo-v3.html`) still has the old drawings.
  - Long tree and room names shrink to fit their sign on small phones.
  - **Fold the laundry is quicker:** the fold starts while you swipe and takes 0.22 s; the waits between folds and shirts
    are about half (`ios-dev-class-final/tools/minigame_fixes.py`).
  - Debug builds: launch with `-allChoresReady` to keep every chore in the Activities list (for testing all the games).
  - **Sound effects, music and vibration** from the team's `feature/haptics` branch (huangzian60-lab), merged into this
    version on 15 Nov: `Feedback/Sound.swift`, `Synth.swift` (all made in code), `Haptics.swift`. Its hooks on screens
    redesigned since 13 Nov were moved onto the new ones (Shop drawer, ✕/✓, Decorate, House settings cards, "Who are
    you?"). New moments use its sounds too: buying (`jg_buy`), a finished chore (`jg_win`), coins landing (`deco_tick`),
    chores opening and closing, trying a space. Music, Sound effects and Vibration switches are in House settings → You.
    The Shop keeps the room's tune (16 Nov; the `.store` tune is kept for the café or kitchen). Debug builds: launch
    with `-noSound` to never start the audio engine (for when the simulator's audio is stuck: see Troubleshooting).
  - **New players start in their own room (16 Nov):** after the start screens you're inside your furnished deck, not on
    the tree, with nothing dimmed. One tap anywhere ("Tap anywhere to begin" appears after a moment) starts the guide:
    1 Make it yours (buy something at the Shop, +20 coins), 2 Shared spaces (back → the big deck), 3 "Got it". The
    "move a starter piece" step is gone. The guide card is only as wide as its words; the back button works during the
    guide; the tree's highlight covers a whole deck, label included. New rooms start without a bed (`Treehouse.starterRoom`;
    the first bed you try goes in its corner, `Treehouse.starterBedSpot`), so step 1 is buying one. **Buying shows the
    coins going:** they pop out of the coin pill and drop into the piece (or the space on the tree) while the pill
    counts down (`SpendingCoins` in `UI/Celebrate.swift`, `HouseView.spendCoins`). The +20 for the first purchase is
    gone (Shannon: seeing coins added right after buying felt backwards). Step 2 waits until the coins are in. Long tree names (up to 18 letters) get smaller, then go onto two lines on the tree's sign, instead of
    being cut off with "…".
  - **The big deck is the "Village plaza" (16 Nov, Shannon's pick in
    ios-dev-class-final/big-deck-big-options.html, after the campfire circle felt small):** a wide deck seen from a
    high camera like the café, with the noticeboard, a row of mailboxes, a gramophone and a signpost to the café and
    the reading nook. Picture `c2bg_deck_plaza` (bark matched to the players' own deck with
    ios-dev-class-final/tools/match_bark.py); camera `views.deck` fitted here (see `Config/Treehouse.swift`). The four
    front corner squares by the lanterns and flower boxes are blocked. New treehouses' big deck starts with a basic
    set (`Treehouse.bigDeckStarter`: checked rug, low table, four cushions, two lamps, two plants). The tree pictures
    show the plaza from outside. The **Campfire** (`firepit`, 260 coins, Outdoor aisle) can be bought for any room.
    The old pictures (`c2bg_nook_flat`, `c2bg_deck_campfire`) are still in the assets.
  - **Community furniture and a plain starter set (16 Nov):** nine bigger "lounge" pieces from ChatGPT, first in
    their aisles (long sofa 420, corner sofa 520, cushioned bench 240, bean bag trio 280, long picnic table 340,
    lantern coffee table 200, big round rug 160, community bookshelf 340, hammock 320; ids `lg_*`). The big deck now
    starts deliberately plain (Shannon: it shouldn't look too nice, so friends want to upgrade): a straw mat, crate
    table, plain bench, two stools, a crate seat and two lantern posts (`pl_*`, also sold cheaply, 30-70). The
    lantern posts were retired later on 16 Nov (Shannon didn't like them): out of the Shop and the starter set, price
    refunded (`ItemCatalog.retired`).
  - **The big deck is now the split-level terraces, for new treehouses (16 Nov evening, Shannon's pick in
    ios-dev-class-final/big-deck-bigger-views.html, version 7):** four floors in one room: the big round front
    terrace, the garden terrace, the landing and the lounge terrace by the trunk (about 260 squares; the plaza has
    56). Picture `c2bg_deck_terraces` (ChatGPT, bark matched). It starts **empty**.
    - **Several floors in one room:** `views.terraces.floors` in the catalog. Each floor is a block of the room's
      30 x 16 grid with its own camera, fitted by ios-dev-class-final/tools/fit_terraces.py, which also lists the
      `blocked` squares (railings, steps, trunk). `Game/RoomCamera.swift` draws each spot with its floor's camera;
      `GridLogic.canPlace` keeps a piece on one terrace and on real floor; characters walk only on their own terrace;
      draw order follows the screen (`RoomCamera.depth`).
    - **Picture redrawn in the other rooms' style (16 Nov, late):** ChatGPT redrew `c2bg_deck_terraces`. It used
      the bare deck (`c2bg_in_deck`) and the plaza as the style reference: the same tree, slatted railings with square
      posts and a flat top rail, plain plank deck edges, a softer palette. The layout is unchanged, and the existing
      floor fit still lines up, checked with the fit overlay. The old picture is in scratchpad backups only.
    - **Two kinds of furniture on the terraces (Shannon, 16 Nov):** the Shop there has two aisles. **Group sets**
      stand only in the spots. **Little things** (`td_*`, 12 pieces from one ChatGPT sheet drawn in the sets' style:
      fern pot, flower pots, lemon tree, bean bag, arcade game, gumball machine, lantern post, lamp table, bird bath,
      toy chest, watering can, floor cushions; 35-150 coins) go on any free square that isn't in a spot, so the spots
      stay free for sets (`GridLogic.usesSpots`, `Treehouse.groupSetsAisle` / `littleThingsAisle`). While decorating,
      the free squares show as a grid around the spots. Neither kind is sold anywhere else.
    - **No sliding (since Shannon asked that furniture is never cut off at the screen's edges):** every spot is in
      the phone's normal view, like every other room (`GridLogic.visibleHalfWidth`). Sliding sideways to see the rest
      of the picture is still in the code, switched off with `Treehouse.terracesSlide`.
    - **Spots only, and flip (Shannon, 16 Nov: sets can't turn, so take away the layout worry):** 5 fixed spots
      (`views.terraces.spots`): a pair at the back of the front terrace, one in front of them, one on the garden
      terrace, and one on the landing (picnic, tea party, snack bar only). Every set fits whole on screen in every spot
      that takes it; the lounge terrace by the trunk is mostly off screen, so it has none. New sets try the back pair
      first, because the Decorate tray covers part of the front spot. A set can only stand in a free spot it fits, drawn
      exactly in its middle (`GridLogic.canPlace`,
      `RoomCamera.anchor`). While decorating, empty spots show a +. The ones the selected set fits glow, and the
      others dim. Dragging jumps the set to the nearest spot it fits; it turns red on a taken spot and goes back.
      Tapping a glowing spot moves the selected set there. With nothing selected, tapping an empty spot opens the
      Shop's group sets, and the set you pick goes in that spot. A small ↔ button (`ui_flip`, teal, made from the ✓
      art) sits between ✕ and ✓ on the terraces only; it mirrors the set, including one you're trying on. Sets
      placed before the spots move into the nearest free spot they fit when someone who can decorate comes in
      (`tidyFloor`). There's no "x filled" counter (Shannon's call).
    - **Group sets:** 12 ready-made arrangements sold as one piece (`set_*`, 380-600 coins: campfire circle, cozy
      lounge, picnic spot, reading corner, tea party, garden patch, hammock nook, board-game corner, stargazing spot,
      porch swing, snack bar, movie night). The "Group sets" aisle is the only aisle the Shop shows on the terraces,
      and it isn't shown anywhere else (`Treehouse.terracesAisles`, `Treehouse.fits`); the Decorate storage tray
      filters the same way.
    - **Older treehouses keep the plaza:** a room's grid size can't change once it's made (firestore.rules), and the
      terraces need 30 x 16. New treehouses get `GameConfig.sharedRooms` "living" with view "terraces"; anything that
      looks up the big deck by view treats "terraces" as "deck" (`Treehouse.viewAliases`).
    - **Not done:** the tree's outside picture still shows the plaza.
  - **Chores come back after 3 hours, or at 6 AM, whichever is first (16 Nov, option B):** `Config/ChoreClock.swift`,
    `GameConfig.choreBack` / `choreMorningHour`. Still per player, on the phone.
- **Bug fix:** your first presence write used to be skipped (the house hadn't loaded yet), so friends saw a stand-in
  character for up to a minute. It's now written as soon as the house loads.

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
                                            gifts.{giftId}: {to, item: "<CafeGiftItem JSON>", note, at}   (what you gave)
                                            opened.{giftId}: {at, how: sip|bite|saved|vase}               (what you opened)
                                            cafeBag: ["<CafeGiftItem JSON>", ...]                          (your café basket)
cozyHouses/{CODE}/drawings/{id}             by, image (JPEG bytes), at, place:"board"/"nook", to, note, opened, savedBy:[uid]   (fade after 72 h)
cozyHouses/{CODE}/keepsakes/{id}            owner, by, image (JPEG bytes), savedAt, hung   (saved drawings, never fade)
```

Gifts need no rule changes: each player only writes their own doc (the giver its `gifts`, the receiver its `opened`),
and everyone in the treehouse reads all the `players` docs to find gifts for them and news about theirs
(`Model/Gifts.swift`). The wallet is saved with `mergeFields` so these fields survive.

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
- **The app closes a few seconds after opening, on every simulator** (the crash log says "RPC timeout. Apparently deadlocked" inside AVAudioEngine): the simulators' sound got stuck, not the game. It happened on 16 Nov after the Mac's lid was closed with the simulators running. Quit the Simulator app, then in Terminal `xcrun simctl shutdown all`, and open it again (restart the Mac if that's not enough).
- Any build error: screenshot the red error (the Issue navigator, ⌘5, shows them all) and send it over.
