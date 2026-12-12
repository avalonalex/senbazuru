# A tour of what senbazuru does

Every feature, with the command that produces it and the reasoning behind it.
The [README](../README.md) is the short version; this is the long one.

For running any of it, [usage.md](usage.md). For the ideas underneath,
[notes/](notes/). For a word you do not recognise, [glossary.md](glossary.md).

## What it draws

Given a `.fold` file, it draws every edge using the standard
Yoshizawa–Randlett line vocabulary: solid for the edge of the paper, dashed for
valley folds, dash-dot-dot for mountain folds, and a light line for creases that
exist but are not folded. Those dashes are instructions, so they belong to crease
patterns. A folded form is drawn the way a book draws the model itself, with
every edge solid.

```bash
stack run -- render examples/unit-square.fold -o unit-square.svg
```

produces a unit square with a valley fold down the middle, a mountain fold
across it, and a faint diagonal reference crease. That file records no faces, so
what comes out is exactly those lines on a blank page.

A file that *does* record `faces_vertices` gets its faces filled with a paper
tint, so the sheet reads as an object rather than as lines floating on the page:

```bash
stack run -- render examples/quarter-fold.fold -o quarter-fold.svg
```

`--no-fill` turns that off.

A folded form is filled when its visible layers can be determined.
FOLD records touching layers in `faceOrders`, and `examples/simple.fold` carries one:

```bash
stack run -- render examples/simple.fold --view iso -o simple.svg
```

The stacking is a fact about the paper rather than about the picture — it says a
face lies on the side another face's *normal* points to — so the drawing order
depends on where you are looking from, and the same model seen from behind
stacks the other way up. A folded form with no `faceOrders` gets one worked out,
if it lies flat; see [What it stacks](#what-it-stacks). Open folds with convex
planar panels compare actual depth over their projected overlaps. Touching
panels still need explicit order; unresolved cases retain the wireframe fallback.

Folded forms take a viewing angle:

```bash
stack run -- render examples/squaretwist.fold --view iso -o squaretwist.svg
```

## What it reads

Most crease patterns in the world are not FOLD files. FOLD is from 2016 and was
written for research; the patterns people actually share were saved by the two
desktop editors, in formats that predate it by a decade. senbazuru reads both,
and every command takes one wherever it takes a `.fold`.

```bash
stack run -- render examples/bird-base.cp -o bird-base.svg
stack run -- check  examples/bird-base.cp
```

<p align="center">
  <img src="img/bird-base.svg" width="300" alt="The crease pattern of the traditional bird base">
</p>

That is `examples/bird-base.cp`, a traditional bird base as Oriedita saved it —
twenty-six lines of text, each one `type x1 y1 x2 y2`. ORIPA's `.opx` is the
same list of creases serialised as a Java bean in XML. Neither has a version, a
unit, a title or a face; both are a **flat list of segments with a colour**, and
`check` passes all five of that base's interior vertices.

What neither has is *vertices*. A `.fold` file numbers them and its edges point
at the numbers, so two creases meeting at a corner say so. A `.cp` only puts two
endpoints at the same coordinates — and not even that, quite. Six creases meet
at the centre of this bird base and the file spells that one point three
different ways, none of them zero, because the editor computed them by
reflecting other points across creases and never rounded:

```
9.094947017729283E-15   9.094947017729283E-15
9.094947017729283E-15  -0.0
1.2246467991473534E-14  9.094947017729283E-15
```

Its 52 endpoints are 22 distinct spellings of 13 vertices. Rebuilding that list
is the whole of reading one of these files, and it needs a tolerance — a
billionth of the pattern's own diagonal, which for the 400-unit square both
editors draw on is about half a millionth of a unit.

One more thing worth knowing is visible in the picture above. The valley along
the diagonal runs from the lower left to the upper right — and plot the file's
own numbers with `y` upwards and it runs the other way, because both formats
measure `y` *downwards*: they are Java desktop applications storing screen
coordinates. senbazuru turns that the right way up on the way in, which is a
correction and not a preference: a crease pattern read upside down is the
mirror image, which is a model that folds perfectly well and is not the one in
the file — exactly the argument the README makes about `--rotate`.

The formats are set out, with the type-code tables and how each was established,
in [notes/cp-and-opx.md](notes/cp-and-opx.md).

Neither format stores faces, and that turns out not to matter for folding: the
faces are determined by the creases, so `--fold` and `export` trace them — see
[What it folds](#what-it-folds) below. A `.cp` folds like a `.fold` does.

Drawing one flat is the exception, and stays a wireframe. Not an oversight:
some drawings cannot be traced however much is worked out — a crease that stops
in the middle of the paper has no face round it — and those still have to draw,
so the fill follows what the file says rather than what could be derived.

## What it folds

Before any of that, the creases are cut at the points where they meet. A file
may draw two creases crossing and record no vertex where they cross, or end one
crease part-way along another without cutting it — and then the regions between
the creases are not the faces of anything, so nothing can be folded. Both are
recovered rather than refused: the crossing is on the paper already, and only
the vertex the drawing implies was missing.

`examples/unit-square.fold` is the small case, three creases through the middle
of the sheet becoming six through one new vertex. The instructive one is
ORIPA's own `turkey2015.opx`, which needs no new vertex at all — every one of
its 231 was already there — and yet has 71 creases that stop on another crease
that ORIPA never cut. Cutting them turns 429 creases into 500, and turns a file
senbazuru could not fold into one that folds and stacks 672 ways. Editors are
tidier than hand-written files, but not as tidy as you would assume.

`--fold` computes the folded form rather than reading one. Given a crease
pattern and a fold angle for every crease, paper does not stretch, so each face
moves rigidly and the whole state is one rigid motion per face — walk the faces,
compose one turn per crease, and every vertex is a lookup.

```bash
stack run -- render examples/quarter-fold.fold --fold -o quarter-folded.svg
stack run -- render examples/diagonal-cp.fold --fold -o diagonal-folded.svg
```

The first folds a square into quarters and produces a quadrant with four layers;
the second folds a square along its diagonal and produces a triangle. Neither
needs `--view`: both fold *flat*, and the view is chosen from the coordinates, so
they are drawn from above. Forcing `--view iso` on a flat-folded model shears a
correct picture into a wrong one; leave the camera alone unless the fold really
does leave the plane. Fold angles
come from `edges_foldAngle`, or from the assignments if the file records none —
an assignment names a direction and not an amount, and a flat fold is the only
amount consistent with naming no number.

Not every set of angles describes something a sheet of paper can do. Walk round
an interior vertex and the turns must compose back to nothing, and the obvious
algorithm never checks: it reaches each face by one path and silently *tears* the
model when they disagree. `--fold` compares the places each face puts a shared
vertex and refuses rather than drawing the tear:

```console
$ senbazuru render bent.fold --fold
senbazuru: cannot fold bent.fold: vertex 6 is placed 0.707107 apart by the faces
meeting at it, so these fold angles tear the paper rather than folding it
```

The threshold for "disagree" admits arithmetic noise and nothing more, so angles
that are a fraction of a degree short of closing are refused too — the message
quotes the distance, which is how you tell a tear from a typo in the fourth
decimal place.

## What it stacks

Folding says where every face went and nothing about which is in front, and in
a model folded flat every face lies in the same plane, so the coordinates cannot
say either. FOLD keeps the answer in `faceOrders`, which a computed folded form
does not have. So senbazuru works one out.

Deciding which layer is on top is a constraint problem, and in general a hard
one, but every constraint the paper imposes is local. Two faces joined along an
edge of the folded form are either a *taco* — the paper folded back on itself,
both faces on one side of the edge — or a *tortilla*, paper continuing flat
across the line. A face that runs across a taco's fold line cannot lie between
the taco's two faces; two tacos on one line must nest or stay apart; two
tortillas cannot cross each other; and a valley puts the face that turned over
on top where a mountain puts it underneath. Generate those rules for every pair
of faces that share a patch of paper, satisfy them, and the result is a
`faceOrders` the renderer already knows how to draw. The rules are written up in
[notes/taco-taco.md](notes/taco-taco.md).

```bash
stack run -- render examples/letter-fold.fold --fold -o letter-folded.svg
```

folds a square in three like a letter, with panels of different widths so the
order shows: the long third panel is painted last and covers most of the other
two. Fold a strip of paper the same way and look. The quarter fold above comes
out four layers deep in the one order its three mountains and one valley allow.
The traditional crane works too:

```bash
stack run -- render examples/crane.fold --fold --rotate 180 -o crane.svg
```

`--rotate` because the crane lands upside down. A folded model sits whichever
way up its crease pattern happened to be drawn, and no FOLD file says which way
up it should be read, so turning the drawing is the reader's to do.

That file, and a few others in `examples/`, come from
[Flat-Folder](https://github.com/origamimagiro/flat-folder), an independent
solver for the same problem, whose published counts of constraints per model
senbazuru's test suite checks itself against, kind by kind.

Not every set of creases has a stacking. Make both of the letter fold's creases
valleys and the third panel has to slide between the first two, but it is longer
than the pocket and the pocket is closed at the far end:

```console
$ senbazuru render rolled.fold --fold
senbazuru: cannot render rolled.fold: the layers cannot be stacked without the
paper passing through itself; the constraint between faces 0, 1, 2 is the one
that could not be met
```

Folding cannot see this — the coordinates are identical to the accordion's — and
neither can `check`, whose theorems are about one vertex at a time.
`examples/big-little-big.fold` passes `check` and is refused here, for exactly
the reason [its note](notes/big-little-big.md) gives.

Two limits, both deliberate. The layer solver covers models folded *flat*;
`info` reports open folds as outside its scope even when SVG can determine
visibility directly from their depths. Every face the solver handles must
also be convex, which the faces of a flat-foldable pattern are whenever the sheet is.

### Which stacking

There is rarely just one. The crane has five valid layer orders, the kabuto
nine, and one of Flat-Folder's dragons more than 10⁸³ — the counts are products,
because the constraints fall into independent components and the choices in them
multiply. `info --fold` says how the model divides up:

```console
$ senbazuru info examples/crane.fold --fold
...
    layers:   (none in the file; 892 overlapping pairs in 2 components, 5 valid orders)
    stacking: 1 component with a choice; --stacking takes 0-4
```

The two counts differ by one on purpose: the first counts components the way
Flat-Folder does, with the pairs that were settled outright among them, so its
published figures can be compared with these. The second counts what you can
actually choose. `--stacking` takes one index per component with a choice in it:

```bash
stack run -- render examples/crane.fold --fold --stacking 3 -o crane-3.svg
```

which exposes the tail's root on the other side of the crane. Most of the
difference between orders is buried, though: all sixteen of the 2×2 grid's are
the same picture from either side, and all nine of the kabuto's are one picture
from above and four from below. A count of orders is a count of *models*, not of
pictures.

The same split is what keeps the search finishing. Each component is solved on
its own, so the cost adds up over them rather than multiplying, and each is
given a budget of guesses — `--layer-budget`, a thousand by default — so that a
model propagation cannot settle says it gave up instead of running on. The most
any model here needs is eight, and both models that cannot be stacked at all are
refused without a single guess. The reasoning is in
[notes/several-stackings.md](notes/several-stackings.md).

## What it hides

Knowing which layer is on top is not the same as having a picture, for two
reasons that are really one.

A valid layer order can run in a **circle**. The four flaps of a twist lie A
over B over C over D over A, and no paper passes through any other, because no
point of the sheet is under all four at once. There is simply no order to paint
four whole faces in. And painting whole faces hides nothing anyway: every crease
is drawn afterwards, including the ones ten layers down.

So a model folded flat is not drawn face by face. Each face is cut down to what
is left of it once every face nearer the viewer has been taken away, and each
edge is kept only over the stretches where the paper differs across it. The
result has its hidden lines gone, and its **two sides in different colours** —
origami paper is coloured on one side, and a flap folded over shows its back.

```bash
stack run -- render examples/thirds-pinwheel.fold --fold -o pinwheel.svg
stack run -- render examples/thirds-pinwheel.fold --fold --view bottom -o under.svg
```

The first is a twist, which could not be drawn at all until this arrived. The
second is the same model from underneath, which is a different picture and not
the first one upside down: a different set of faces is on top, and they show the
other side of the paper. How it works is in
[notes/visible-regions.md](notes/visible-regions.md).

An open fold with convex planar panels uses
[projected visibility](notes/projected-panel-visibility.md): compare depths
over each overlap, then remove covered regions and creases. Coplanar ties
need `faceOrders`. Intersecting depths, unsupported faces or free edge-on
outlines retain the older whole-face fallback when orders are supplied,
or a wireframe otherwise. `--no-fill` always draws every crease.

One caveat on the colours. Which side of the sheet a patch of paper shows is
read from the order its corners are listed in, which FOLD says is
counterclockwise and which real files sometimes get backwards. A file that wound
*every* face backwards is drawn with its layers right and its two colours
swapped, silently — the layer order survives it because its signs were written
against those same windings, and the paper side has nothing to cancel against.

## What it opens out

Hidden-line removal makes the picture honest, and sometimes honest is useless.
Fold a square into quarters and the four quadrants land exactly on top of one
another: the silhouette is one square, the only visible region is one square,
and the reader is told nothing at all about the four layers underneath. There is
nothing partly hidden to reveal.

Books answer this by drawing the stack slightly opened, and so does `--offset`:

```bash
stack run -- render examples/quarter-fold.fold --fold --offset 6 -o stack.svg
stack run -- render examples/letter-fold.fold  --fold --offset 6 -o letter.svg
stack run -- render examples/kabuto.fold       --fold --offset 6 -o kabuto.svg
stack run -- render examples/crane.fold --fold --rotate 180 --offset 1.5 --margin 60 -o crane.svg
```

Every face is drawn whole and each layer sits a few points further up and to the
right than the layer below it, the way an exploded drawing separates the parts
of an assembly. The quarter fold becomes four stepped squares in the order the
solver found, bottom-left quadrant lowest; the letter fold shows its middle
panel, which the ordinary picture buries whole; and the kabuto's twelve layers
open into a band of stepped sheets down its diagonal.

The step is in **page units**, which is the two-unit rule doing real work: six
points is six points whether the sheet is one unit across or four hundred, so
the model's own coordinates are never touched and the page does not rescale
because a stack was opened.

### The stack is drawn finer than the model

The drawing is in two weights, and it has to be. A sheet buried in the stack is
drawn at 0.35pt where the model itself is drawn at 1 to 1.6 — so what the reader
sees is the picture they would have seen without the flag, standing on a fine
hatch of the layers underneath it.

Drawing the stack at the model's own weight is the version that does not work. A
dozen sheet edges within a few points of one another, each as heavy as the
outline of the paper, add up to a black band; the same edges drawn fine read as
the thickness of the sheaf. It also removes the floor on the step, which used to
be the line weight: a step of 1.5pt separates 0.35pt lines perfectly well, and it
did not separate 1.6pt ones at all.

What remains is a ceiling. The step times the number of layers has to fit the
page, because the offset deliberately does not enter the extent — the page is
fitted to the paper, and opening a stack does not shrink the model to make room.
A deep model wants a small step, a wide `--margin`, or both.

`--fan` is the other way to show a stack, and the one a page of steps can
afford. Instead of moving each sheet whole, it moves each *corner*, 1.5 page
units toward the lower left for each sheet lying over it. A fold's two faces
share its corners, so the fold stays one line where `--offset` would split it
in two, and the buried sheets show as fine lines spreading from under the
model:

```bash
stack run -- render examples/crane.fold --fold --fan -o crane-fanned.svg
```

A corner under more than six sheets moves as if under six, which keeps the
crane's deepest corners within 9 units of where they lie. A figure that cannot
be fanned, or that has a face its page would draw inside out, is drawn as
without the flag; [usage.md](usage.md) lists the cases, and says why the fan
wants a `--margin` of at least 7.

### How many layers is too many

Fold a square in half twice and you have four layers; fold anything worth
folding and you have thirty. The crane is **32 layers** deep, and an offset view
of it is dense — not because the drawing is wrong but because the model is like
that, and the picture is telling the truth about it.

Printed books do not answer this by exploding the whole model. Robert Lang's
diagramming conventions give three tools in order of desperation: **x-ray
lines** for a few hidden edges, and only as many as the current step needs;
a **cut-away** when those get cluttered — a heavy circle with the obscuring
layers removed inside it, and edges offset where they cross the boundary; and,
when there are too many layers to draw at all, a schematic **side view** of the
stack with an arrow, which is a different picture rather than a busier one.

`--offset` is the second of those applied to the whole sheet rather than inside
a circle. It is the right tool for a model a handful of layers deep, and for a
deep one it is honest rather than legible. The other two are tracked:
[#48](https://github.com/avalonalex/senbazuru/issues/48) for x-ray lines scoped
to the step, [#49](https://github.com/avalonalex/senbazuru/issues/49) for the
cut-away, and [#50](https://github.com/avalonalex/senbazuru/issues/50) for the
side view, which needs the paper to have a thickness and so belongs with the 3D
export.

[notes/layer-numbers.md](notes/layer-numbers.md) has the measurements, and the
two other things worth knowing: which layer a face is in is the longest chain of
faces below it, not a count of what it covers; and a twist has no offset view at
all, because stepping layers apart needs one order for the entire model and a
twist is exactly the model that has none.

## What it instructs

A picture of paper is not an instruction. The arrow that says *this* piece moves
*there* is what makes a diagram teachable, and FOLD has no key for one — no
arrow, no operation, not even a caption. What a file does have is consecutive
frames, and between two of them the arrow is a subtraction rather than a search:
both ends of the motion are given.

`--arrows` draws it, on the frame *before* the fold, as a book does:

```bash
stack run -- render examples/quarter-fold-steps.fold --frame 0 --arrows -o step-1.svg
stack run -- render examples/quarter-fold-steps.fold --frame 1 --arrows -o step-2.svg
stack run -- render examples/quarter-fold-steps.fold --frame 2 -o step-3.svg
```

Step 1 is the flat sheet with an arrow swinging its left half onto the right;
step 2 is the folded rectangle with an arrow bringing its top half down; step 3
is the finished quarter, and carries no arrow because there is nothing left to
do.

What moves is worked out by comparing where the paper *is* in the two frames,
not by reading fold angles — a frame may record none, or record ones that
disagree with its own coordinates, and turning a model over moves paper without
changing any angle. Paper that moves as one piece gets one arrow; a step that
folds two separate flaps gets two, because a single arrow averaged between them
would point somewhere no paper goes.

`--steps` puts the whole sequence on one page instead:

```bash
stack run -- render examples/quarter-fold-steps.fold --steps --arrows \
  --width 700 --height 300 -o page.svg
```

Every figure is drawn at **one shared scale**, so the model genuinely shrinks as
it is folded — the quarter fold ends up a quarter of the size it started. Giving
each figure its own scale is the tempting mistake: every drawing would then be
blown up to fill its cell, and the page would tell the reader, in the most
convincing way a picture can, that folding a sheet in half does not make it
smaller. `--columns` sets how many figures go across.

The paper in those three frames carries the same creases throughout, so
comparing them is comparing like with like. A run that creases as it goes does
not: each fold writes its crease into the state it leaves, so that state has
more vertices and edges than the one before it, and no vertex of one can be
matched to a vertex of the other by its number. The arrows are still found,
because a run writes where each vertex lay on the unfolded sheet
(`senbazuru:material_coords`), and that pairs paper with paper:

```bash
stack run -- render examples/quarter-fold-growing.fold --steps --arrows \
  --width 700 --height 300 -o growing.svg
```

A file whose crease pattern grows and that does not say where its paper lay is
refused at the figure being drawn, the message blaming the frame after it,
rather than drawn with arrows that guess. The same pairing finds the creases the next frame adds, and
a program calling the library can have each figure draw them as fold-here
lines; `render --steps` does not, since nothing in a frame says whether a fold
was a valley or a mountain as the reader sees it.

## What it exports

Everything above is a picture from one angle. A folded form is an object, and
the fastest way to see that a fold went wrong is to turn it over.

```bash
stack run -- export examples/crane.fold --fold -o crane.glb
stack run -- export examples/quarter-fold.fold --fold --all-layers -o complete.glb
```

writes glTF in its binary form. The first command includes two scenes: Visible
paper, selected by default, and Complete paper. The second writes only the
complete sheet for a viewer without a scene selector.

Fold a square into quarters and all four panels lie in `z = 0`. A depth buffer
stores the nearest triangle at each pixel, but those depths tie. FOLD's layer
orders say which paper is exposed; an ordinary glTF viewer does not understand
them. Moving the panels apart would break their shared creases.

Instead, the default scene subtracts buried regions separately on each side
of each plane. The quarter fold becomes two exposed squares, with four
triangles in total. Its complete scene retains all four panels, sixteen
triangles including their back sides. Both remain in `z = 0`. Open panels keep
their actual positions, so the viewer can compare their depths as the camera
turns. A cyclic pinwheel works too: visibility needs an answer over each
patch, not one height for each whole flap.

Two-sided colour comes from triangle winding. A front triangle uses the
source panel's corner order; a back triangle reverses it. The viewer culls the
side facing away. A graphics corner introduced by clipping carries weighted
references to the original material vertices, while every triangle records
its original panel. Graphics duplication therefore does not become a tear or
weld in the material topology. The [export note](notes/visible-paper-mesh.md)
gives a concrete example and the metadata layout.

Ambiguous coplanar overlaps in an open model are refused by the default
export; supply their layer order or use `--all-layers` for inspection. The
complete scene can flicker where paper touches. Neither scene measures new
contacts, bends panels, adds thickness or certifies the motion between states.
The former `--thickness` option and independent face lifting are removed.

One expectation to head off: the crane that comes out is **flat**, wings closed,
because `examples/crane.fold` is the flat-folded crane — every crease in it is a
mountain or a valley and nothing in between, which is what a layer solver's
corpus records (the file carries no `edges_foldAngle` at all; the folding reads
±180° off the assignments). The crane in a photograph
is that model after its last two steps, the wings spread and the body puffed,
and those are opening states the file does not carry. Crease-angle changes
can represent rigid motion; panel bending needs a richer model. A frame *with*
the resulting geometry exports as it stands; what
senbazuru cannot do is make them up from the flat one, since scaling every
angle by a fraction lands on angles no sheet can adopt —
[notes/fold-angles-are-the-state.md](notes/fold-angles-are-the-state.md).

Wing spreading and body inflation are future authoring goals, including the
traditional waterbomb balloon. A connected mesh supplies a representation, not
the motion: material constraints, contact and an opening control still have
to determine how the pocket expands. Pressure and cavity modelling can follow
a controlled opening. These operations are not implemented by the current
exporter, and the schematic `puffed-square.fold` does not establish them.

The study now builds a shared `Origami.Surface` in the library. It keeps
material coordinates and current positions together, preserves crease and
panel ids through refinement, and records physical thickness separately from
drawing settings. `surfaceDiagram` and `renderSurfaceGlb` accept that surface;
the base gallery and frog guide use it directly. A standalone folded FOLD file
can still be rendered without an original-sheet map, but cannot use those
missing coordinates for material measurements. Both glTF scenes retain the
surface positions and supplied layer relationships. Refinement supports convex
planar panels whose first-corner fan has no zero-area triangles; concave and
curved panels need further work.
It preserves cuts whose sides already have distinct vertex ids and refuses
refinement across an unsplit cut edge.

The first library operation using the motion checks is `Origami.Flap`.
Select a crease (or its aligned segments) and a face on the side to move; the operation finds every
face belonging to that flap. It checks the entire rigid turn before supplying
angle-derived surfaces for rendering. The [checked flap demo](usage.md#checked-flap-motion)
shows a single fold from 0° to 180°, its reopening, and a short move between
two opposing flaps. It also folds one third of the square onto the middle
third, lifts that two-layer flap through 90°, and lowers it without separating
the layers.
A full turn of the opposing flap, including its two-layer version, returns to
the same endpoint but is refused because it crosses the other flap on the way. Rejecting that
route says nothing about other routes: doing nothing reaches its identical
endpoint. See [valid states versus reachable states](notes/endpoints-and-routes.md).

At a flat endpoint, the [one-sided approach](notes/flat-flap-endpoints.md)
determines which layer rests on which. Reopening must respect a supplied
initial order. A [touching stack](notes/moving-touching-layers.md) preserves its
supplied order when the layers share one rigid motion; the geometric check
still covers every other pair involving those layers. The upper layer's
[free edge can rest on the hinge](notes/free-edges-on-a-hinge.md) when the
declared stack supports that boundary and the plane separation check passes.
Sliding contact, unsupported seams and turns requiring different hinge axes
remain refused. Each exported pose retains material identities and is re-folded
to check shared vertices and achieved angles; it is never interpolated between
saved positions. The [design note](notes/checked-flap-operation.md) explains
how the checked motion stays consistent with what the renderers receive.

The [checked blintz sequence](usage.md#checked-blintz-sequence) now puts those
operations together: fold all four corners of a square to the centre, then
reopen the first one. It carries each accepted endpoint into the next move,
including the resting layers' order. The central face stays fixed, and each
join is checked for a change of position. Eleven illustrations show the
open sheet and the halfway/end states of five complete checked turns. This
supplies a complete route for one traditional base.

The [checked helmet sequence](usage.md#checked-helmet-sequence) folds a square
diagonally, then turns both corners of the doubled triangle to its tip. The
first hinge crosses two graph segments; the later hinges each join two
distinct material creases that now occupy the same line. Selecting all the
segments lets the existing checker follow the whole rigid turn. A crease on
an upside-down layer needs the opposite angle sign even though both layers
turn together; [the hinge note](notes/aligned-crease-hinges.md) explains why.
So a caller cannot turn paper towards +z without knowing that sign, and
`prepareFlapToward` reads it from each moving face beside the hinge, which must
lie flat and all on one side of the hinge line. It first read the face held
still, which turned a flap already folded over the wrong way and made a
[page turn](glossary.md#origami) depend on which crease was listed first;
[the direction note](notes/turning-towards-a-side.md) says why.

The [checked crane wing](usage.md#checked-crane-wing-movement) adds a crease
across one wing of the real crane fixture, at the wing's root, and lowers the
wing through 90°, keeping the body still and the tail tucked between its layers. The
wing starts against the other wing and the body's core.
The whole-turn check establishes that the moving interior lifts to one side;
the starting layer order refuses the opposite direction. Returning to that
resting surface and moving the second wing remain later work. The next mesh
study, [#195](https://github.com/avalonalex/senbazuru/issues/195), studies a
curved wing and the body freedom needed for it.

Its first [controlled bending experiment](usage.md#controlled-wing-bending)
uses a separate triangular sheet. Holding the root and a small tip region
exactly lets the free paper bend between them. A strip with a known answer
checks the positional controls, while three mesh resolutions expose how the
wing's shape and energy change with subdivision. SVG and glTF show the same
solved triangles, without turning their internal joins into crease lines.
These are static equilibria with independent endpoint checks. The connected-crane experiment below applies the same material model to its
existing wing; checking the flexible motion between shapes remains later work. The
[experiment note](notes/held-wing-bending.md) records the measured differences.

The [two-layer experiment](usage.md#two-held-touching-layers) folds a diamond
in half and bends both touching halves with exact grips. Material points on
the two halves stay distinct except along the root crease. Contact prevents
reversed order without gluing the layers: lifting only the upper grip opens
a gap. The 40-degree bend now converges at 8, 16 and 24 divisions. A coupled
linear solve resolves the earlier fine-mesh stall without changing material
constraints. The [resolution comparison](notes/coupled-touching-layer-solve.md)
records shape and energy changes; small length errors alone still cannot
certify equilibrium.

The [connected crane study](usage.md#spreading-one-connected-crane-wing) holds
the body and the selected wing's root, then turns the tip grip farther. The
wing curves between its held strips while preserving the original creases,
two touching layers and tucked tail. A rigid control and two curved mesh
resolutions pass independent endpoint checks; pushing the upper grip through
its partner is refused. Only the wing is finely subdivided; its neighbouring
panels share every inserted edge midpoint. The body can stay fixed for this
modest bend. [The study note](notes/spreading-connected-wing.md) distinguishes
that result from freer spreading or a continuously checked flexible motion.

The [wing-root comparison](usage.md#wing-root-holds-and-material-preferences)
separates what the experiment holds from what the material prefers. Removing
the exact root-strip hold does not remove the crease spring at that line.
Weakening that spring can allow a larger sharp turn; preferring a flat angle
does not force the root flat. A separate control frees the four adjacent body
panels while keeping their distant boundary held. Measured profiles, original
crease angles and whole-sheet contact checks distinguish accepted changes from
failed numerical attempts. The SVG outlines still retain some buried crease
lines in these meshes; use the stable 3D views to inspect occlusion.
[The note](notes/wing-root-holds.md) records the result.

The [crane pocket map](notes/crane-pocket-map.md) follows five connected regions
from the original square into that same folded crane. Its x-ray highlights show
buried material deliberately, and the edge inventory identifies 22 candidate
opening creases. Four different boundary landmarks meet underneath; neither
those points nor the central patch's internal perimeter define a closed cavity.
This prepares a coupled opening study without claiming a new folded pose.

The [body-angle comparison](notes/body-angle-preferences.md) tests two of those
candidate creases while retaining the earlier small free patch and tip grip.
It distinguishes the old angle acceptance limit from the spring preferences
used inside the solve, measuring selected and retained folds separately.
Both acceptance policies still require lengths, contact, layer order and solver
equilibrium to pass.

The [internal-crease diagnosis](notes/internal-crease-diagnostic.md) then
locates the two retained mountain folds carrying most of the failure.
Holding their shared lines improves numerical convergence, while dropping
surrounding contact forces makes the independent checks worse. The solver's
rejected corrections and iteration budget are recorded separately: reaching
a work limit does not mean that every smaller correction was refused.

The [single-crease control](notes/near-closed-crease.md) reduces that problem
to two bent rectangles whose side profiles have exact lengths and gaps. It
exposes both a tiny real crossing inside the numerical tolerance and a false
crossing caused by including an off-plane corner in a plane cut. Correcting
the cut preserves the tolerances and the real-crossing controls. These are
known geometries for studying contact, not a new body-opening solution.

The [contact-correction comparison](notes/contact-correction-at-a-crease.md)
then holds the lower panel and lets the upper settle from touching or
penetrating guesses. Contact reduces the ordinary penetration by more than
twenty million times and passes the numerical checks at both resolutions.
An exact check over every upper triangle still finds a negative gap—even
from the perfectly touching start. A large finite penalty can balance forces
with a small overlap; the demo keeps that distinct from exact layer order.
No-contact and impossible-hold controls expose larger failures.

The [nonnegative-gap experiment](notes/nonnegative-crease-contact.md) now
constrains those same upper/lower overlaps. All six compatible endpoints have
exactly nonnegative stored gaps with comparable length errors and passing
angle/contact checks. A reported uniform lift repairs the initial guess and
any proposed step that would penetrate; energy is tested after that repair.
The impossible hold is refused before solving. This succeeds on the fixed
lower reference, without adding thickness, and still does not certify a
flexible folding motion.

The [two-panel follow-up](notes/coupled-crease-contact.md) releases both
interiors while holding the shared crease and both outer strips. Contact now
uses both current triangle surfaces, and a symmetric repair moves free upper
and lower vertices apart. All six compatible endpoints pass the same material
and contact checks, with both interiors measurably moving. Equal holds and
material preferences leave the layers almost coincident without welding them;
refinement still changes their positions.

The [unequal-control comparison](notes/unequal-crease-controls.md) then holds
narrow strips beside the crease to keep its orientation fixed. Opening only
the upper grip separates the layers without appreciably changing the lower
shape. An upper bend preference instead changes the lower through contact;
switching contact off restores its reference response but permits crossing.
All six contact-enabled endpoints pass the unchanged checks. The preferred-bend
case is nearly touching on the coarse mesh and visibly separated on the fine
one, so contact shape needs further refinement before enlarging the body patch.
The [independent refinement study](notes/unequal-crease-refinement.md) then varies
length and width separately: width refinement retains the opening, but the
next length refinement exposes solver failures. A displayed endpoint is not
an accepted equilibrium unless convergence and every material check pass.
The [fine-mesh follow-up](notes/fine-crease-solver.md) separates a finite
length-penalty error from a skipped stricter contact. One additional length
stage and a single contact exchange together produce a passing upper-preference
endpoint, while each change alone leaves a different failure. The
[common-policy grid](notes/combined-crease-refinement.md) then accepts all ten
constrained endpoints, while all five contact-off controls still cross.
Width refinement retains the opening, but length refinement still moves
matching material points substantially. Solver convergence is necessary for
that comparison; it does not establish a mesh-independent shape. The
[`4×2` follow-up](notes/two-direction-crease-refinement.md) confirms that the
length sensitivity persists at both widths. Separating passive material
energy from imposed control energy exposes their changing competition at
the three loaded lines.
The [distributed-band comparison](notes/distributed-bend-preference.md)
preserves band width, total desired turn and flat-paper control energy under
refinement. Four of six constrained band endpoints pass, but both middle-length
meshes fail the inner contact solve. The [isolated replay](notes/several-contact-exchanges.md)
shows that one contact replacement cannot repair all the violated inequalities.
Several improving replacements pass the unchanged inner checks and give
accepted endpoints on both meshes, while the other controls are unchanged.
The original failures remain available for comparison.
The [fine-band length study](notes/fine-band-length-enforcement.md) then
restarts the failed contact-off endpoints: extra work at the same weight
makes no movement, while a stronger penalty brings both below the unchanged
length cap. Independent contact checks still reject their crossing.
The [full band grid under one policy](notes/combined-band-refinement.md)
now converges in all thirty runs and accepts all eighteen constrained
endpoints. All twelve contact-off controls still cross. Band openings survive
at the finest meshes, but the second length doubling moves matching points
more than the first at both widths. Common numerical acceptance therefore
still does not establish shape convergence.
The [next length doubling](notes/band-refinement-8.md) adds `8×1` with matched,
band and contact-off controls under that policy. All six constrained endpoints
across `2×1`, `4×1` and `8×1` pass; all three contact-off controls still cross.
The latest band position change is `0.001233`, down from `0.003290`, while
maximum opening grows from `0.003760` to `0.004151`. A smaller change is
encouraging, but energies still shift and width sensitivity remains open.
The [`8×2` decision study](notes/band-refinement-8x2.md) compares length and
width separately against agreed engineering targets: less than 0.1% position
change and 5% changes in opening and each appreciably nonzero energy component.
Contact maps must retain their main regions; endpoint validity and a separate
tighter-solve confirmation remain requirements before enlarging the crane
body patch. Passing a refinement number does not rehabilitate a crossing
contact-off control. All constrained `8×2` endpoints pass, but the band opening
changes by 37.74% under length refinement and 9.07% under width refinement;
upper-panel and imposed energies also miss the 5% target. Even the matched
reference's passive energies change 6.47% along length. The next step is a
prescribed-bend energy comparison on the existing meshes, separating their
representation of bending from the solver's chosen shape, before more
refinement or a larger crane patch.
The [illustration-scale comparison](notes/illustration-scale-refinement.md)
adds a separate drawing milestone using the saved meshes, with no new solve.
At 600 pixels per sheet unit, all accepted comparisons move by less than
1.08 pixels, with silhouettes and visible creases inside a two-pixel budget.
Oblique band views still flag thin exposed-layer slivers. These remain
explicit review items; image similarity does not establish material
convergence or rehabilitate the crossing controls.

The [complete bird-base route](usage.md#continuously-checked-bird-base) now has
continuous checks too. Six meeting creases first collapse the prepared open
sheet into the square base. Then seven crease angles move
together to lift the front tip and fold its sides inward. The back petal folds
underneath while the front stays still, then both press flat. Exact polynomial
signs check the ideal paths between twenty-three illustrations; each exported pose
is rebuilt from angles and compared with them. Material lengths stay constant,
touching orders agree with departure and landing, and all three stage joins retain
the accepted paper. [The collapse check](notes/checked-square-collapse.md)
verifies its landing order before handing the packet to the first petal.
[The construction](notes/checked-bird-base.md) explains why the stationary base
plane helps separate the opposite petals.

## What it creases

Every other command turns a file into a picture. This one turns a file into
another file — the first thing senbazuru does that leaves a crease pattern
changed.

```bash
stack run -- crease examples/quarter-fold.fold --from 0,0 --to 1,1 --valley -o creased.fold
```

That draws a valley along the diagonal of the quarter fold and writes the whole
document back out as FOLD. What comes out has 14 creases where it had 12 and
six faces where it had four — because almost none of the work is the crease.

Adding the line is two vertices and an edge. The rest is everything the line
makes untrue. It crosses the two creases running to the centre, and a crossing
with no vertex where it happens is not a planar graph, so those are cut. It
divides a face in two, so every face the file recorded is wrong and they are
worked out again. Anything under an unrecognised key that indexes a face or an
edge went with them, and so did the `faceOrders`, which name faces that no
longer exist.

None of that is this command's own code. The creased frame is handed to the
same cutting and tracing that a file gets when it is read, so a pattern that
has been creased is validated by exactly what validates one that was written by
hand. A second definition of "a pattern in good order" is a second definition to
keep in step.

The ends of the crease join whatever is already there. Draw one to a corner the
paper has and it *is* that corner; draw one to the middle of an existing
crease and that crease is cut at it. So this works on the formats the desktop
editors write, where the interesting lines are the ones between existing
points:

```bash
stack run -- crease examples/bird-base.cp --from=100,-200 --to=100,200 --flat -o creased.fold
```

That takes the bird base from 26 creases to 37, and the result still folds and
stacks. Note the `=`: a coordinate that starts with a minus sign is read as a
flag otherwise, and every `.cp` and `.opx` in the world is drawn on the square
from `(-200, -200)` to `(200, 200)`.

Four creases it will not draw. One with no length names no line to fold about.
One drawn on top of an existing crease, or along part of one, would give the
paper two ways to fold along the stretch they share. One on a folded form is
`--folded`'s business, below. And one whose **end meets nothing**:

```console
$ senbazuru crease square.fold --from 0,0 --to 3,3 --valley
senbazuru: cannot crease square.fold: the end at (3.0, 3.0) does not meet any crease
or edge the pattern already has, so the crease would stop there and divide nothing
```

That last one is worth dwelling on, because the obvious way to say it is wrong.
`(3, 3)` is off the paper and it is tempting to report exactly that — until you
try a line that stays on it:

```console
$ senbazuru crease square.fold --from 0.3,0.3 --to 0.7,0.7 --valley
senbazuru: cannot crease square.fold: the end at (0.3, 0.3) does not meet any crease
or edge the pattern already has, so the crease would stop there and divide nothing
```

Both ends of that one are squarely inside the square, and it is refused for the
same reason, so "that end is off the paper" would be a false thing to print half
the time. What is true of both is narrower, and it is what the message says: the
end does not land on any edge or corner the drawing already has, so the crease
stops there and divides nothing.

An end that lands part-way *along* an existing crease is fine, and stays fine —
it meets something, and whether the result folds is a separate question.

### Creasing through the layers

A book almost never gives its instructions on the flat sheet. Step 4 says "fold
the top corner down" about paper that was folded in half in step 2, and the
reader's fingers are creasing every layer under the line at once. That is what
`--folded` does: the two ends are read on the model the pattern folds into, and
what comes back is still the pattern.

```bash
stack run -- crease examples/diagonal-cp.fold --folded --from 0,0.5 --to 0.5,0 --valley -o pleat.fold
```

`diagonal-cp.fold` is the unit square with a valley down its diagonal, so it
folds in half onto the triangle `(0,0), (1,0), (0,1)`. That command draws the
triangle's midline, which reaches both layers, and two creases come back:

| Layer | On the sheet | Kind |
| --- | --- | --- |
| the half that did not move | `(0, 0.5)` to `(0.5, 0)` | valley, as asked |
| the half folded over | `(0.5, 1)` to `(1, 0.5)` | **mountain** |

Mirror images about the existing fold, and of opposite kinds. **The second half
is the interesting one**, and it is not a bug. Every layer of a packet creases
the same physical way, but a flap folded over is upside down, so a fold that
opens towards you is a valley where the sheet is face up and a mountain where it
is face down. Fold a square in half, crease the packet, unfold it, and there is
one of each. Do the same across the quarter fold, which is four layers, and the
kinds alternate: mountain, valley, mountain, valley through the stack, and the
same round the middle of the sheet. Passing the requested assignment through
unchanged would put every crease in the right place and give a file that folds
into a different model.

The rule underneath is a parity count. Which way up a layer lies flips across
every crease the paper actually folds along and stays the same across every one
it does not, so it is the number of folds between that layer and whichever face
was held still. The quarter fold's four quarters happen to form a ring joined by
four folds, which is why its kinds alternate however you read them; a model
without that symmetry just has a parity per layer.

Which way up a layer ended is not read from the file. Each face of a folded
model carries the rigid motion that placed it, and where that motion sends the
up direction is the answer — for a model folded flat, exactly up or exactly
down, so there is no near-tie to get wrong. The same motion inverted is what
takes the drawn line back to the sheet in the first place.

The count is worth being careful about too. A line on a folded model is one
crease per **face** it crosses, which is not one per layer and is usually more.
Across the folded crane the worst line crosses 56 of its 72 faces, where the
deepest stack of paper found over any single point is 24 and the deepest layer
number is 32 — three different questions, and only the first bounds the work.

One thing to know before drawing one: **neither end may be in the middle of a
face**. That layer would be creased only part of the way across, and a crease
that stops in the middle of the paper divides nothing, so such a line is refused
naming the face the end came down in. Working out where a folded model actually
*is* is what `render --fold` is for.

An end *on* a face's edge is fine, wherever it is — well inside the model's
outline included. All that matters is that every layer the line reaches gets
creased right across, and an end on the edge of each face it touches does that.
Whether a given crease of a folded model is such a place depends on whether the
layers' edges line up there: of the folded crane's 248 face-edge midpoints, 120
are and 128 are in the middle of some other layer's paper. The quarter fold,
whose four layers land exactly on top of one another, is 16 out of 16.

Three limits, all deliberate. Every layer under the line is creased; "fold the
top layer only" is a different instruction and part of
[#60](https://github.com/avalonalex/senbazuru/issues/60). The model has to fold
*flat*, since a line drawn on the page of a model with paper in the air is a ray
and not a point. And the input is the **pattern**, not a file that is already a
folded form: the motions only exist because senbazuru did the folding, and a
file that arrives folded carries neither them nor a sheet to map back to.
Without `--folded`, a folded form is still refused outright.

## What it writes out

Everything above computes a folded model and then draws it. `senbazuru fold`
does the computing and keeps the answer:

```bash
stack run -- fold examples/crane.fold -o crane-folded.fold
stack run -- render crane-folded.fold -o crane.svg
```

That second command draws the crane from a file that already *is* the folded
crane, and the bytes it produces are identical to `render examples/crane.fold
--fold`. That equality is the acceptance test: every number in the file has been
through the writer's rounding and the decoder's parse, and the picture is what
says whether any of it mattered. One thing it does not catch, worth naming
because the writer really does lose it: a negative zero becomes a plain zero on
the way to the file, and `formatNumber` normalises it on the way to the page
too, so both drawings are blind to the sign in the same way.

The file carries what the fold worked out. `frame_classes` becomes
`["foldedForm"]`, `frame_attributes` says `2D` or `3D` to match the coordinates,
and `faceOrders` holds the layer order the solver found — 892 relations for the
crane. `--stacking` chooses among the five orders the crane admits, and until
this verb existed that flag could pick an order that nothing was able to save.

The angles come out too, and that is a change to folding itself rather than to
this verb. A file like the crane gives 129 assignments and no `edges_foldAngle`
at all. Folding reads ±180° from each assignment, places the faces with it, and
used to discard it — so the folded crane recorded nothing about how it had been
folded. Since a folded model's state *is* its angles, the shape now carries
them.

**One frame comes out.** Writing the pattern alongside it was the other option
and is worse three ways over: `--steps` draws frames in file order, so a folded
frame followed by its flat sheet is a picture of the model coming undone; the
key frame's unknown keys belong to the whole file rather than to a frame, so
demoting it files the file's keys inside a frame; and there are two candidate
patterns, the frame that went in and the one whose crossings were cut, which are
different files for anything drawn with creases that cross. The input still
holds the pattern, so nothing is lost.

## What it checks

`senbazuru check` applies two classical theorems to every *interior* vertex of a
crease pattern — a vertex with paper all the way round it, as opposed to one on
the edge of the sheet, where neither theorem applies.

*Maekawa's theorem* says the number of mountain creases at such a vertex minus
the number of valley creases is always ±2. It follows that the total is even, so
three creases meeting at a point can never fold flat, whatever their angles:

```console
$ senbazuru check examples/three-crease.fold
examples/three-crease.fold, frame 0
  vertex 5: 3 creases meet here, an odd number, which never folds flat (Maekawa)
  checked 1 interior vertex; skipped 5 on the border
  1 violation
```

*Kawasaki's theorem* says that walking round the vertex and adding the angles
between consecutive creases with alternating signs gives zero. A square folded
into quarters satisfies both:

```console
$ senbazuru check examples/quarter-fold.fold
examples/quarter-fold.fold, frame 0
  checked 1 interior vertex; skipped 8 on the border
  no violations found
```

Not everything it reports is a theorem. A crease with only one crease at the
far end of it stops in the middle of the paper: it divides nothing, so no
assignment of angles could ever fold it. That is wrong about the drawing rather
than about the fold, and it is said as such:

```console
$ senbazuru check examples/crease-stops.fold
examples/crease-stops.fold, frame 0
  vertex 5: one crease meets here and stops, so it divides no paper (2 lines here are drawn, not folded along)
  vertex 9: one crease meets here and stops, so it divides no paper
  checked 2 interior vertices; skipped 8 on the border
  2 violations
```

Vertex 9 is the plain case — a valley running up from the bottom edge to a point
in the middle of the sheet. Vertex 5 is the one worth the parenthetical: *three*
lines meet there on the page, but two of them are flat, the paper is continuous
across a flat line, and one crease is left. Without the count the reader would
go looking for their own mistake.

Blaming Maekawa for either — as this used to — names a theorem about a vertex
with paper all the way round it, which neither of these is.

It says *no violations found* rather than *flat-foldable*, and that wording is
load-bearing. Both theorems are necessary, not sufficient: they are local, so a
sheet whose every vertex passes can still be impossible, and even at one vertex
they miss a third condition on which crease is a mountain and which a valley.
`examples/big-little-big.fold` passes this check and cannot be folded — see
[big-little-big.md](notes/big-little-big.md). A violation means the pattern
is definitely wrong; a clean run means nothing was caught.

The command exits non-zero when it finds a violation, so it drops into a build
or a hook without anyone grepping the output.

There is also a summary command for poking at unfamiliar files:

```console
$ stack run -- info examples/unit-square.fold
examples/unit-square.fold
  title:   Unit square with a cross of creases
  creator: senbazuru (hand-written)
  classes: singleModel
  frames:  1
  frame 0: Preliminary creases
    classes:  creasePattern
    vertices: 8
    edges:    11
    faces:    0
    creases:  B=8 M=1 V=1 F=1
    layers:   (none, and a crease pattern needs none)
```

The `layers` line is where to look when a folded form comes out as a wireframe:
it reports the `faceOrders` the file carries, or, for a folded form without any,
whether one could be worked out and if not why.

## What it will follow

Everything above starts from a crease pattern: a drawing of where the creases
are. A book starts somewhere else, with a sheet and a list of instructions,
and senbazuru now reads those too. A
[fold sequence](glossary.md#fold-sequences) is written in a `.foldseq` file,
one `step` to a picture:

```text
step c1 "Fold the south-east corner behind, to the centre." { fold behind corner south-east to centre }
step "Reopen the first corner." { unfold c1 }
```

Paper is named by where it lies on the flat sheet, by compass, never by what
the reader sees: `corner south-east` is the same paper however the model is
turned, where "the bottom corner" would change from one picture to the next.
So `mark A = corner south-east` names one point of paper even after folding
has laid the other three corners on top of it, as the quarter fold does: the
mark keeps the corner, not the spot, for a page to label on later figures
wherever that corner shows. A mark moves no paper. A run's page labels it
with a dot and its name on every figure after its step, where the paper
shows; and a point measured where the paper lies now, `meet`, waits for
milestone M4.

`run --check` reads a source and says whether it means anything, before any
paper is involved:

```console
$ senbazuru run blintz.foldseq --check
blintz.foldseq: 5 steps, 5 moves, checked without geometry
$ senbazuru run examples/traditional-crane.foldseq --check
examples/traditional-crane.foldseq: 28 steps, 35 moves, checked without geometry
```

It catches what needs no paper to see: a name used before anything defines
it, a point's name where a line belongs, a step that does nothing, a turn of
nine eighths. The refusal points at the line, as a compiler would.

Without `--check`, `run` folds. It opens the sheet the source names, folds
the paper move by move, and writes every state it reaches as one FOLD file,
to standard output or to the `.fold` that `-o` names, or as a page of steps
to a `.svg`, or one state as a 3D model to a `.glb`:

```bash
stack run -- run helmet.foldseq -o helmet.svg
```

A fold need not start from the flat sheet, or along a crease the paper has. A
book's step 4 says "fold the top corner down" about paper that was folded in
half in step 2, and a sequence says the same thing the same way:

```text
step "Fold the top-left corner onto the bottom-right." { fold in front corner north-west to corner south-east }
step "Fold the top-right corner to the centre." { fold in front corner north-east to centre }
```

The second fold's line crosses two layers of paper, and the run creases them
both, because both move: the corner is the tip of the folded triangle, where
the two layers end. Which layers move is the
[flap](glossary.md#origami) containing the point the fold is named by. Cut
the model along the fold line, right through, and the paper falls into
pieces; the piece holding that point is the flap. Layers the line crosses
that are not in it get no crease and stay where they are, so on a sheet
folded in half the upper layer's corner folds down alone. The layer order
from before the crease is carried across it rather than worked out again,
since a model can have several and working one out afresh could pick
another. Choosing layers by count, `top 2 layers` or `all layers`, is not
run yet; [usage.md](usage.md#run) says what else is not.

The page has a figure for each state the run writes: the sheet, then the paper
as each step left it, a turn-over included, except a step whose moves were all
`expect refused`, which writes no state. Each figure's paper is drawn as
`render --steps` draws that state of the `.fold`, and under it is its
caption, the instruction of the step that starts from it, since that is the
picture the reader folds it from. That reads as an off-by-one and is not: the
sheet carries step 1's caption, and the last figure the source's `closing`
line. The written file says the same, since a state's `frame_title` is its
caption. `render --steps` never draws a `frame_title`, because a file cannot
say whether its titles name their states, as
`examples/quarter-fold-steps.fold`'s "Step 2: folded in half" does, or give
the next instruction, as a run's do.

A caption is wrapped at word boundaries to the width on the page of the box
every figure is centred in, the same for every figure, so a folded figure's
caption is no narrower than the sheet's. Nothing here can measure the font,
so a line's width is estimated at 0.55 of the type size a character, a
little wide, so that a line breaks early rather than late. Nothing is ever
cut short: a word longer than a line keeps a line of its own and runs past
it, and a font wider than the estimate can run past it too. Under each row
of figures is a band of page units tall enough for its longest caption, so
with no `--height` the page is as tall as its rows need, which can be
shorter than the 400 of a page without captions as well as taller, and with
one the figures shrink until the bands fit.

Each figure also carries the arrows of the step that starts from it, and here
a run says something its file cannot. A file's two frames show where paper
went, and not whether it was folded towards the reader or away, so
`render --steps --arrows` draws every head solid. A run kept a
[move record](glossary.md#fold-sequences) of each move as the author wrote
it, so its page draws the helmet's three folds `in front` with the solid head
of a valley, and the blintz's four corners, folded `behind`, with the hollow
half head of a mountain, and its last step with the hollow head of an unfold.
The same records give each fold's fold-here line, the dashed line along where
it folds, drawn along the line the record turned its paper about. Two frames
can find such a line only in a crease the next frame adds, and the helmet's
folds and the blintz's lie along creases their sheets already have, so they
add none; a record keeps the line whether or not the move creased it.
A [pre-crease](glossary.md#origami) is the case two frames cannot draw an arrow
for: folded and laid flat again, its paper ends where it began, so every point
of its two states is in the same place and comparing them finds no motion,
only the crease it leaves. Its record kept the surface its fold reached, so the page draws
one arc from the paper the fold moves to where it lands, with the fold's head
at the far end and the hollow unfold head at its tail, the mark books draw for
"fold and unfold" (`test/fixtures/diagonal-precrease.foldseq` is the
smallest).
The rest of what a book prints beside each figure comes one mark at a time
([usage.md](usage.md#run) lists what is still missing). The crane does not get
far:

```console
$ senbazuru run examples/traditional-crane.foldseq
senbazuru: examples/traditional-crane.foldseq:23:3: step 4 (square-base): a macro move cannot be run yet
   |
23 |   collapse at centre keeping [corner south-east, corner north-west] flat until 180°
   |   ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
```

Of its 28 steps, the runner makes the first three, two pairs of
[pre-creases](glossary.md#origami) and a turn-over, and refuses the fourth,
which [collapses](glossary.md#origami) the creased square into a square
[base](glossary.md#origami): a macro move, one that turns several creases at
once, and the runner makes none yet. Refused there, `run` writes nothing. The
crane is there to show the language can write down a whole model first, and
the rest of it waits on macro moves, on the words that choose which layers of
folded paper a fold moves, and on five moves the language has no word for yet.
Its four `repeat`s, each an earlier step turned half way about the centre,
would run today (`repeat` does, mirrored or turned), but each repeats a step
that waits on one of those.
[usage.md](usage.md#run) has the flags.

## Fold-material experiment

`stack run senbazuru-material-study -- build/fold-material` generates a single fold
and two perpendicular folds, with sharp and rounded variants plus a before/after
length and contact correction. It produces a rotatable viewer, baseline SVG previews,
indexed OBJ and FOLD surfaces for each recorded checkpoint, material-length
measurements and solver progress. Open
`build/fold-material/index.html`. The [study guide](../study/fold-material/README.md)
explains how to run and inspect it. The corrected double fold meets both its
edge-length and packet-order targets. The viewer also reports crossings in
unfinished iterations. A separate [crease and panel energy experiment](notes/crease-and-panel-energy.md)
now adds illustrative bending stiffness and crease-angle preferences to these
two packets. Run `stack run senbazuru-material-study -- --bending build/fold-material`
and open `build/fold-material/bending.html` to compare a known single-fold
equilibrium and the double fold with softer/stiffer panels. It checks lengths,
connectivity and known packet order independently of the angular energy.
The same page now includes diagonal and kite equilibria through the
[shared-crease adapter](notes/crease-identity-through-refinement.md). Their
preferred angles are explicit controls, separate from the starting pose;
source crease ids survive subdivision. Every saved state has independent
triangle crossing and layer-order diagnostics, but these open-surface solves
have no contact force. The [opposing-flap control](notes/ordered-flap-contact.md)
adds correction for supplied directional panel orders. Both flaps prefer 150°,
which makes them cross; contact causes the resulting angles to differ from
those preferences. The comparison uses an unconstrained endpoint on the left
and a corrected endpoint on the right, both found from the same starting pose.
A small numerical clearance separates unjoined panels while shared creases
remain connected. Independent diagnostics check the corrected mesh.
A [reference-pose discovery control](notes/reference-contact-discovery.md) now
learns the overlapping panels' order without an authored pair list. It keeps
that order fixed while rescanning later shapes; new overlaps must already have
an order implied by the reference. Its endpoint matches explicit orders on the
same pose. Ambiguous, crossed or insufficient reference geometry is reported.
The [first-contact control](notes/first-contact-history.md) adds a recorded
approach whose flap projections initially do not overlap. Its angle-defined
poses establish a new order at their first separated overlap; earlier orders
survive separation and re-contact. The viewer exposes these poses separately
from numerical correction. A failed observation leaves history unchanged.
The [hinge-sweep check](notes/hinge-sweep-contact.md) now covers each of those
four rigid approach rotations over its entire angular interval. Its rejected
full-turn example returns to a valid endpoint but crosses the other flap along
the way. Collision witnesses and exhausted work limits both block observation;
raw pose observations and numerical correction still have no motion check.
The [curled-panel control](notes/local-panel-contact.md) now corrects contact
inside one uncreased panel. Local triangle requirements distinguish its
returning end from its starting end; their shared panel id remains unchanged.
Passive bending prefers flatness, while separate experimental controls impose
a curl. The comparison has three crossing pairs without correction and none
at the corrected endpoint. The contacts are supplied explicitly along a fixed
model direction; this does not discover general self-contact.
The [local discovery control](notes/local-contact-discovery.md) removes the
pair list, using nearby overlaps in a separated reference. Flat reference
patches share partners across triangulation diagonals; source panels stay
unchanged. The learned order remains fixed, and a new pair reaching contact
without reference evidence is refused. Selecting the reference and contact
direction still requires a caller.
The [growing-history control](notes/growing-local-contact-history.md) handles
new separated encounters during correction. It retains only accepted trials'
new orders and carries them across the solver's penalty stages. The finer
sixteen-span strip then settles with ten learned relationships; its fixed
reference stalls. The gallery exposes the learning pose, and the final shape
passes all 496 independent triangle-pair checks. The numerical path between
observations is still unchecked in that mode.
The [numerical-correction check](notes/checking-numerical-corrections.md) bounds
whole straight vertex paths with exact arithmetic. Its new gallery control
shows a diagonal-fold shortcut whose endpoints pass but whose interior meets
paper. A safe strip-opening solve settles with every correction checked; the
closing solve reports its measured outcome: it stalls in the recorded local
run, but can converge on another numerical platform.
These numerical paths can stretch triangles, so passing them does not establish
a physical folding sequence.
The [rejection audit](notes/rejected-bending-trials.md) separates lack of energy
decrease from contact-history refusals, actual crossings and unresolved bounds.
The recorded closing route is limited mainly by energy/contact evaluation;
a tiny newly overlapping shadow can suddenly add a finite reversed-order
penalty. Exhausted line searches now end their stage, retaining the same checked
endpoint without repeating identical work; rejected witnesses never become
accepted geometry or learned contact. A separate
[directional-distance barrier](notes/directional-contact-distance.md) now acts
before a retained layer order becomes invalid, even when triangle shadows do
not overlap. Its closing and opening controls settle in the recorded run,
with the original material, endpoint order and accepted-path checks. The gallery
keeps the old strict mode alongside it. The activation range is numerical;
partners still need separated reference encounters, and retained directional
orders remain narrower than general self-contact.
The [saved matched-energy analysis](notes/matched-energy-locations.md) locates
passive bending costs across four meshes without solving again. It keeps
added and removed material edges separate: even a shared edge can measure a
turn over different neighboring triangles after refinement. Fresh endpoint
checks and unchanged FOLD copies bind the maps to the stored shapes; the
accounting does not establish a continuous energy density or material convergence.
The [prescribed comparison](notes/prescribed-uneven-bends.md) puts known bends
on those same four meshes, with no optimizer. Missing boundary intervals and
averaging across the bend's start account for their energy differences.
Full-length segments and exact curve samples have the same angular costs,
but only the former preserve the material edge lengths. These diagnostic
references do not keep the old outer grips or explain all the solved-shape
energy difference.
The [held-reference follow-up](notes/prescribed-held-bend.md) reaches the
original inner and outer grips. Full-length polygons need a small geometric
fit, changing curvature and arc length per mesh. They pass the length and
known-contact checks, but remain prescribed shapes rather than equilibria.
The common smooth reference still gains 10.74% passive cost under interior
refinement; fitting the grips gives an 11.98% change with different shapes.
Keeping both comparisons avoids attributing every energy change to material
behavior. The [smooth-transition control](notes/smooth-held-bend.md) then
removes curvature jumps at both joins. Its fitted gap grows to 17.50%, as the
same grips require a shorter, more concentrated bend. Yet the fine common-curve
approximation is closer to its own analytic cost. A gap between two meshes
alone therefore cannot establish accuracy or select a sufficient mesh.

The [fixed-reference ladder](notes/fixed-bend-refinement.md) keeps both common
curves unchanged while halving material spacing through five meshes. At 1,024
triangles, circular/smooth cost errors against their analytic integrals fall
to 1.19% / 0.12%. This clarifies why a larger initial mesh gap need not mean
slower eventual convergence. Sampled edge shortening and full-length grip drift
remain explicit; this numerical comparison does not establish a usable mesh
for arbitrary crane shapes. Run `--bend-refinement` for the gallery.

The [equal-budget placement study](notes/transition-refinement.md) gives
intervals near the two curvature joins four times the refinement priority.
This fixed rule improves analytic-cost accuracy on both curves: at 1,024
triangles, circular error falls from 1.19% to 0.59%, and smooth error from
0.12% to 0.096%. Full-length grip drift generally increases because the middle
of the bend receives fewer triangles. Whole-material shape comparisons include
locations present in only one mesh, so matching vertices cannot hide the
difference. Run `--transition-refinement`; the result does not select an optimal
mesh, solve equilibrium or relax the material criteria.

The [whole-bend comparison](notes/whole-bend-refinement.md) gives the curved
middle the same priority as the joins. At 1,024 triangles, smooth cost error
falls to 0.031%, and both sampled curves meet the unchanged length cap.
Full-length outer-grip drifts fall to 2.41e-7 / 3.10e-7 sheet lengths. Circular
cost error is 0.89%, however, versus 0.59% with the join windows: the best
geometric approximation need not have the best angular cost. Run `--whole-bend`
for the three-way gallery. All shapes remain prescribed diagnostics.

The [held-panel comparison](notes/held-panel-equilibrium.md) lets both panels
settle from the common smooth curve on 128- and 256-triangle uniform and
whole-bend grids. Original grips and flat passive rest angles stay fixed;
the reference curve is a starting guess, not a preferred final shape. Run
`--held-equilibrium` to inspect convergence, material/contact acceptance and
separate costs. Whole-material differences include all triangle-overlap corners,
since the solved panels may vary across width. This is an opt-in four-case
experiment, not a new mesh policy or a checked flexible motion.

The [saved-cost map](notes/held-bending-costs.md) explains where the remaining
6.49% and 8.31% refinement differences sit. Costs at the held boundary fall;
increases in the free paper dominate. Run `--held-costs` with the saved
`held-equilibrium/` directory to inspect both panels without another solve.
Added and removed edges stay visible, and raw angles are shown alongside
angles divided by material spacing: smaller triangles can turn less at each
edge while representing more total bending.

The [stopping confirmation](notes/held-endpoint-confirmation.md) then restarts
only the two finer endpoints, asking for a ten-times smaller full proposed
movement. They settle in four and three additional iterations; passive costs
change by less than 0.00001%. The 6.49% / 8.31% mesh differences remain.
`--held-confirmation` keeps the original archives and paper checks, separating
numerical stopping from mesh refinement. A local stopping test still does not
prove that the solver found the globally lowest cost.

The [256 → 512 refinement](notes/held-panel-refinement.md) keeps width fixed
and confirms both finer endpoints at the same tighter stop. Both pass the
paper checks and shape target; passive changes shrink to 3.75% / 3.78%.
However, the equal-budget layouts still differ by 10.36%, and length-penalty
costs rise. Run `--held-refinement` with the saved `held-confirmation/` directory
to inspect both kinds of difference. Neither a passing passive-cost target nor
a small total-cost change establishes independence from triangle placement.

The [equal-budget cost maps](notes/held-layout-costs.md) then locate the
10.36% layout gap without another solve. At 512 triangles, 98.32% lies in the
free paper: lower transverse costs are partly offset by higher diagonal costs.
Most extra length penalty also lies there, but the worst relative length error
is on a short edge immediately outside the grip. Run `--held-layout-costs`
with the saved `held-refinement/` directory to inspect both cost maps and
rankings. Their co-location does not establish causation or select a better mesh.

The [current material priority](notes/illustration-material-priority.md) is a
plausible, controllable illustration. Energy convergence remains diagnostic;
connected material, lengths, declared crease controls, accepted solves and
contact/order checks remain required. Visual review uses the intended drawing
size and cameras, including meaningful exposed layers. This direction couples
a small body patch to both wing roots. Further cost refinement is deferred
until it affects the picture or the reliability of those controls.

The [first coupled body specimen](notes/coupled-body-patch.md) keeps sixteen
panels around both wing roots and leaves the extracted boundary free. Its coarse
5° and 10° endpoints pass lengths/contact but remain unsettled; subdividing the
5° case also fails geometry. `--body-patch` preserves these failures, including
checkpoints and labelled wire views. Neither an attached neck/tail response nor
an opened whole crane is established.

Arbitrary folded-surface mechanics, finite thickness and general collision
handling remain open. Solver checkpoints
have no SVG preview because the study painter would hide intermediate crossings. This experiment does not change
`render` or `export`.

The [fish and bird bases](../examples/README.md#fish-and-bird-bases-opening-and-reshaping-flaps)
introduce opening and reshaping flaps: a rabbit-ear
fold gathers a pointed flap, while a petal fold lifts one and narrows its sides.
The previews include separated layers to inspect each stack. Those separations
are drawing offsets. The study viewer has fifteen **Fish base** states:
gather the first ear, then hold it nearly closed while gathering the second.
Four linked crease angles per ear preserve the material; the original
[angle derivation](notes/rabbit-ear-motion.md) and
[two-ear construction](notes/two-rabbit-ears.md) explain the geometry and checks.
Select **Bird base** for sixteen states beginning with a square base. The first
petal lifts while its sides close and two existing folds open out; then the
second petal folds on the underside while the first stays fixed. The final
state presses both flat to match the existing bird-base endpoint.
[The first-petal construction](notes/petal-fold-motion.md) derives the linked
angles; [the two-petal sequence](notes/two-petals.md) explains the opposing
motions and their contact checks. General continuous collision certification
remains future work.

The bird study also crosses into the main renderer as
`examples/bird-base-sequence.fold`. Run
`stack run -- render examples/bird-base-sequence.fold --steps --columns 4 --view iso --width 1000 --height 1000 -o bird-steps.svg`
for all sixteen states at one scale. `--view bottom` follows the second petal
from underneath. Each frame keeps the original rigid panels and checked
coplanar order; no WebGL depth offset or triangle subdivision is needed by SVG.
The [projected visibility note](notes/projected-panel-visibility.md) explains
how open panels reuse the flat renderer's clipping.

## Saved body-patch checkpoints

The [body-patch audit](notes/body-patch-checkpoints.md) remeasures fifty saved
positions without solving again. Its gallery locates length and contact defects
on the folded patch and original sheet, and separates numerical penalties from
crease/panel costs. The initial guess already has reversed layers; the coarse
run eventually repairs geometry while the refined run remains invalid. Sparse
checkpoints cannot establish equilibrium or certify the route. See
[the command and required archive](usage.md#saved-body-patch-checkpoints).


## Refining a recovered body shape

The [recovered subdivision](notes/recovered-body-subdivision.md) starts from
valid coarse geometry. It inserts midpoints into the current triangles rather
than restarting the old strained opening guess. New vertices share the old
triangles' planes, so refinement initially preserves the shape exactly.
Material and physical creases stay tied to the original sheet.

Everything after the subdivision in this section reads its saved archive, and
records runs made before #566's fix to the contact clip (2026-10-21). An archive
made since takes its first quarter step one correction earlier, and the
galleries that follow refuse it
([usage](usage.md#recovered-body-subdivision), owner decision 60).

The [opt-in command](usage.md#recovered-body-subdivision) permits one bounded
continuation only if the seed passes geometry. It retains full proposals as
well as shortened line-search steps: a tiny accepted correction alone cannot
establish equilibrium. The fixed-camera gallery keeps the failed original fine
control and all geometry limits. This remains a free-boundary specimen, with
neither surrounding crane loads nor a certified deformation route.

The [saved contact diagnosis](notes/body-contact-diagnosis.md) explains why that
continuation can reduce cost while developing shallow crossings. All three
affected pairs have contact samples at their negative gaps. The crossing check
measures whole-triangle straddling and intersection length; the order check
measures height inside their common outline. The gallery magnifies both saved
states without moving paper and keeps every gap in a table. Its
[command](usage.md#saved-body-contact-diagnosis) performs no new solve.

The [saved correction replay](notes/body-correction-replay.md) now tests whether
shortening that direction preserves geometry as well as reducing cost. At
1/32 one crossing remains; 1/64 passes every unchanged check and lowers total
cost by 0.177505%. Its tiny motion cannot establish equilibrium. The
[read-only command](usage.md#saved-body-correction-replay) exports all fractions,
original controls and matched magnified views.
The [bounded continuation](notes/body-geometry-continuation.md) now applies
both gates to subsequent corrections. Seven tiny moves lower cost 0.226368%
before pair 22–63 blocks the eighth search; all retained geometry passes, but
full-proposal convergence fails. The [opt-in command](usage.md#geometry-gated-body-continuation)
keeps every proposal and refusal. The result calls for a direction that respects
the limiting contact, rather than further shortening the same search.

The [contact-aware direction](notes/body-contact-direction.md) now guards
pair 22–63 before the search. Its 1/128 trial lowers cost 0.085385% and passes
all unchanged geometry checks. Both ordinary controls remain blocked. At
1/64, the guarded pair passes but neighboring pair 14–55 crosses. The
[comparison command](usage.md#one-contact-aware-body-correction) keeps every
trial and both controls. This is a useful local correction, still far from
equilibrium and too small to make a visible opening.

The [two-pair comparison](notes/body-contact-pairs.md) now guards both contacts
from that saved shape. A 1/8 trial lowers total cost 1.256878%, with all the
same geometry gates passing. A third pair, 46–70, blocks 1/4. The selected
movement is below 0.086 drawing pixels and full-proposal convergence still
fails. The [command](usage.md#two-contact-pairs-in-one-body-correction) keeps
both previous controls and the one-pair result, with separate views of each
contact. This is still one correction of a body patch, not a settled crane
opening or a certified flexible folding route.

The [third-pair experiment](notes/body-third-contact.md) adds 46–70 at that
same shape. Its four inequalities are already satisfied by the local
prediction, so they exert no force: the direction stays exactly the same.
At 1/4 the prediction improves the smallest gap, but the actual displaced
triangles cross. The [gallery command](usage.md#a-third-contact-pair-at-the-saved-body-shape)
compares those gaps alongside all earlier controls. The usable step remains
1/8; this motivates updating the local prediction after each valid short
correction, while retaining the independent geometry gate.

The [short continuation](notes/body-short-corrections.md) refreshes those
predictions after each retained shape. Ten corrections pass the same checks,
but total displacement is only 0.112 drawing pixels and late fractions shrink
to 1/32,768 against pair 46–70. The full proposed movement remains far above
equilibrium. The [gallery command](usage.md#short-body-corrections-with-refreshed-guards)
keeps all 310 trials separate from the retained chain, including an almost
motionless second correction and temporary crossings at other pairs. The next
inspection uses these saved shapes before changing contact constraints again.


The [final saved inspection](notes/body-final-contact.md) locates the last
refusal at vertex 27. It lies outside triangle 70's projected outline and
crosses the extended plane's distance threshold. Meanwhile the guarded gap,
measured at a corner inside the overlap, improves. The
[gallery command](usage.md#inspect-the-final-saved-body-contact-refusal) marks
both locations and magnifies the tiny threshold margin in a separate chart.
It reuses saved positions and changes no tolerance or correction policy.


[Adding one moving-plane guard](notes/body-plane-guard.md) removes the predicted
worsening at vertex 27 while retaining the original material equations and
twelve overlap guards. The usable fraction grows from 1/32768 to 1/256, but
actual movement is only 0.00216 drawing pixels. The plane's finite movement
still makes 1/128 fail at 46–70, despite a nearly unchanged linear prediction.
The [comparison gallery](usage.md#compare-one-additional-body-plane-guard) keeps
both controls, every trial and all unchanged geometry and cost checks visible.
This explicit guard outside the triangle is a local experiment, not a general
contact policy or an accepted body opening.


[Accounting for the finite distance loss](notes/body-plane-loss.md) shows why
that linear prediction misses: the plane turns while the vertex moves relative
to its centroid. Their interaction contributes about 98% of the missed loss
at 1/128. Doubling the fraction nearly quadruples that loss, and a second-order
estimate closely matches the saved distance. The
[gallery](usage.md#explain-the-saved-plane-distance-loss) preserves both directions,
all original decisions and paper drawings; only numerical charts are new.
This inspection runs no solve and changes no acceptance threshold.


[One small restoration](notes/body-contact-restoration.md) now recovers that
finite loss at the saved 1/128 trial. It moves vertices at most `3.07e-12`
sheet lengths and passes the original geometry, overlap-guard and cost checks.
The [gallery](usage.md#restore-one-saved-body-trial) retains the saved 1/256 and
refused 1/128 controls. The repair improves numerical feasibility without a
visible shape change; it does not make the body settled or its motion checked.

[One fresh direction after repair](notes/body-fresh-direction.md) starts with
those saved corrected vertices. It rebuilds the material equations and the same
contact guards, then tests the full direction and thirty halvings against that
one start. This asks whether repaired contact permits another material
correction; it keeps that question separate from a settled body opening or a
checked path. The [gallery command](usage.md#compute-one-fresh-direction-after-the-saved-repair)
is opt-in and retains every diagnostic fraction.

[Repairing the fresh refused trial](notes/body-fresh-restoration.md) repeats the
same minimum-movement calculation after that direction has been refreshed.
Its target is the repaired start of the fresh direction, rather than the older
attempt-ten start. The [gallery command](usage.md#repair-the-fresh-directions-saved-refused-trial)
keeps both controls and checks all retained/refreshed guards and actual geometry
and cost. No further material solve or correction loop runs.

[Ten corrections with contact repair](notes/body-restoration-loop.md) test
whether the two individual repairs can support a chain of material corrections.
Three selected trials need repair; every retained shape passes the unchanged
geometry and cost checks. The total cost falls 1.72%, but net movement is only
0.165 drawing pixels and the full proposal remains above equilibrium. The
last larger trial crosses another pair, 55–93, while its 1/128 fraction passes.
The gallery separates each original trial, one repair and the retained shape;
it does not turn numerical backtracking into a folding animation.

[Inspecting that 55–93 refusal](notes/body-contact-55-93.md) identifies vertex
30 crossing plane 93's tolerance outside the finite triangle. The actual
overlap gaps worsen too, and their derivatives accurately predict that loss.
Hypothetical guards would reject both saved fractions because “do not worsen
a negative gap” is stricter than accepting a gap within tolerance. The
[inspection](usage.md#inspect-the-saved-5593-refusal) copies saved paper and
annotates the pair without another solve or any changed acceptance decision.

[Adding those six overlap guards](notes/body-fourth-pair.md) computes one
matched direction from the same saved start. It accepts 1/8 without repair,
compared with the control's 1/128, and lowers cost by 0.390833% while preserving
all actual geometry checks. Movement is still only 0.040922 drawing pixels;
this is progress in contact handling rather than a settled body opening.
The larger 1/4 trial is now refused at 14–55, which already has overlap guards.
The [comparison gallery](usage.md#compare-six-additional-body-overlap-guards)
keeps both directions' visited raw trials and repairs, separate energy costs,
and shared paper/contact views.


[Inspecting the guarded 14–55 refusal](notes/body-contact-14-55.md) finds a
different trigger: both triangles already straddle each other's planes, but
the finite intersection grows past the crossing-length threshold. Corner 0's
guard predicts almost no gap loss; its actual error grows roughly fourfold
when the correction doubles. The derivative checks agree, pointing to the
remaining error of the local linear approximation. The gallery locates the
corner and preserves all saved paper views and acceptance decisions. No new
solve or repair runs; the refused intersection is below 0.0001 drawing pixels.

[One overlap repair](notes/body-overlap-restoration.md) recovers that corner's
starting gap and clears the crossing with less than 0.00000002 pixel movement.
Lengths, holds, actual contact and descent from the original starting cost pass.
The candidate is still refused: two original guards and one refreshed guard
at neighboring 55–93 fail. The gallery shows all four shapes, every guard and
separate costs. This motivates one joint repair that protects neighboring
contacts, not another continuation or a change to tolerances.
