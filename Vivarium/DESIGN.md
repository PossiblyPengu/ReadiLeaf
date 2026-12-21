# Vivarium Reader — Liquid Glass design plan

Target: the iOS 26 design language (Liquid Glass), with plain-material fallbacks
down to the iOS 17 deployment target. Built with Xcode 27, so system controls
(navigation bars, toolbars, tab bars, sheets, menus, alerts) pick up the glass
look on their own. Custom glass is added only where the system doesn't supply
it: floating reader chrome, the mini player, the library's hero card.

## Rules

1. **Let the system do it.** Prefer `NavigationStack` + `.toolbar`, `TabView`,
   `.sheet`, `Menu`, `List`/`Form` over custom bars. Don't put `.background`
   or `.toolbarBackground` on system bars — that fights the glass.
2. **Glass is for controls floating above content**, never for content itself
   and never stacked on other glass. Group neighbouring glass in one
   `GlassEffectContainer` so it blends and morphs together.
3. **One helper, no `#available` at call sites.** `Design/Glass.swift` holds the
   modifiers (`.ptGlass(in:)`, `GlassButtonStyle`, `GlassGroup`), which
   use `glassEffect` on iOS 26 and `.ultraThinMaterial` before it.
4. **Content goes edge to edge** and scrolls under the bars; use
   `.scrollEdgeEffectStyle` rather than hard backgrounds.
5. **Leaf green, with colour from the cover.** The accent is the app's leaf green
   (`#8abf73` dark / `#3f6b3a` light); Now Playing is poured in the cover's colour and the book detail tints
   from it.
6. Dynamic Type, VoiceOver labels and Reduce Transparency must keep working:
   no fixed-height text, every icon-only button has an `accessibilityLabel`.

## The look (Dec 2026): poured — the suite's language

Vivarium Reader speaks the language BookMaster, Kindred and Quest Log speak on the web (BookMaster's `src/styles/suite.css`
is the reference). `Design/Theme.swift` holds it and every screen draws through it.

- **The room.** Warm paper (`ptPage`) with the seal pooled faintly in its top corner and the pour on the far side
  (`PTRoom`, behind `ptPage()`, `PTList` and `PTForm`) — the web's `body::before` wash.
- **The hero — one per screen at most** (the Read tab's two books, read and listened to, excepted). `ptHero()` pours the app's leaf green (`ptHeroA` #3F7A3A → `ptHeroB`
  #1C3D1D) with a glow in its top corner, a shade in the bottom one, its trim (`PTPourTrim`: a bough hanging in over
  the top corner and a fern rising from the bottom one — no rings, no circles of light), a lit top rim and a long soft
  shadow. Everything on it is white: `PTEyebrow(_, colour: .white.opacity(0.92))`,
  `PTVineBar(onHero: true)`, `PTHeroButtonStyle` (a white pill with the label in `ptHeroB`). Heroes: the book you are in
  (Read — with the latest book of the other kind, read or listened to, as a second one, the same, under it), the week (Reading
  Stats), the pitch (BookMaster before linking).
- **Cards.** `ptCard()` — 24 pt corners (16–30), a hairline edge, its corners tooled with the plant (`PTCardTrim`, below),
  and a deep soft shadow cast by a copy behind it (so nothing on the card casts one and nothing clips it); a whisper of a
  book's colour when it is about one book. A card that is a field to type in, or one of many in a list or a row of
  figures, passes `trim: false`.
- **Gems.** The one button that matters is `ptButtonStyle(prominent: true)` = `PTGemButtonStyle`: the seal poured top
  to bottom (`ptGemTop` → `ptGemBottom`), lit along its top edge, a soft shadow; `ptOnAccent` ink, 5:1 or better in
  both rooms. The shelf being shown is a gem chip (`ptChip(true)`); the play button is a gem. (Progress is never a gem bar: it is the plant, `PTVineBar`.)
- **Tiles.** `PTIconTile` — a symbol on a small poured tile (the hero pour, or a colour of the book's poured the same
  way): Settings rows, the goal card, the partner and notes rows, the backup reminder. `ptTile(size:tint:)` pours the same
  tile under anything else (the account card's initial, an empty screen's symbol).
- **Lists and forms are paper too.** `PTList` / `PTForm` set every row on `ptCard` with `ptHairline` between rows, over
  `PTRoom` — never the system's white and grey. A section's head is `Section(head: "…")`, a `PTRunningHead`, never a
  `Text` in grey capitals. A row's value on the right is `ptMuted`.
- **Ink.** Quieter words are `Color.ptMuted` (a warm grey, 4.5:1 or better on page, card and raised), not `.secondary`,
  which reads cold and blue on the paper; `.secondary` stays only on glass, over a cover and in the reader's chrome, which
  follow the book's page rather than the room. What failed is `ptDanger` (brick), what needs a look is `ptWarning`
  (amber) — the system's red and orange are 3.2:1 and 2:1 on the paper.
- **Empty screens.** `PTEmpty` — the symbol on a poured tile, the title in the display serif, a muted line under it and
  the way out as a button — in place of `ContentUnavailableView`; `PTEmpty.search(text:)` for a search that found
  nothing.
- **Before the first screen.** The launch screen is the page's own colour (`LaunchBackground`: `ptPage` in both rooms),
  so the app opens on paper, not on white or black. The app icon is the leaf on the hero's pour (#3F7A3A → #1C3D1D, the
  glow top right), with a dark variant (the leaf in the accent on nothing) and a tinted one (a grey leaf on nothing) for
  iOS 18's Home Screen styles.
- **Type.** Titles are the display serif, bold (`Font.ptDisplay`, New York — the web's Fraunces), and so are the
  navigation titles (`PTAppearance.install`). Big figures are `Font.ptFigure`. A section's head and the label over a
  title are **eyebrows** — spaced capitals in the seal (`PTRunningHead`, `PTEyebrow`). Small figures are `ptFolio`.
- **Covers stay the loudest thing** on a screen that has them, and every cover is a **book**, drawn as BookMaster draws
  its own (`.book` in its `src/styles/app.css`): `ptBound` (`Design/BookBinding.swift`) gives it nearly square corners
  (`BookShape`, a hair softer at the fore-edge), a breath of light from the top leading corner, the spine as a strip at the
  leading edge (the cover's **most prominent colour** — the biggest family of colour in it, not the average, which is a mud on a
  two-colour cover; rolled, with the hinge's groove cut in it; the cloth with no art) and
  the page block past the fore-edge with the boards' edges in its cloth — **the art is the front board alone**: whole, never
  cropped by the spine (it keeps to its own side, narrowed 6%), with no roll or hinge groove drawn over it; art that is not
  near 2:3 (an audiobook's square) is shown whole on its own blurred colour, not filled — `BookCoverView` on the shelf, the
  catalogue's and OPDS's covers alike. A book with no art gets a jacket from BookMaster's twelve cloths. The one big cover
  on a screen (Book Info, the Reading tab's hero, the book's own opening) **stands**: `BookSolidView`, BookMaster's
  `solid` cover — turned -30° on its spine and seen from above, so the fore-edge, the head of the pages, the boards' edges
  and its shadow on the table show (`Library/BookSolid.swift` is the geometry, Linux-checked: each face is projected and
  drawn flat through `projectionEffect`) — its front board bound exactly as a flat cover is, spine strip and groove included,
  and its side spine the same band (`SpineBand`) seen edge-on, so a book is the same book in a grid and standing.
  The standing book is **lit by one window** at its upper left: each face brightens and dims as the turn takes it toward and
  from the light, a glossy cover throws the window back as a glare that crosses it as the book turns, the page block's leaves
  are uneven, the shadow is cast from the base where the book meets the table, and turning the phone sways the book the
  other way so the light moves over it (`BookSheen`, `BookSolid.lit`, `LeafMarks`, `BookMotion`).
  A corner is never the call site's to choose. Book Info pours the cover's colour
  in from the top (`CoverTintBackdrop`), lighter under the top fifth so muted text keeps 4.5:1.
- **What a book is hangs from its cover as a ribbon, never a glass orb — and where the reader is, a vine grows
  along its foot.** `BookRibbon` (`Library/BookCoverView.swift`): from the book's head, past the spine
  strip, a short ribbon each for the audiobook's headphones, a download in Google Drive (its ring the
  progress), a file missing or a text version, set aside — the poured leaf green (`LinearGradient.ptGem`)
  with `ptOnAccent` ink, or a quiet muted, amber or brick ribbon for the reader's own mark, one that needs
  a look or one that failed, rolled at its sides, cut to a point at its foot and casting a shadow on the
  art. `BookVine`: the plant (below) grows along the book's foot as one unbroken stem, rooted at the spine as though
  it came round from behind the book and lying on the board just above the bottom edge, its lower side on the edge
  where it wanders lowest; leaves reach up over the board and trail toward the edge by turns; tendrils curl up to grip
  the board; and as it grows it puts out arms between its leaves (`VineGeometry.Arm`, checked — three on a cover, two
  on a thumbnail), each branching forward along the stem and bending down over the board's edge, back across the
  book's foot at its own slant and round the foot's back edge, up behind the book, so the vine holds the book. No two
  arms are alike — each reaches, slants and thickens its own way, and some carry a small leaf at the bend. An arm
  passes into the foot's shade by degrees as it turns under (never a hard line), and past the foot's back edge the book
  itself hides it but for the bend that shows round the edge, in the book's shade. All of it as far as the reader is
  through the book, never a straight track or a bar of fill. It is a real plant on a real book, lit from the upper left
  as the book is: the stem, its arms and tendrils and the seeds lie against the board and cast a tight shadow on it,
  and the leaves stand off it and cast theirs further and softer. Kept to the cover's last tenth or so and the foot, it
  leaves the title and the art's own lettering alone, and reaches past the foot by an arm's bend at most
  (`VineGeometry.CoverLayout.overhang`, checked). The art stays whole but for what hangs over it.
- **A library book is a solid, and throws a shadow.** `BookBlock` (`Design/BookBlock.swift`, Linux-checked) is a
  book on a ledge, leant back a little and turned a little: the front board square to the eye — the art is never
  bent — and behind it the fore-edge to the right and the foot below, the two boards' edges in the spine's colour and
  the page block between them, its leaves running along each face, in the book's own proportions (its thickness the
  standing book's), so a thumbnail is the same book as a tile. At the spine the foot is rounded, as a bound book's is
  (`BookBlock.spineFoot`, checked): the spine's roll on the front runs straight on down into it and turns along the
  foot's back edge, and within it the case turns round the end of the page block — rounded where it is sewn — with
  the hollow behind the spine and, on a tile, a striped headband along the pages' end. Never a flat wedge of cloth. The
  faces turned from the light are in its shade (`BookBlock.light`, from the standing book's `BookSolid.lit` — warm,
  never grey or black, deepening toward the back), and the book throws its shadow down and to the right, away from the
  light, soft and no further than it is thick, and tight under its foot where it stands — in place of a flat drop
  shadow under a picture. `BookCoverView` binds every cover this way (`ptBound(block:)`, `BlockFaces`); a grid gives
  each cover the room its foot and the arms' bend take, worked out from its own size (`CoverFootRoom`), and sets its
  title under that. Elsewhere a cover's thickness is the page block past its fore-edge (`PageEdge`).
- **One plant, everywhere** (`Design/Botany.swift`; its shapes `Design/VineGeometry.swift`, Linux-checked). Where
  anything grows — a book read, a download coming down, a goal, a badge, a level, a day's reading — it is the same
  plant drawn by the same pen (`PlantPen`): a stem thick at its root and thinning toward its tip, measured by length
  so its leaves sit evenly round any bend; leaves on alternating sides that open small as the tip passes and grow on
  behind it, every one the same leaf (`VineGeometry.leafOutline`: a stalk, a blade fuller on its upper side drawn to a
  point, a bowed midrib and veins, darker at its foot than its point); tendrils curling off an older stem; two young
  leaves folded forward at the growing tip, where the reader is; seeds on ahead for the way still to go; and a small
  white bloom with a gold heart where it ends. The pen models it in the app's one light, from the upper left
  (`PlantPen.light`, as `BindingLight` and `BookSolid` light the book) as far as its ink's `depth` says: the stem
  round — woody at the root and green toward its tip, lit along its upper side and shaded under it
  (`VineGeometry.stemBand`, checked); each leaf folded on its midrib, the half turned from the light in shade, a gloss
  along the lit half; the seeds beads, the bloom's petals cupped toward a domed heart. Its inks (`PlantInk`): over a
  cover the living greens of a plant in a fine dark rim, fully modelled, the same in both schemes because a jacket's
  colour has nothing to do with the scheme (the poured `ptGem` green vanished on a dark jacket and a pale one); on the
  app's paper the leaf greens, modelled more gently, with seeds in `ptMuted`; on a pour, flat white. It grows along a
  book's foot (`BookVine`), along every progress bar (`PTVineBar` — the only bar; there is no bar of fill — laid out by
  `VineGeometry.BarLayout`: leaves no two alike, a tendril now and then, a bud at each quarter that blossoms once it is
  passed, the young tip in a soft light and seeds on a fine thread ahead; the player's bar is the same vine, stouter,
  its knob a white bud with a leaf cut through it, its buds at the chapters' starts), up each day
  of the reading chart as a shoot as tall as the day's reading, a seed on the ground for a day with none
  (`PTDayShoot`); a spine in the bookcase wears a sprout at its foot while its book is read and the bloom once it is
  finished (`PTSprout`, `VineBloom`); a section's head is led by a single leaf as a book's section is by its fleuron
  (`PTRunningHead`, `BMRunningHead`: `PTLeafMark`); a sprig stands where a plain rule was — between a jacket's title
  and author, on the year book's cover, under an empty screen's title (`PTSprig`); and leaves fly with the confetti.
  Each is one `Canvas`, so a wall of covers draws a vine per cover in one pass. Add a growing thing with the pen and
  its inks, never a new leaf or a bar.
- **Ornaments are the plant too, one family** (`TrimGeometry`, Linux-checked; drawn by one pen, `PlantPen.ornament`).
  The plant comes in two kinds: the living plant that grows (above), modelled in the light; and its flat marks, which
  never grow. Every flat mark is the same leaf with its midrib cut into it (the groove the same share of every leaf,
  `TrimGeometry.midrib`), stems that thin as they go and end in a small curl, and a bud where stems meet — one colour,
  the seal's green on paper and white on a pour or a jacket, at one of three weights (`PTOrnament`): a **mark** leads
  something (the leaf before a section's head, `PTLeafMark`); a **rule** parts or closes something (the sprig,
  `PTSprig`); **trim** dresses a surface. The weight is the ornament's whole layer at once, so where its leaves cross
  they never darken. Nothing is decorated with circles: add an ornament with the pen and the geometry, never a ring, a
  blob of light or a shape drawn for its own sake.
  - *The sprig* (`TrimGeometry.sprig`): a bud, a stem out to each side that dips and rises and ends in a curl, its
    leaves leaning out — between a jacket's title and author, on the year book's cover, under an empty screen's title;
    between a page's sections (`PTSectionBreak`: the Read tab's books you are in, what goes with them, and the others;
    Reading Stats' totals, days and books; Year in Books' figures, books and the year before; every section of a
    BookMaster almanac page, `BMSection`; a book's particulars on Book Info); and, smaller, at the end of a list of
    things (`PTListEnd`: `PTList(ends:)` — words, marks, sittings, shelves, the queue, Drive's files, the inbox — the
    Library wall, Also reading, every almanac page). A list ends only when it has something in it, so an empty one
    shows its empty state alone; a list of choices or settings does not end so, and a page already parted by a card's
    edge or a list's rows is not parted again (the Library's series runs keep their headings).
  - *Trim:* a poured surface wears a bough hanging in over its top-trailing corner — a branch curving in from beyond
    the edge and hanging down beside what the surface holds, its leaves by turns, no two alike (largest along its
    middle, a few turned edge-on, both faces showing), two leafy shoots splaying off it, two young leaves folded at its
    tip with a bud and a curl — and a fern rising from its bottom-leading corner: a frond arching over toward the
    middle, its narrow leaflets in pairs, longest a third of the way up and tapering to its tip, over a young frond
    still curled into a fiddlehead (`PTPourTrim`, `TrimGeometry.boughLimbs`, `frondLimbs`). The leaves are held to the
    light, overlapping where they cross, their grooves cut short of the tip, and lifted well off the pour by a soft,
    deep shadow cast down and away from it. Each limb sways on its own (`ptSway`; still under Reduce Motion and in Low
    Power Mode): the bough about its corner, its shoots swinging from where they leave it; the frond about its foot,
    the fiddlehead about its own. Each keeps within its corner's reach, so the other side is the card's; the player,
    with its dock along its foot, stands the fern on the dock (`PTPour(trimFloor:)`). A card
    wears two cornerpieces, as a binder tools a board's corners (`PTCardTrim`): a spray along a line a few points in
    from the edge, round the top-leading corner and out along both edges, its leaves leaning toward the ends (the larger
    on the card's side, small ones in the margin), three leaves and a bud pointing in at the corner — and the same
    turned round the bottom-trailing corner; in the card's margin and under what it holds, the two never meeting
    however small the card.
- **The plant's greens are the app's.** On paper the living plant is drawn in the app's own greens (`PlantInk.paper`):
  the pour's green at a leaf's foot (`ptHeroA`), the lit gem's at its point, the pour's deep end for its rim; the flat
  marks in the seal beside them. Only the plant over a book's jacket keeps a plant's own living greens (`PlantInk.cover`),
  because a jacket's colour has nothing to do with the app's.
- **The player is a pour of the book's own colour.** Now Playing is the one screen poured edge to edge: `PTPour` (the
  hero's gradient, glow, shade and trim, straight down) in the cover's average colour — or its jacket's — deepened by
  `PlayerPour` (`Audio/PlayerPour.swift`, Linux-checked) until white small text keeps 4.5:1 under the glow, hue kept,
  saturation held between mud and neon. Everything on it is white, as on any pour; the play button is the one solid
  thing, a white disc with its symbol in the pour's deep end. Every group keeps its own room (a spacer that never
  closes below its minimum between each), the cover giving up space first on a short screen, and the floating chat
  button steps aside over it. On the Read tab the player asks for the dark room
  (`preferredColorScheme`), so the status bar, the tab bar and its sheets take light ink over it.
- **Motion** — springs, never linear, and all of it in `Design/Motion.swift`: a screen asks for motion by name and never
  writes its own `withAnimation` (a change a tap or a model makes goes through `ptWithAnimation`, which trades the spring
  for a short ease under Reduce Motion) or `#available` for it. Reduce Motion is honoured there (entrances fade, nothing
  moves by itself, no paper), and so is Low Power Mode for anything that moves on its own (`PTMotion.ambient`) — watched
  while the app runs (`PowerWatch`), so what floats, drifts, sways or gleams settles to rest when the mode comes on and
  starts again when it goes off. Each keeps one view tree either way: only the motion comes and goes, never what it moves.
  - *Arriving:* a screen fills in from the top — each piece rises out of a soft blur a beat after the one above it
    (`ptEntrance(order)`); a standing book turns in on its spine as its screen opens (`PTArrival` driving `BookSolidView`'s turn; `ptTiltIn` for a flat cover); a figure counts up to
    its value (`PTCountUp`: the day's minutes, the hero's percent, the week); a vine bar grows from nothing (`PTVineBar`) and a chart's shoots up out of the ground (`PTDayShoot`); a
    tile's symbol bounces once (`PTIconTile`); a gem catches a band of light once (`PTGemButtonStyle`).
  - *Alive:* the hero's cover floats — rising, settling, turning a degree (`ptFloat`); the bough and the fern on the
    pour sway, limb by limb (`PTPourTrim`, `ptSway`); the white Read pill gleams every few seconds; a streak's flame breathes;
    Now Playing's waveform lights while it plays and rings spread from behind the play button (`PTPulseRings`); the
    cover comes forward as it plays and settles back when paused.
  - *Answering:* skips, marks, ticks and stars bounce (`ptSymbolBounce`), symbols swap with `ptSymbolSwap`, numbers roll
    with `ptNumberRoll`, the shelf strip's gem slides to the shelf picked (`ptChip(_:in:)`), covers scroll up to full size
    as they come into view (`ptScrollReveal`), and Book Info grows out of the cover it was opened from and shrinks back
    into it on iOS 18 (`ptZoomSource` / `ptZoomDestination`, the shell's namespace in the environment).
  - *Celebrating:* paper in the suite's colours (`PTConfetti`) when a book is finished (and again for five stars) and the
    first time each day the goal is seen reached.
  - The player rises from the bottom when an audiobook starts (`ReadingTabView`); the reader is never animated in or out
    (its pages are laid out for the screen it opens on).

## Structure

```
TabView                       (its own bar hidden; the dock over it — the tabs and the mini player as one glass surface, folding on scroll)
├─ Read         the book you are in, as the screen's hero — its cover standing on the poured leaf green, the title and
│               what is left of it in white, a white Read pill — and the latest of the other kind (the audiobook, or the
│               book read when the audiobook was opened last) as a second hero the same; today's goal as a card with a big serif figure, the
│               next in a series as a half-width tile, the other reader, what you kept, and "Also reading" as a wall of covers
├─ Library      NavigationStack: a shelf strip across the top · the books below it in a soft grid of covers, one per
│               line, or a bookcase of spines, named on their own art (series sections, or the wall) · search finds passages too
├─ BookMaster   the reading year, bound as a book: its contents (the year book's cover, `BMYearCover`, and the chapters —
│               Today, Shelf, Together, Progress, Find a Book, Series, Wrapped, Profile, numbered in Roman) · a chapter is a
│               page of the almanac (`BMAlmanac.swift`): running head, masthead, sections ruled by hairlines, never cards
└─ Search       role: .search — library search, books and audiobooks
Mini player:  (audiobook or read-aloud) a row of the dock — the same glass as the tab bar, one surface that grows up out
  of the tabs when something plays, with a soft bar for its place under the row → Now Playing. Scrolling down folds the dock to
  one row in one move — the strip drops from above the tabs into their row as the tabs draw in to the tab you are on —
  and scrolling up opens it the same way back. The selected tab's lozenge slides between tabs.
Now Playing:   the book's colour poured over the screen: the book's percent and time left over everything, the book
               standing in the middle facing you — the same solid the Read tab stands (`BookSolidView`) — and tilting on its spine
               and leaning under a finger, the title and author, the chapter (a tap lists them) over a bar that spans
               it — or the whole book, by its Chapter / Book switch — white skips round a white play button, and one
               glass dock: Speed, Sleep, Mark and, with the ebook in the library, Read
Settings:  gear in the Library toolbar → sheet: the account card (BookMaster), then General (Appearance, Notifications),
           Reading (Reading, Goals & stats, Bookmarks), Listening (Read aloud, Audiobooks), Your library (Library & import,
           Google Drive, Backup) and About — each a page, each row saying its current value
```

## Screens

| Screen | Liquid Glass treatment |
|---|---|
| Reading | The hero: the cover on the poured leaf green, its title in the display serif, a white vine for its progress and a white pill (a second, the same, for the audiobook being listened to); the goal card, the next-in-series tile, the partner and notes cards, "Also reading" |
| Library | A wall of covers, named on their own art, under a strip of shelf chips and a glass nav bar with a serif title; or the same books as a **bookcase** — spines bound in each cover's most prominent colour with the title and author running down them, standing on paper shelves, a tapped spine pulled out under its shelf as a card with its cover and Read. Tapping a book opens Book Info, where Read opens its standing 3D book, turning to face you and growing to fill the screen as its cover swings open; an ebook and its audiobook live under one entry, its page and hold menu opening the other edition from the same place |
| Book detail | Large cover, the cover's colour poured from the top, an eyebrow (format · year · shelf) over a serif title, a gem Read / Listen button |
| Reader | Content full bleed. Top: back button, title capsule, grouped actions (contents, search, bookmark) as glass. Bottom: floating glass bar — text settings, read aloud, position scrubber. Tap toggles both. The glass takes a breath of the cover's colour (`ptGlassTint`, from `BookCoverView.tint`), so the chrome belongs to the book and not to the app. |
| Now Playing | The cover's colour poured edge to edge (`PTPour`, `PlayerPour`); the book (`BookSolidView`, the Read tab's solid) standing centred, facing you, tilting under a finger; the title in the display serif; a drawn vine spanning the chapter (across the whole book, a bud at each chapter's start that blossoms once passed); plain white skips round a white play disc; one glass dock whose tools say their setting under the symbol |
| BookMaster | The reading year, bound as a book: its root is the year book's cover (`BMYearCover`: the poured leaf green, a ruled frame, the year in the display serif) and its **contents** — a chapter for each page, numbered in Roman; each chapter is a page of the almanac (`BMAlmanac.swift`): a running head (the chapter and its numeral, the year), a masthead (the title in the display serif, a line that says what the page is), and sections, figures and entries **ruled by hairlines, never stacked as cards** — a book's cover is the only picture, the vine the only bar |
| Dock | The tab bar and the mini player as one glass surface (`App/Dock.swift`): the strip (art, title, play/pause, skip, a soft bar for its place under them) rises out of the tabs when something plays; the surface takes a breath of the playing book's colour; it folds to one row as the page scrolls down and opens as it scrolls up |
| Sheets | System detents; toolbar buttons use system glass; `PTForm` for settings |

## Phases (each one ends with a green macOS build) — all done

A ✅ B ✅ C ✅ D ✅ E ✅ F ✅ (see git history on `claude/native-overhaul`).

Since then: the reader's footer carries a draggable position scrubber, the reader's chrome follows the page's
light/dark theme (`preferredColorScheme`), and a **Back** chip floats above the footer after a jump.

The reader's page stays the reader's own colour (it is what is read on); its chrome carries the cover's tint instead. A
device pass is still owed — the CI simulator run
(`.github/workflows/ios-sim.yml`) photographs every screen from a Debug build, by hand, which is the nearest thing to
looking at it, but it is not a device.

- **A** `Design/Glass.swift` helpers, written against the SDK's own API names (the build probed them then).
- **B** App shell: `TabView`, Settings sheet, playback hoisted out of the full-screen
  view so audio survives leaving the player (needed for the mini player).
- **C** Library and book detail.
- **D** Reader chrome.
- **E** Now Playing and mini player.
- **F** Sheets, empty and error states, accessibility pass.

Nothing here can be seen from the Linux machine this is written on — there is
no simulator. Visual checks happen on a device from the CI-built IPA.
