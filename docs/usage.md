# Using senbazuru

Building it, running it, and every option the four commands take. For what the
commands are *for*, start at the [README](../README.md); for the format they
read, [fold-primer.md](fold-primer.md).

## Building

Requires [Stack](https://docs.haskellstack.org/). The project pins Stackage
`lts-22.44` (GHC 9.6.7).

```bash
stack build
stack test
make check      # formatting, lint and tests: everything CI should run
```

`stack.yaml` sets `system-ghc: true`, so Stack reuses a GHC 9.6.7 already on
your `PATH` rather than downloading its own. If you would rather Stack managed
the compiler, delete that line.

CI runs the full suite with four workers for explicitly independent material
specs, split between two jobs: the tests of ten seconds or more, which sit in
a group named `slow`, run in a job of their own, so that the job every push
waits on is quicker. `stack test` and `make check` run both halves at once. To
use CI's settings locally:

```bash
stack test --test-arguments="--jobs=4 --print-slow-items=20 +RTS -N4 -RTS"
make test-fast   # the same, with --skip /slow/: CI's "build and test" job
make test-slow   # the same, with --match /slow/: CI's "slow tests" job
```

`--jobs` limits simultaneous parallelizable examples; `-N4` lets the Haskell
runtime use four CPUs. Both are needed for CPU-heavy tests. Ordinary `stack test` keeps
one worker. File-writing and golden tests remain serial; long opt-in study
galleries still require their own commands. For a serial timing comparison,
use `--jobs=1` and `-N1` together. See
[the CI timing note](notes/parallel-material-tests.md) for measurements.

## Running it

```
senbazuru render FILE [-o OUT.svg] [OPTIONS]
senbazuru export FILE [-o OUT.glb] [OPTIONS]
senbazuru check  FILE [--frame N] [--tolerance DEG]
senbazuru info   FILE [--fold] [--layer-budget N]
senbazuru crease FILE --from X,Y --to X,Y (--mountain|--valley|--flat|--unassigned)
                      [--folded] [--frame N] [-o OUT.fold]
senbazuru fold   FILE [--frame N] [--stacking N[,N...]] [--layer-budget N] [-o OUT.fold]
senbazuru run    SOURCE [-o OUT.fold|OUT.svg|OUT.glb] [OPTIONS]
senbazuru run    SOURCE --check
```

Working from source, reach the executable in any of three ways:

```bash
stack run -- render FILE.fold              # everything after -- goes to senbazuru
stack exec -- senbazuru render FILE.fold   # after a stack build
make install                               # puts senbazuru on your PATH
```

The bare `--` matters. Without it, Stack reads `--view` and the rest as options
of its own and complains about them.

## The files it reads

Every command but `run` takes any of three formats, chosen by the file's
extension:

| Extension | What it is |
| --- | --- |
| `.fold` | [FOLD](https://github.com/edemaine/FOLD), and anything with an extension senbazuru does not recognise |
| `.cp` | The crease patterns Orihime and [Oriedita](https://github.com/oriedita/oriedita) write: one crease to a line of text |
| `.opx` | The crease patterns [ORIPA](https://github.com/oripa/oripa) writes: the same, in XML |

A fourth kind, `.foldseq`, is a [fold sequence](glossary.md#fold-sequences)
source: the steps that fold a model, not a crease pattern. Only
[`run`](#run) reads one, and every other command refuses it by its extension
and says to use `run`, where it used to fail as bad JSON.

```bash
stack run -- render examples/bird-base.cp -o bird-base.svg
stack run -- check  examples/bird-base.cp
```

The last two are crease patterns and nothing else. Neither format can store a
face, a fold angle or a second frame — but the first two of those are not
losses senbazuru has to live with. The faces are determined by the creases and
are traced from them, and a fold angle follows from a mountain or a valley, so
`--fold` and `export` work on a `.cp` as they do on a `.fold`:

```bash
stack run -- render examples/bird-base.cp --fold -o bird-base-folded.svg
```

What a single frame really cannot give you is a *sequence*: `--arrows` and
`--steps` succeed and draw the pattern, but neither adds anything to it, since
both work by comparing one frame with the next.

One thing this does not change is the flat picture. `render` on a pattern that
records no faces draws a wireframe, as it always has, and filling it is not a
matter of switching the tracing on: some drawings cannot be traced however much
is worked out — a crease that stops in the middle of the paper has no face
round it — and they still have to draw. So the fill follows the file, and
folding does not.

Both formats measure `y` downwards, as the Java editors that write them draw
it, and senbazuru turns that the right way up on the way in. That is a
correction rather than a preference — see
[notes/cp-and-opx.md](notes/cp-and-opx.md) — and it means a pattern read from a
`.cp` is upside down compared with the same `.cp` put through Oriedita's own
FOLD export.

Two things a segment list can describe that a crease pattern cannot, and that
the reader passes through as it finds them: two creases that cross with no
vertex where they meet, and the same crease listed twice.

The first is no longer a problem. `--fold` and `export` cut the creases at the
points where they meet before working out the faces, so a pattern drawn with
crossings folds like any other; `check` still reads it as drawn, so it has one
fewer vertex to look at than the picture suggests — the same under-reporting a
`.fold` file drawn that way gets. The second is refused, naming both creases:
along the stretch two creases share there are two answers to how the paper
folds, and neither is ours to pick.

Output is always FOLD, SVG or glTF. senbazuru does not write `.cp` or `.opx`,
because writing one would silently drop whatever the document held that the
format cannot say.

## `render`

| Option | Meaning |
| --- | --- |
| `-o, --output FILE` | Write to a file instead of stdout |
| `--frame N` | Which frame to render (default `0`, the key frame) |
| `--width`, `--height` | Page size in points (default `400`) |
| `--margin` | Blank border in points (default `16`) |
| `--view NAME` | Viewing angle: `top`, `bottom`, `iso`, `front`, `side`. Defaults to `top` for crease patterns and flat-folded models, `iso` for anything with relief |
| `--rotate DEG` | Turn the drawing anticlockwise on the page (default `0`). A folded model lands whichever way up its crease pattern was drawn, and nothing in the file says which way up it should be read — the traditional crane comes out upside down, so its picture in the README is drawn with `--rotate 180` |
| `--transparent` | Omit the white background rectangle |
| `--hide-flat` | Do not draw flat (`F`) or unassigned (`U`) creases |
| `--no-fill` | Draw every crease and fill nothing: a wireframe. Also the way to render a file whose layers cannot be stacked, since nothing then needs to know which is on top |
| `--fold` | Fold the crease pattern along its fold angles and draw the result |
| `--arrows` | Draw the fold that takes this frame to the next one. When the next frame has creases this one lacks, as a run's states do, the file must say where each vertex lay on the unfolded sheet (`senbazuru:material_coords`, which a run writes), or be a crease pattern lying flat, whose positions are that sheet; otherwise it is refused |
| `--steps` | Lay every frame out as one numbered page of figures, at one scale. A frame's `frame_title` is never drawn under its figure: a file cannot say whether its titles name the state they sit on or give the next step's instruction, as a run's do |
| `--columns N` | Figures across the page, with `--steps` (default `3`) |
| `--stacking N[,N...]` | Which layer order to draw, when a model has several: one index per component that has a choice, in the order `info --fold` lists them (default: the first of each) |
| `--layer-budget N` | How many guesses the layer solver may make in one component before giving up (default `1000`) |
| `--offset PT` | Draw a folded model's layers this far apart on the page, so a stack that lands on one spot reads as a stack (default `0`, off). Buried sheets are drawn finer than the model, so a small step still reads |
| `--fan` | Draw a flat folded model *fanned* ([glossary](glossary.md#origami)): each corner of its paper moved toward the page's lower left, 1.5 page units for each sheet lying over it and at most 6 sheets, so the layers under the top one show while every fold stays one line. Goes with `--fold`, a folded `--frame`, and `--steps` |

Some combinations are refused rather than quietly resolved, because they
describe different pictures: `--steps` with `--frame`, with `--fold`, or with
`--stacking`; `--fold` with `--arrows`; `--arrows` with `--offset`, since an
arrow is drawn at the coordinates the paper actually has and `--offset` draws
every sheet a step away from those; and `--fan` with a nonzero `--offset`, since
they are two ways of showing the layers and one drawing cannot be both.

`--fan` never refuses a figure. One it cannot fan is drawn as it is without the
flag: a crease pattern, paper that is not flat, a model seen edge on, one with
no layer order, a twist, whose flaps lie in a circle with no bottom one, one
with a face that is not convex, and one whose visible outline follows no edge
of the file. So is a figure with a face the page would draw inside out. A
corner's move is a length on the page whatever the figure's size, so on a
small enough figure it carries a corner past the others and the face's outline
runs the other way round or crosses itself; such a figure is drawn unfanned,
whole, and on a page of `--steps` the others still fan. A larger `--width` and
`--height` bring the fan back.

That is the only size the flag checks. A figure with no such face is fanned
however small it is, and a model a few units across, fanned by moves of up to
9, is a smear: `--fan` on a 40 by 40 page is not a useful picture. And a move
is not part of what the page is fitted to, so a corner can be drawn up to 6.4
units outside the paper's own box, down and to the left. The default
`--margin` of 16 has room for that; a margin under 7 clips the fan. Under `--no-fill` the flag
does nothing, since a wireframe asks for no layer order and a fan is the layer
order drawn. The reasoning and the measurements are in
[notes/fan-faults.md](notes/fan-faults.md).

`--steps` with `--view front` or `--view side` draws flat paper edge on, each
figure a line with no height, and on a page of more than one row the rows
then land on top of one another: rows are spaced by the figures' height, and
there is none ([#647](https://github.com/avalonalex/senbazuru/issues/647)).
`--columns N`, with N at least the number of frames, puts every figure in one
row. A run's page (`run -o x.svg`) with any caption does not overprint, since
captions put a band below every row.

`--offset` is the one flag that needs the layers rather than merely using them,
so four things are worth knowing about it.

**How big to make it.** The buried sheets are drawn at 0.35pt against the
model's 1 to 1.6, so even a step of a point or two separates them; the limit is
the page rather than the ink. A model a handful of layers deep takes 4 to 6
comfortably. A deep one — the crane is 32 layers — wants a small step and a wide
margin, and is dense whatever you choose, because it really does have 32 layers.
[tour.md](tour.md#how-many-layers-is-too-many) says what printed books do
instead.

**It never changes the size of the drawing.** The page is fitted to the paper,
and opening a stack does not shrink the model to make room, so a large step on a
model that already fills the page runs off it. The answers are a wider
`--margin`, a bigger `--width`, or a smaller step.

**It does nothing under `--no-fill`**, which is the escape hatch that asks no
questions about layers at all.

**It refuses a model whose layers run in a circle** — a twist — because stepping
them apart needs one order for the whole model and there is none. The ordinary
picture of one still draws fine.

## `export`

Writes one frame as a 3D model, in glTF's binary form (`.glb`), which opens in
Blender, three.js, and the built-in viewers on macOS and Windows. The frame is
chosen the way `render` chooses it, and none of the page options apply — a
model has no page.

| Option | Meaning |
| --- | --- |
| `-o, --output FILE` | Write to a file instead of stdout |
| `--frame N` | Which frame to export (default `0`) |
| `--fold` | Fold the crease pattern along its fold angles and export the result |
| `--stacking N[,N...]` | Which layer order to use, as for `render` |
| `--layer-budget N` | As for `render` |
| `--all-layers` | Export only the complete sheet for inspection; touching layers may flicker |

The default GLB has two selectable scenes. **Visible paper** removes buried
coplanar regions (overlapping paper in the same plane), on both sides, so a
standard viewer can show the exposed paper without depth ties. **Complete
paper** retains every panel. Neither scene moves a layer or opens a gap at a
crease. Both use the same two paper colours as SVG. Viewers that show only the
default scene open Visible paper; use `--all-layers` to open the complete sheet
in such a viewer.

The visible scene uses supplied `faceOrders`, or the existing layer solver for
a whole flat-folded model. An open model with ambiguous coplanar overlaps needs
explicit orders; `--all-layers` remains available for inspection. Cyclic
interleavings such as the pinwheel are supported. Invalid face references and
contradictory pair orders are still errors. Panels must be convex; the visible
scene also requires them to be planar. This is visibility, not a new contact or
collision certificate.

Graphics corners and triangles retain their original material vertex/panel
references in `extras`; the complete topology and supplied layer relationships
are included too. See [the export note](notes/visible-paper-mesh.md) for the
metadata layout and [the preview](../study/gltf/README.md) for a scene selector.
The old `--thickness` display-spacing option has been removed. Physical
thickness remains optional surface metadata and causes no displacement.

Wing spreading and body inflation remain future goals. The
[connected-surface plan](notes/connected-paper-surface.md) describes the
material constraints and opening controls they need.

Library callers can pass `Origami.Surface` to `surfaceDiagram` and
`renderSurfaceGlb`. A surface produced from folding retains its original-sheet
coordinates; a standalone folded file leaves missing material coordinates
unknown. Stored physical thickness is not used by either renderer as a display
offset or by the current contact checks. Shared refinement currently requires
convex planar panels with nondegenerate triangles in their first-corner fan;
it does not triangulate arbitrary concave or curved panels.

Separate pieces at a cut need distinct vertex ids. Refinement refuses a `C`
edge still shared by two panels rather than welding its new midpoints.

`surfaceFromFrame` recognises the study's `senbazuru:material_coords` extension;
`materialFrame` writes it when original-sheet coordinates are known. This map
survives an explicit material export/reload. Physical thickness and directional
requirements are not yet serialised to FOLD.

### Checked flap motion

`Origami.Flap.prepareFlap` takes a crease id, its moving incident face, signed
travel in degrees and the result of `foldFrameWith`. Use ids from that result's
`foldedPattern`, which includes any vertices/faces created by cutting crossings.
`checkFlap defaultSweepSettings` returns an opaque `CheckedFlap` only if the
whole rotation clears the interval contact check. `flapAt checked progress`
supplies a shared surface for progress from 0 to 1, derived from crease angles
with the stationary side fixed. SVG and glTF consume that same surface.

Run the reproducible driver from the repository root:

```bash
stack run senbazuru-material-study -- --flap build/fold-material
npm install --prefix build/fold-material/checked-flap --no-audit --no-fund three@0.186.0
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/fold-material
```

Open [the checked flap demo](http://127.0.0.1:8000/flap.html). Its SVG/FOLD files
need no JavaScript dependencies; the 3D viewer uses the local Three.js install.
`checked-flap/` contains seven SVG/FOLD sequences, twenty-eight GLBs with both
scenes, and `checks.json` with interval counts, length errors, layer orders
and rejected full turns. The sequence folds one third of the square onto the
middle third, lifts both layers together through 90°, then lowers them. The
upper layer's free edge reaches the lifting crease exactly; its corners keep
their distinct material ids. An opposing flap blocks an
attempted full revolution of a two-layer stack. The single fold and its
reopening remain, alongside the original short 105°–121° opposing-flap route.

This supports a fixed hinge separating a rigid flap from stationary paper, with
convex planar panels. A flat touching endpoint is supported when a half-turn
or shorter approach stays on one side of a stationary plane containing the
hinge. Its `faceOrders` record that side. At a touching start, any supplied
orders must agree with departure; if absent, departure selects the unknown
order. Coplanar layers that move together, or both stay still, retain their
supplied orders throughout the motion. Each overlapping pair needs an explicit
nonzero order, and contradictory orders are refused even when the stack is
upright. Other stale orders are discarded. An unjoined edge may rest on the
hinge when its declared partner supplies the shared boundary and the turning
interior stays on one side of the stationary plane. Sliding contact,
unsupported hinge seams, turns requiring different hinge axes, and
exhausted interval work are refused.
The check uses
zero-thickness geometry normalized to sheet scale, with floating-point bounds
and numerical guards, including a `1.42e-14` allowance for rounded endpoint
coplanarity and free hinge boundaries. This does not establish exact separation
below that scale.
A contact parameter is a witness, not the first impact
time. There is no general flap CLI verb or route planning yet. See
[the operation note](notes/checked-flap-operation.md),
[the endpoint rule](notes/flat-flap-endpoints.md),
[moving touching layers](notes/moving-touching-layers.md) and
[free edges on a hinge](notes/free-edges-on-a-hinge.md).

### Checked blintz sequence

A blintz base folds the square's four corners to its centre. The gallery runs
`blintz.foldseq`, the blintz as a [fold sequence](glossary.md#fold-sequences):
four complete folds, then reopening the first corner, five checked turns. Each
move inherits the accepted endpoint's angles and layer orders, and the anchor,
the central square, stays still throughout; the run checks every join for an
unintended change of position. See [the handoff note](notes/chaining-checked-folds.md).

```bash
stack run senbazuru-material-study -- --blintz build/fold-material
npm install --prefix build/fold-material/checked-flap --no-audit --no-fund three@0.186.0
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/fold-material
```

Open [the blintz instructions](http://127.0.0.1:8000/blintz.html). The viewer
shares the existing checked-flap Three.js installation. `checked-blintz/`
contains an eleven-figure SVG, its material FOLD sequence, eleven GLBs with
visible/complete scenes, and `checks.json` with whole-turn interval counts,
angles, layer orders and sampled length errors. The SVG has one camera and
scale. It looks from below the source fixture's xy plane, at 45°, so its
mountain folds come towards the viewer and the resting flaps remain visible.
Figure 9 completes the base; figures 10–11 reopen its first corner.

Each figure between two states is a turn halfway, drawn from the checked turn
its move's record carries, since a run writes only each step's end. The same
numerical scope and refusals as the single-flap operation apply to each
complete turn.

### Checked helmet sequence

A helmet base folds a square diagonally in half, then brings both corners
of the doubled triangle to its opposite tip. The gallery runs
`helmet.foldseq`, the helmet base as a
[fold sequence](glossary.md#fold-sequences). Each corner turns two touching
layers together. The runner finds every crease segment on the physical hinge
from the one fold line the source names, and turns them together with
`prepareFlapToward`. The segments must separate the moving faces from the
fixed ones and lie on one line in the current folded shape. The first segment
defines the signed travel, and other segments receive the angle signs required
by their stationary faces' orientation. `prepareFlapToward` takes a size of
turn and `TowardPlusZ` or `TowardMinusZ` in place of that sign: the way the
moving paper beside the hinge sets off, whether it lies flat beyond the hinge
or is already folded over. It reads the sign from which way up the moving face
beside each segment lies. Those faces must lie flat and all on one side of the
hinge line, or the turn is refused rather than guessed;
[the direction note](notes/turning-towards-a-side.md) gives the reasons.
`prepareFlapAlong` is the same turn given a signed travel, which the runner
uses to turn a move back for `unfold`.

```bash
stack run senbazuru-material-study -- --helmet build/fold-material
npm install --prefix build/fold-material/checked-flap --no-audit --no-fund three@0.186.0
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/fold-material
```

Open [the helmet instructions](http://127.0.0.1:8000/helmet.html).
`checked-helmet/` contains seven illustrated states as SVG, material FOLD and
GLBs with visible/complete scenes, plus angles, layer orders and measurements
in `checks.json`. The camera looks from the tip side at 45° above the paper.
All three turns pass the continuous hinge-sweep check and carry their accepted
poses and orders into the next move. The moves are the sequence's, not
planned, and the checks keep floating-point numerical guards. The runner finds
both creases a corner fold's one line names, and a hinge whose creases lie on
different axes is refused, not solved. See [the hinge note](notes/aligned-crease-hinges.md).

### Checked crane-wing movement

The crane study adds a crease across the wing containing the original sheet's
`(0,1)` corner, then lowers the wing through 90°. The crease lies at the
wing's root, the line from the base of the neck to the base of the tail,
found by rule (owner decisions 34 and 35); there the wing is four layers deep,
and all of them turn together. The other wing, neck, tail and
body stay fixed. The complete turn passes the continuous contact check;
turning the other way is refused by the starting layer order.
The chosen order tucks the tail between the body layers on both sides; the
fixture's default order exposes its root on one side. See
[choosing the intended stacking](notes/several-stackings.md).

```bash
stack run senbazuru-material-study -- --crane build/fold-material
npm install --prefix build/fold-material/checked-flap --no-audit --no-fund three@0.186.0
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/fold-material
```

Open [the crane-wing demonstration](http://127.0.0.1:8000/crane.html).
`checked-crane/` contains four illustrations at 0°, 30°, 60° and 90°, a material
FOLD sequence, four GLBs with visible/complete scenes, and `checks.json` with
angles, orders, length errors and the rejected direction. The SVG page uses
one camera and scale. These are selected poses from a continuously checked
route, not a contact test limited to those four poses.

The wing starts against the other wing and the body's core. The moving interior
must stay strictly on one side of the plane it starts on throughout the turn, and its
departure must agree with the initial order. No paper is displaced or joined
across the touching layers. See [the contact note](notes/a-wing-resting-on-paper.md).
This fixture recipe does not check the preceding construction of the crane,
return the wing to its flat resting surface, move the second wing or expand
the body. It is a rigid, zero-thickness movement with floating-point numerical
guards, not a flexible-paper solve. The curved wing profile and compatible
body opening are the follow-up mesh study in
[#195](https://github.com/avalonalex/senbazuru/issues/195).

### Controlled wing bending

Hold a triangular sheet's wide root and move a small grip near its tip. The
free paper settles under passive bending resistance and material-length
penalties. The grip angle controls the held region's orientation; there are
no material creases in this experiment.

```bash
stack run senbazuru-material-study -- --wing-bending build/fold-material
npm install --prefix build/fold-material/checked-flap --no-audit --no-fund three@0.186.0
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/fold-material
```

Open [the controlled bending study](http://127.0.0.1:8000/wing-bending.html).
`wing-bending/` contains nine wing and three strip FOLD/GLB pairs, SVG
comparisons and `checks.json`, with each shape's
[paper screen](glossary.md#this-project). An 8-division shape's false creases
one level finer are those of the same grip solved at 16 divisions, its mesh
with every triangle split into four, where that solve counts as the shape
[made again](glossary.md#this-project) (owner decisions 29 and 31); the table says how
far apart the two are, or that the solve does not count. The 16- and
24-division shapes have no such solve. Nor do the strips: each holds its
first and last span, which shorten as spans are added, so no two strips are
one [control](glossary.md#this-project). Their finer level is not measured
(owner decision 27). A strip, drawn only in 3D, has no floor in a picture. Select 8, 16 or 24 mesh divisions to compare
flat, 20-degree and 40-degree grip placements. Every SVG comparison has one
camera and scale. The table compares length error, exact held positions,
bending energy, convergence and independent endpoint contact. The known strip
benchmark checks the same solver against an independently constructed shape.

This is one uncreased, zero-thickness sheet with illustrative stiffness,
not the crane fixture. Subdivision edges are joins, with no added crease
strokes. There is no contact correction in these solves; the finished shapes
are checked independently. Numerical iterations can stretch paper and are not
physical motion, so the three grip states have no continuous-motion certificate.
A separate [two-layer experiment](#two-held-touching-layers) adds contact forces.
Compatible crane-body freedom and realistic spreading remain in #195. See [the experiment and refinement measurements](notes/held-wing-bending.md).

### Two held touching layers

```bash
stack run senbazuru-material-study -- --wing-layers build/fold-material
```

Use the same local server and Three.js installation as the controlled bending
page, then open [the two-layer study](http://127.0.0.1:8000/wing-layers.html).
A diamond folded in half has two distinct material layers joined only at its
root crease. Exact root and tip grips shape both layers; a declared order
permits touching and separation while penalizing penetration.

The page compares flat, 20-degree and 40-degree grips at eight divisions, an
initially penetrating guess and a lifted upper grip. Accepted shapes have
SVG/FOLD/GLB exports in `wing-layers/`, and every control's
[paper screen](glossary.md#this-project) is in `checks.json`. The flat and
40-degree bends, and the 40-degree bend whose upper layer starts inside the
lower, which is the same [control](glossary.md#this-project), take the same grip solved at
16 divisions as their finer level where that solve counts as the shape
[made again](glossary.md#this-project) (owner decisions 29 and 31). Every other
control's false creases one level finer are not measured (owner decision
27). A control that is not accepted is drawn in no picture,
so it has no floor in a picture. The 40-degree bend also runs at 16 and
24 divisions, with a shared-camera comparison in `refinement.svg` and material
position/energy changes in `checks.json`. Only converged shapes passing the
independent endpoint checks appear in the model selector. Each run records its
last equilibrium check when available: original-system linear residual,
threshold and full proposed movement. The incompatible grip is a bounded
diagnostic with eight iterations per penalty stage; regular controls allow
100. Unaccepted runs retain diagnostic FOLD geometry. Generation can take
several minutes.

The complete sheet and stable-view glTF scenes use the same positions and
material identities. These zero-thickness, static shapes do not establish a
physical motion, finite-thickness behavior, friction or a connected crane
body. Refinement now converges with coupled preconditioning; the measured
shape and energy still vary with mesh size. See [the resolution comparison](notes/coupled-touching-layer-solve.md).

### Spreading one connected crane wing

```bash
stack run senbazuru-material-study -- --crane-spreading build/fold-material
```

Use the same local server and Three.js installation as the wing-bending page,
then open [the connected crane study](http://127.0.0.1:8000/crane-spreading.html).
The full crane remains one sheet. Its body, other wing and tucked tail are
held exactly. The selected wing turns from its root, the line from the base of
the neck to the base of the tail, found by the root rule (`--flap-root`, owner
decisions 34 and 35). Its base, between its widest point and the root, is held
at 30 degrees; its tip grip, the mesh vertices within the last eighth of its length, is held at either
30 degrees (rigid baseline) or 50 degrees (curved wing). The paper between can
bend.

`crane-spreading/` contains complete material FOLDs, SVG comparisons, accepted
GLBs and `checks.json`, which holds each control's
[paper screen](glossary.md#this-project). A solved pose's false creases one
level finer are not measured (owner decision 27), and its body core, held,
has no readings. The 50-degree grip runs at two refinements, with the
same physical held strips, but the finer one has 4,324 triangles, not four
times 1,188: it is not the coarser mesh split into four, so it cannot count as
the curved grip made again (owner decision 29). At the wing's root both
refinements converge, and the page compares them; the gallery refuses to
publish if either is not accepted. The incompatible control pushes an upper grip
through its lower partner; its diagnostic FOLD is excluded from the model
selector. Regular controls allow twenty iterations per penalty stage; the
incompatible grip allows two. Generation took 345 to 356 CPU seconds in three
runs on 2026-10-21, about half of it the finer solve.

Acceptance checks material lengths, held positions, original crease angles,
all triangle contacts and retained source orders. The coplanar seam check uses
the same `1e-7` model-unit distance margin as normal contact; a narrower seam
sliver does not invent a layer order. No material vertices are welded or
positions offset for display. The GLB has both stable-view and complete-sheet
scenes. A fixed body suffices for this modest controlled bend; this does not
establish an unheld crane's shape or a continuous flexible path. See
[the measurements and next experiment](notes/spreading-connected-wing.md).

### Wing-root holds and material preferences

```bash
stack run senbazuru-material-study -- --crane-root build/fold-material
```

Open [the wing-root study](http://127.0.0.1:8000/crane-root.html) with the same
server and Three.js installation. Its controls share the 50-degree tip grip:
hold the root strip, release it, weaken its spring, prefer a flat root, and
release the four body panels immediately across the root. Any vertex shared
with other body panels stays held. Both sides of the root are subdivided.
The flat-preference control repeats at a finer resolution. The held and
flat-preference controls repeat with the wing hinged at the neck and tail
bases, the wing's root, rather than at y = 1/4. The gallery finds that line,
y = 0.37585, by the root rule below, not by hand. There the flat preference turns the
wing's base as one piece, at the angle a 16-solve search finds, and
`hinge-held.svg` and `hinge-flat.svg` draw each control at both hinges
([the note](notes/wing-hinged-at-the-neck.md)).

`crane-root/` contains full material FOLDs and per-control measurements, accepted
SVG/GLB shapes, a side-profile comparison and `checks.json`, with each
control's paper screen. A solved pose's false creases one level finer are not
measured (owner decision 27): the finer flat-preference control has 4,312
triangles, not four times 1,176, so it is not the coarser mesh split into four
and cannot count as that control made again (owner decision 29). The independent
checks preserve original creases and all source orders; root spring angles are
reported separately because a preference is not an exact hold. Failed controls
remain diagnostic FOLDs outside the accepted model selector. A physically valid
mesh whose stable-view export fails keeps a complete-sheet GLB and the rendering
error; it is excluded from the stable-view selector. The finer root control's
stable view used to fail that way
([#206](https://github.com/avalonalex/senbazuru/issues/206)) and now exports.
The SVG outline path also retains some
buried crease lines here; the stable 3D views show surface occlusion. Forty iterations
per penalty stage are allowed, or two for an intentionally crossed grip.
Body relaxation, the finer mesh and the base search at the neck and tail
bases can take several minutes each.

A flat rest angle still leaves a crease spring at the root; it does not turn
that line into uncreased panel material. These are illustrative static solves,
not measured paper stiffness or a certified spreading route. See
[the findings and remaining limitation](notes/wing-root-holds.md).

### Where a flap turns from

```bash
stack run senbazuru-material-study -- --flap-root build/fold-material
```

For each corner of the crane's sheet, find the root of the flap whose tip it
is, the line the flap turns from, and turn the flap about it; then, for the
wing, probe lines square to its axis from its tip inwards, creasing each
through every layer and turning the wing about it. `flap-root/checks.json`
records each root's ends, the paper that turns with the tip, and the turn or
the reason there is none. Both wings find their root at the neck and tail
bases; the neck and the tail are refused, because their roots lie between
the body's layers. A few minutes, most of it in the probes. See
[the note](notes/flap-roots.md).

### Crane pocket material map

The crane pocket map traces the same starting sheet before a coupled opening
solve:

```bash
stack run senbazuru-material-study -- --crane-pocket build/fold-material
```

Open [the pocket map](http://127.0.0.1:8000/crane-pocket.html) on the same server.
The page selects original-sheet regions and folded x-ray highlights, and lists
shared material interfaces separately from layer orders. `crane-pocket/map.json`
records every source edge's owners and proposed angle role. FOLD and GLB retain
the unchanged crane; no body opening, cavity volume or pressure is computed.
The core's perimeter is internal paper, not an exposed rim. See
[the map note](notes/crane-pocket-map.md).

### Selected body-crease preferences

```bash
stack run senbazuru-material-study -- --crane-body build/fold-material
```

Open [the body-angle study](http://127.0.0.1:8000/crane-body.html) on the same
server. The wing hinges at its root, found by rule. The original, weaker-spring
and 170-degree preference trials free the same eight root-neighbour panels with
the same tip grip. They select only the pocket map's candidate opening creases
beside those panels, 22 and 49 at the root, where y = 1/4 gave 21 and 46 (owner
decision 37). The central body core, other wing, neck and tail
stay held. Every solved mesh receives both the old strict-angle verdict and a
verdict allowing the selected angles to vary; neither changes a solved position.

Every trial turns the wing's base as one piece about the hinge. The fixed-body
reference prefers a flat hinge and searches for the base angle of least bending
energy; the other trials hold their base at that angle (owner decision 36). The
three free-patch trials are each solved again 1° either side, and are not
accepted if a side ends with less bending energy; the incompatible grip takes
the angle unchecked.

`crane-body/` contains per-trial FOLDs, signed angles by source crease segment,
all independent checks and an aggregate `checks.json`, with each trial's paper
screen. Only accepted endpoints
with a stable GLB enter the viewer; accepted complete-sheet exports remain
available when visibility fails. The fixed-body reference and incompatible
upper grip bound the comparison. Forty iterations per penalty stage are allowed
for ordinary controls; these released-body solves can take several minutes each.
The negative control allows two. See [the angle-policy note](notes/body-angle-preferences.md).

On every run the gallery also measures how far each trial's paper lies from
the fixed-body reference's at its farthest point: `heldComparison` in
`checks.json`, in sheet units, at 600 px per sheet unit and at the page's
drawing scale, and the last column of the page's comparison table. It is the
comparison owner decision 39 keeps, so that the
[quick tier](#one-spread-crane-body-held-the-quick-tier)'s held body stays
a label and not a change of shape. Only an accepted trial's distance answers
that; the incompatible grip's measures its forced grip. It compares endpoints
already solved, and adds no solve.

### Internal body-crease diagnosis

```bash
stack run senbazuru-material-study -- --crane-internal build/fold-material
```

Open [the internal-crease study](http://127.0.0.1:8000/crane-internal.html).
The wing hinges at its root, found by rule. The study takes every mountain
crease with both panels in the released body patch, also by rule (owner
decision 37): 28, 30, 55 and 57 at the root, where y = 1/4 gave 26 and 51.
It locates them on the original sheet and in a folded x-ray, then compares
holding their vertices with removing surrounding contact forces. The
independent whole-sheet check retains every source layer order.
Reduced-force controls remain diagnostics even if their geometry passes.
The fixed-body reference and an eighty-iteration continuation of the original
endpoint complete the comparison.

Every control turns the wing's base as one piece about the hinge. The
fixed-body reference prefers a flat hinge and searches for the base angle of
least bending energy, sixteen solves; every other control holds its base at
that angle (owner decision 36). The original and held-line controls are solved again
1° either side, refused if a side ends with less bending energy; the two that leave
out contact forces are never accepted, and keep it unchecked, as the continuation does.

These long static solves run outside the test suite. A single control can be
run as `--crane-internal CONTROL build/fold-material`, with `CONTROL` one of
`original`, `held`, `internal`, `held-internal`, `fixed`, or `continued`.
Each runs the fixed control's base search first, since every control's base
angle comes from it. `continued` reads `crane-internal/original.fold` in the
output directory; run `original` first. It keeps the final penalty weight
instead of restarting the softer stages. `original-short` limits each stage
to two iterations for profiling; it is not an acceptance control, and takes
the angle unchecked.

Per-trial JSON records iteration limits, endpoint checks, contact rows and
energy components for the first and last rejected corrections of each kind.
The endpoint and last rejected correction are saved as diagnostic FOLDs.
The gallery keeps failed meshes out of accepted-model views. No flexible
motion certificate is implied. See [the diagnostic findings](notes/internal-crease-diagnostic.md).

The complete gallery's `checks.json` also gives `heldComparison`: how far each
control's paper lies from the fixed-body reference's at its farthest point,
as `--crane-body` records it (owner decision 39). The page draws the crease
maps but none of the trials' endpoints, so it has no scale they are drawn at,
and the comparison is in sheet units and at 600 px per sheet unit. A single
control's run records no comparison.

### One spread crane, body held: the quick tier

```bash
stack run senbazuru-material-study -- --crane-quick build/fold-material
```

`crane-quick/` holds one crane with a wing spread from its root: `quick.fold`,
`quick.svg`, `quick.glb` and `checks.json`. Once the study is built, the command
takes under a minute on an Apple M1 Max, where each gallery above takes longer
([its cost](notes/quick-tier.md#what-it-costs)). It is the flat-preference
control at the wing's root, which holds the body still (owner decision 39).
The wing's base turns as one piece at the angle of least bending energy
within 5° of the turn the control's root starts at, to 0.5°; an answer at
an end of that range runs the full 15–45° search instead. The GLB's fidelity
record gives the geometry as `bent zero-thickness` and lists what was held:
the body, and the base at its angle. A stable view that cannot be built
falls back to `quick-complete.glb`.

Given FOLD endpoints that the galleries accepted, on the same mesh, it also
records how far its own lies from each, in pixels at its scale and at 600 per
sheet unit; a diagnostic FOLD would compare as readily, so pass accepted ones:

```bash
stack run senbazuru-material-study -- --crane-quick build/fold-material \
  build/fold-material/crane-body/original.fold build/fold-material/crane-internal/original.fold
```

See [the quick tier](notes/quick-tier.md).

### One nearly closed crease

```bash
stack run senbazuru-material-study -- --closed-crease build/fold-material
```

Open [the small crease experiment](http://127.0.0.1:8000/closed-crease.html).
Seven prescribed controls compare exact touching, opening, crossings and
reversed order on 32- and 64-triangle versions of the same connected sheet.
Side profiles use equal scales; the signed gap plot magnifies its vertical
axis explicitly. Length error, crease angles, raw force gaps and independent
contact reports accompany the exact profile reference. A microscopic crossing
passes the current tolerance check but remains labelled invalid.

The ordinary touching/opening controls have GLBs using the existing
`checked-flap/node_modules` viewer dependencies. Microscopic or invalid controls
retain diagnostic FOLDs and measurements without a misleading rounded GLB.
These shapes are not solved equilibria or certified motion.

To recheck the six retained crane diagnostics without repeating their solves:

```bash
stack run senbazuru-material-study -- --closed-crease --recheck-crane \
  build/fold-material/crane-internal build/fold-material
```

All six endpoint FOLDs must exist; missing or mismatched material is an error.
They are rebuilt at the hinge their gallery recorded in its `checks.json`; an
archive from before the gallery moved to the wing's root records none, and
was solved at y = 1/4.
Results go to `closed-crease/crane-recheck.json`; old reports stay intact.
See [the contact finding](notes/near-closed-crease.md).

### Contact correction beside a crease

```bash
stack run senbazuru-material-study -- --crease-correction build/fold-material
```

Open [the correction comparison](http://127.0.0.1:8000/crease-correction.html).
Five controls at 32 and 64 triangles hold the lower panel and the outer upper
strip while the remaining upper paper settles. Compare contact on/off,
touching and penetrating guesses, and an impossible hold. The corrected
upper need not keep identical cross sections across its width: an exact
triangle-based gap reference checks all of it against the fixed lower panel.

Before/after negative-gap plots enlarge their vertical scales independently.
Convergence, lengths, holds, crease angles and numerical contact acceptance
remain separate from the exact order result. All ten endpoints retain a
negative gap, including the six passing all numerical checks. They are
static diagnostics, not certified folded shapes or a checked motion.

The `crease-correction/` directory holds complete-sheet diagnostic FOLDs and
GLBs, plus exact fractions and bounded solver reports in `checks.json`.
The 3D iframe reuses `checked-flap/node_modules`; GLB coordinate rounding
cannot preserve the microscopic residuals. Use FOLD and measurements for
those. See [the finding](notes/contact-correction-at-a-crease.md).

### Requiring nonnegative crease contact

```bash
stack run senbazuru-material-study -- --crease-inequality build/fold-material
```

Open [the constraint comparison](http://127.0.0.1:8000/crease-inequality.html).
It reruns the same two-resolution penalty controls and constrains the three
compatible starts. All six constrained endpoints have nonnegative exact
lower/upper gaps while passing the original length, angle, hold and whole-sheet
contact checks. Incompatible holds are refused; contact-off stays a baseline.

Select a starting condition and resolution to compare measurements and
negative-gap plots. The initial feasibility repair is a separate numerical
guess, not a folding step. The `crease-inequality/` directory retains original,
penalty, repaired-start and constrained FOLDs/GLBs for successful runs, plus
`checks.json` with exact gaps, repairs and constrained-step diagnostics. Failed
holds have only original and penalty exports. The 3D iframe reuses
`checked-flap/node_modules`; GLB rounding cannot verify the microscopic gaps.

This requires the whole lower panel to stay fixed and a known layer order.
Exact clipping is shared by the constraints and repair; prescribed-profile
tests and the separate whole-sheet check provide additional verification.
No continuous physical motion is checked. See [the finding](notes/nonnegative-crease-contact.md).

### Bending both crease panels

```bash
stack run senbazuru-material-study -- --coupled-crease build/fold-material
```

Open [both panels bending](http://127.0.0.1:8000/coupled-crease.html). Only the
shared crease and both outer strips stay held. Select touching, ordinary or
tiny penetrating starts, an incompatible pair of held rows, or the unchanged
fixed-lower baseline. Each runs at 32 and 64 triangles.

Successful runs offer original, repaired-start and settled shapes; refusals
retain only their original guess. Lower and upper displacement plots share
one magnified scale across all stages of a run, measured from the unperturbed
bent reference. The repair amount is per side, upward on the upper panel and
downward on the lower. It is a numerical correction, not a folding step.

The `coupled-crease/` directory contains 26 complete material FOLDs, 26 GLBs,
52 movement SVGs and `checks.json` with per-step diagnostics and refinement
measurements. The 3D iframe reuses `checked-flap/node_modules`. GLB rounding
cannot verify microscopic gaps; use the FOLD coordinates and exact reports.

All six compatible two-panel endpoints pass lengths, angles, holds, numerical
whole-sheet contact and exact nonnegative lower/upper gaps. The symmetric
conditions leave them almost coincident without welding them. Matching
material positions still change with refinement. This requires known order
along z and both panels to remain height graphs over xy; it does not check
a continuous motion. See [the two-panel finding](notes/coupled-crease-contact.md).

### Giving crease panels unequal controls

```bash
stack run senbazuru-material-study -- --unequal-crease build/fold-material
```

Open [unequal panel controls](http://127.0.0.1:8000/unequal-crease.html).
Compare matched holds, an opened upper grip, an upper bend preference, the
same preference with contact disabled, and incompatible held rows at 32 and
64 triangles. A narrow strip beside the crease and each outer edge stay
held in every case, keeping the crease closed while both interiors respond.

The side drawing projects three material rows from each panel onto x/z with
equal axis scales. The gap plot magnifies all triangle-overlap corner gaps:
positive is separation, negative is crossing. Its scale stays fixed across
the stages of a control. These marks cover the width but do not measure
contact area. The response table compares matching material points with the
matched-holds endpoint; a separate comparison switches only contact on/off.

The `unequal-crease/` directory retains original, numerical-start and endpoint
FOLDs/GLBs plus plots and `checks.json`. A refused control has only its original
guess. The contact-off endpoint remains diagnostic even if its material solve
converges. Its starting guess is unchanged because that mode also disables
contact repairs. The 3D iframe reuses `checked-flap/node_modules`; exact gaps
refer to stored FOLD coordinates, not rounded GLB display positions.

These static checks preserve the original material, crease and contact
tolerances. They assume known order along z, and do not certify the flexible
path or establish mesh independence. See [the finding](notes/unequal-crease-controls.md).

### Refining the unequal panels

```bash
stack run senbazuru-material-study -- --unequal-refinement build/fold-material
```

Open [the refinement comparison](http://127.0.0.1:8000/unequal-refinement.html).
Length × width settings `1×1`, `2×1`, `4×1`, `1×2`, `2×2` refine the
folded side profile and its extrusion independently. They contain 32, 64,
128, 64 and 128 triangles. The held material regions and total upper bend
control strength stay unchanged. Each mesh has a matched reference, upper
bend preference and identical preference with contact disabled.

The additional map samples the same 40 × 40 projected locations on every
mesh. Teal means a nonnegative gap at most `1e-7` sheet lengths, ochre means
more separation, red means crossing, and gray means no common projection.
These samples describe regions; they neither measure exact contact area nor
replace the exact all-triangle overlap check. The table compares maximum
gaps, near-contact counts and bending energies, alongside matching material
positions. Unconverged endpoints remain explicitly diagnostic.

`unequal-refinement/` contains complete FOLDs, GLBs, side/gap/map SVGs and
`checks.json`, including solver stopping information. The same known-z-order,
static-endpoint and uncalibrated-material limitations apply. This more
expensive comparison is opt-in, separate from generating the entire gallery.
See [the refinement study](notes/unequal-crease-refinement.md).

### Measuring prescribed bends without optimization

```bash
stack run senbazuru-material-study -- --prescribed-bend build/fold-material
```

Open [the prescribed-bend comparison](http://127.0.0.1:8000/prescribed-bend.html)
with the existing gallery server. Four known shapes on eight existing meshes
separate passive material bending, the imposed upper-band preference and
length penalties. The weight selector re-evaluates the reported penalty; it
runs no solver. Both layers coincide, the central crease stays closed, and the
old grips are not imposed. Their displacement is explicitly reported.

`prescribed-bend/` retains 32 shared-scale profile SVGs, 32 material FOLDs and
32 detailed JSON files, plus `checks.json`. A sampled smooth cylinder has short
straight chords and fails the unchanged length cap even at `8×2`; it remains
a diagnostic. A companion polygon preserves edge lengths but only approximates
the cylinder. Neither is an equilibrium or a checked motion. No extra model
viewer dependencies or archived solves are needed. See [the measured formulas
and next experiment](notes/prescribed-bend-energy.md).

The same page also compares the existing band rule with an experimental rule
that attributes only the represented fraction of actual turn to a clipped
interval. **Inspect band at length** shows full and partial material intervals;
the JSON download retains both spring encodings and energy derivatives.
The candidate does not change solver defaults. Original shape, length, passive
energy and contact measurements remain unchanged. See [the boundary comparison](notes/band-boundary-fractions.md).

### Solving with both band-boundary rules

```bash
stack run senbazuru-material-study -- --boundary-solves build/fold-material
```

Open `boundary-solves.html` on the same local server. Twelve opt-in solves
compare original and fractional band turns at `2×1` and `2×2`, each with
matched holds, an upper bend band and contact disabled for comparison.
**Mesh + boundary rule** selects a run; the paired profiles always show its
solved endpoints, while **Show** selects a numerical stage in the main viewer.
Both energy rules are evaluated on each band endpoint. Contact-off and failed
endpoints stay diagnostic, with unchanged acceptance limits and no claim of a
continuous folding route. Original commands retain their previous rules.
See [the measured comparison](notes/fractional-band-solves.md).

### Length refinement under both band rules

```bash
stack run senbazuru-material-study -- --boundary-length build/fold-material
```

Open `boundary-length.html` on the same server. This runs twelve opt-in
solves on `2×1` and `4×1`, with both rules and the same three controls.
The width, held material regions, passive stiffness, length schedule, contact
policy and acceptance limits stay fixed. The target table compares each
rule's length doubling separately; paired contact maps use the same projected
locations and report category changes. Both maps and the rule-comparison
profiles always show solved endpoints, independently of **Show**. Failed and
contact-off endpoints remain diagnostic. This does not perform a tighter
solve or certify a flexible route. See [the length study](notes/fractional-band-length.md).

### Locating costs on saved endpoints

```bash
stack run senbazuru-material-study -- --bend-locations \
  build/fold-material/boundary-length build/fold-material
```

This reads the preceding study's `checks.json` and twelve `-after.fold` files;
run `--boundary-length` first only if those saved inputs are unavailable.
Open `bend-locations.html` on the same server. **Control**, **Rule**, **Panel**
and **Energy** select paired material maps, cumulative costs and fixed-region
tables. Turn profiles always show passive edges parallel to the original
crease, dividing each signed turn by its material spacing and retaining the
range across the width. All other edge costs remain in the totals and raw data.
The command rechecks material, holds, crease angles and contact, retains source
convergence, and refuses mismatched saved measurements. Contact-off or failed
endpoints remain diagnostic. It copies the inputs without changing coordinates
or running an optimizer. The maps do not prove a continuous route or satisfy
the refinement criteria; see [the measured locations](notes/bending-energy-locations.md).

### Refining only the strip outside the band

```bash
stack run senbazuru-material-study -- --outer-strip build/fold-material
```

Open `outer-strip.html` on the same server. This opt-in experiment runs 24
solves: four meshes, two band rules, and matched, loaded and contact-off controls.
The uniform meshes have 64 and 128 triangles. Adding only the material column
at `15/32` to coarse gives 72 triangles; removing it from fine gives 120.
Both panels change together; width, material holds, seed shape, physical band
loading and numerical policy stay fixed. On the uneven meshes, spring
coefficients use the actual neighboring strip widths; their supports are
reported explicitly.

The four cards and turn profiles always show solver endpoints. **Mesh** and
**Show** select one numerical state for the detailed checks, FOLD/GLB downloads,
region costs and optional 3D viewer. Missing endpoints are not compared, and
failed or contact-off endpoints cannot pass. Differences at matching vertices
do not bound all material points or certify a flexible motion. No new long
solve is added to the regular test suite. See [the outer-strip study](notes/outer-strip-refinement.md).

To continue only the two exhausted outer-strip endpoints at the same final
weight, keeping their original reports and positions:

```bash
stack run senbazuru-material-study -- --outer-continuation \
  build/fold-material/outer-strip build/fold-material
```

Open `outer-continuation.html`. **Case** compares the saved endpoint with its
continuation, and **State** selects the source, restart feasibility check or
new endpoint. Profiles share a camera and scale; gap plots share one magnified
scale within a case. Separate energies, full proposed movement and both
histories remain available. Only the starting coordinates change on restart;
material, holds, bending preferences, contact policy and all thresholds stay
fixed. Source mismatches are refused before solving; crossing or unfinished
results remain diagnostic. No continuous route or material convergence is
claimed. See [the continuation study](notes/outer-strip-continuation.md).

To locate the remaining matched-hold energy difference using the four saved
outer-strip meshes, without a new solve or contact repair:

```bash
stack run senbazuru-material-study -- --matched-energy \
  build/fold-material/outer-strip build/fold-material
```

Open `matched-energy.html`. **Comparison** and **Panel** select signed maps,
region/direction totals, cumulative costs and transverse angular rates. Maps
use material edge locations, compress panel width equally and share a scale
across all comparisons. Shared, added and removed springs are counted
separately; the full report retains coefficients, turns and each contribution.
Both rule-labelled matched archives must agree, and all four endpoints must
retain convergence and pass fresh checks against the authored material. Missing,
failed or mismatched inputs are refused. Source FOLDs and reports are copied
unchanged; output must not overlap the source directory. This is discrete
energy accounting, not a continuous energy density or evidence of material
convergence. See [the findings](notes/matched-energy-locations.md).

To evaluate known bends on those same four meshes, without optimization:

```bash
stack run senbazuru-material-study -- --uneven-bends build/fold-material
```

Open `uneven-bends.html`. **Shape** selects a cylinder or a bend beginning
at the held-strip boundary; **Construction** selects exact surface samples
or full-length straight segments. **Panel** and **Mesh** expose both layers
and each of the sixteen references. Profile, cumulative-energy and turning-rate
plots share scales. Interval formulas account for missing boundary costs and
transition averaging; FOLD and JSON retain every material edge and spring.
Sampled chords fail the unchanged length cap and remain labelled diagnostic.
Full-length references preserve material lengths but move matching vertices.
Neither construction imposes the original outer grips or represents an
equilibrium; grip displacements, length costs and known-order contact checks
are explicit. No saved endpoint is read or changed. See
[the prescribed comparison](notes/prescribed-uneven-bends.md).

To compare references reaching both original grip regions:

```bash
stack run senbazuru-material-study -- --held-bend build/fold-material
```

Open `held-bend.html`. **Construction** selects samples of a common smooth
arc-and-straight reference, full-length chords with explicit outer-grip drift,
or full-length polygons geometrically fitted to the original grips.
**Panel** and **Mesh** select each layer's costs and all twelve references.
Profiles and plots share scales; FOLD/JSON retain material identities, every
edge and spring, curve parameters and the geometric-fit history. Grip copies
are allowed only within `1e-14` of the target, with final material lengths
checked afterward. Passing geometry does not establish material equilibrium;
the fitted curves change per mesh. Samples failing the length cap and full-length
controls missing their grips stay diagnostic. No material optimizer or contact
repair runs. See [the findings](notes/prescribed-held-bend.md).

To compare the circular reference with continuously varying curvature:

```bash
stack run senbazuru-material-study -- --smooth-bend build/fold-material
```

Open `smooth-bend.html`. **Reference** switches between the original circle
and a fixed cubic tangent transition. Both use the same grips and material;
**Construction**, **Panel** and **Mesh** retain the preceding controls. The
overview compares refinement gaps and errors against each common curve's
analytic cost. A curvature plot exposes the shorter, more concentrated smooth
bend. Both families export fresh results under `smooth-bend/`; existing
archives are not rewritten. This geometric fit does not find equilibrium or
establish that smoothness makes a coarse mesh sufficient. See
[the comparison](notes/smooth-held-bend.md).

To measure approximation error against the same fixed curves:

```bash
stack run senbazuru-material-study -- --bend-refinement build/fold-material
```

Open `bend-refinement.html`. Five nested meshes run from 64 to 1,024 triangles;
the earlier uneven 120-triangle mesh stays a separate reference point. Select
the curve, sampled/full-length construction, panel and mesh. All plots share
scales; percentages against analytic costs are separate from successive-mesh
changes. The command writes 24 FOLDs, 25 JSON files and 28 SVGs under
`bend-refinement/`, preserving prior galleries. Samples retain chord shortening;
full-length segments retain outer-grip drift. No per-mesh fit or material solve
runs. See [the refinement note](notes/fixed-bend-refinement.md).

To compare uniform spacing with more triangles near the two curvature joins:

```bash
stack run senbazuru-material-study -- --transition-refinement build/fold-material
```

Open `transition-refinement.html`. Both layouts start from the same coarse
mesh and match five triangle budgets through 1,024 triangles. Select the fixed
curve, sampled/full-length construction, panel and budget. Common-scale error
plots and column locations accompany side-by-side profiles, grip drift, edge
errors and a whole-material shape comparison. The fixed placement rule reads
only transition locations, never measured energy. The command writes 40 FOLDs,
41 JSON files and 54 SVGs under `transition-refinement/`, preserving prior
galleries. No per-mesh fit, grip copying, contact repair or equilibrium solve
runs. Improved cost accuracy can accompany greater grip drift; the controls
remain diagnostic. See [the findings](notes/transition-refinement.md).

To compare refinement across the complete curved region with both earlier
placements at equal triangle counts:

```bash
stack run senbazuru-material-study -- --whole-bend build/fold-material
```

Open `whole-bend.html`. Three profiles share one scale; select the fixed curve,
construction, panel and budget. The page shows cost errors, actual column
locations, edge errors, grip drift and all three whole-material pairwise
differences. The new rule uses density four across the bend and one outside,
without a fit, grip copy, repair or material solve. It writes 60 FOLDs, 61 JSON
files and 74 SVGs under `whole-bend/`; previous archives remain unchanged.
Whole-bend placement improves geometry, but the join windows still estimate
the circular cost more accurately. See [the note](notes/whole-bend-refinement.md).

### Comparing held-panel equilibria

```bash
stack run senbazuru-material-study -- --held-equilibrium build/fold-material
```

Open `held-equilibrium.html`. This opt-in experiment runs four solves: uniform
and whole-bend placement at 128 and 256 triangles, starting from the same smooth
curve and retaining the original grips. It uses the existing six length-weight
stages with 40 iterations per stage. It preserves shortened sampled edges as
an initial diagnostic, then lets both panels move between their grips.

The page separates solver convergence from static paper acceptance, compares
opening and individual costs, and measures differences across every material
triangle overlap. Numerical states are not folding steps. FOLD files, complete
sheet GLBs, JSON histories and side/gap SVGs live under `held-equilibrium/`.
The optional 3D panel reuses the local Three.js installation described for
[checked flap motion](#checked-flap-motion); the measurements and SVGs need no
npm dependency. There is no width refinement, tighter-solve confirmation or
new material/contact policy. See [the findings](notes/held-panel-equilibrium.md).

### Locating held-panel bending costs

```bash
stack run senbazuru-material-study -- --held-costs \
  build/fold-material/held-equilibrium build/fold-material
```

Open `held-costs.html`. This reads the four saved endpoints; it runs no solver
or contact repair. It refuses changed fixture/policy metadata, incomplete
convergence histories and mismatched measurements before writing any output.
Fresh material, hold,
crease-angle and contact checks accompany the copied source report and
byte-identical FOLDs. Source and output directories must not overlap.

Select either refinement or either equal-budget layout comparison, then a
panel. Signed maps, midpoint sums, cumulative costs, raw transverse angles and
angle/spacing plots share scales across all eight selections. Tables retain
added and removed springs and every edge direction. Fixed/free bins classify
spring midpoints, not physical energy density. The output includes 52 SVGs,
four complete-paper GLBs and detailed JSON under `held-costs/`; prior assets
remain unchanged. There is no new convergence claim or changed acceptance
criterion. See [the findings](notes/held-bending-costs.md).

Confirm only the two saved 256-triangle endpoints at a tighter movement stop:

```bash
stack run senbazuru-material-study -- --held-confirmation \
  build/fold-material/held-equilibrium build/fold-material
```

Open `held-confirmation.html`. Both continuations allow at most 40 additional
iterations at length weight `1e10`, changing only the full repaired proposal
stop from `1e-7` to `1e-8`. All four source archives must validate before any
output or solve; overlapping source/output directories are refused. Original
FOLD/report bytes are retained under `held-confirmation/`. A refusal or
unsettled endpoint remains diagnostic. The 128-triangle cases are remeasured,
not solved. Paper checks, contact policy and stiffness remain unchanged.

The gallery compares original, restart-repair and continued states, separate
costs, material displacement and fixed-bin contributions. Both endpoints settle
with negligible extra motion; the original refinement differences remain.
The eight complete-sheet GLBs use the existing `checked-flap/node_modules`
viewer dependency. Neither the numerical iterates nor the fine-to-coarse
comparison certify a folding route or a global minimum. See
[the stopping confirmation](notes/held-endpoint-confirmation.md).


Compare those confirmed endpoints with two new 512-triangle solves:

```bash
stack run senbazuru-material-study -- --held-refinement \
  build/fold-material/held-confirmation build/fold-material
```

Open `held-refinement.html`. Both layouts retain two width strips, the original
material and exact grips. Each uses the original six-stage length schedule,
then, only if converged and paper-valid, a bounded final-weight confirmation
at `1e-8`. Each stage allows at most 40 iterations. The 256-triangle inputs
are validated and remeasured before any writes or solves; overlapping input
and output directories are refused. Their FOLD bytes and source report are
copied unchanged into `held-refinement/`.

The gallery retains starting, repaired, six-stage and confirmation states as
available, including diagnostic failures. Shared-scale profiles, complete-sheet
GLBs, exact gaps, separate costs and fixed-bin maps compare 256 → 512 and
both layouts at each size. Solver convergence and paper checks determine
eligibility, separately from the shape/cost refinement targets. The costly
solves remain opt-in; CI exercises fixture and archive contracts. The existing
`checked-flap/node_modules` installation supplies the viewer. See
[the refinement results](notes/held-panel-refinement.md). This changes no
production solver policy and certifies no continuous flexible route.


Locate the remaining layout gap using the saved 256/512 endpoints:

```bash
stack run senbazuru-material-study -- --held-layout-costs \
  build/fold-material/held-refinement build/fold-material
```

Open `held-layout-costs.html`. This runs no optimizer or contact repair. Both
source formats must retain their original policies and confirmed histories,
and all four meshes are remeasured before any output. Changed measurements
and overlapping source/output paths are refused. The gallery keeps exact FOLD
copies, source reports, four complete-sheet GLBs and 28 SVGs under
`held-layout-costs/`; it needs no additional browser dependency.

Both panel selectors compare uniform → whole bend at the same triangle count.
Signed maps, cumulative costs and distance/direction tables use separate common
scales for passive bending and length penalties. Added/removed edges remain
visible; shared crease length edges count once. Separate rankings show largest
absolute-error costs and worst relative errors. No threshold or convergence
claim changes. See [the measured locations](notes/held-layout-costs.md).


The [current study milestone](notes/illustration-material-priority.md) prioritizes
plausible crane illustrations and controlled wing/body opening. The commands
above retain their original numerical verdicts; a failed energy-refinement
target stays visible as research evidence. It no longer blocks the illustration
milestone, whose endpoint paper/solver checks and explicit visual review remain
required. No existing failed geometry or unresolved exposed-layer comparison
is automatically accepted.


`stack run senbazuru-material-study -- --body-patch build/fold-material`
writes `body-patch.html`: the central body and both wing collars with a free
outer boundary. The closed reference passes; coarse 5°/10° controls pass geometry
but remain unsettled, and the refined 5° control fails lengths/contact. Failed
endpoints retain FOLD, measurements and solver checkpoints, with explicitly
labelled wire views instead of accepted paper. This is an extracted specimen,
not a whole-crane opening or a flexible motion certificate. See [the bounded
comparison](notes/coupled-body-patch.md).

### Comparing paper at illustration scale

```bash
stack run senbazuru-material-study -- --illustration-refinement \
  build/fold-material/band-refinement-8x2 build/fold-material
```

This postprocesses the saved `checks.json` and nine endpoint FOLD files from
the 8×2 study below. It rechecks geometry and generates SVGs without running
another material solve. Serve the output directory over HTTP and open
[the illustration comparison](http://127.0.0.1:8000/illustration-refinement.html).
The standalone page needs no npm install or 3D viewer dependencies.

Four cameras compare length and width refinement at exactly 600 pixels per
sheet unit, using a provisional two-pixel budget. Switch between paper,
silhouette, visible crease and source-layer views; the overlay marks sampled
differences beyond the budget. Magnification is labelled and does not change
the measurements. “Check all views” runs the pixel audit in the browser;
its JSON can be downloaded or read in the page. Separate lower/upper masks
avoid compositing one layer over the other. Polygon area and maximum vertical
span measure exposure before rasterization; span is not normal strip thickness.
“Audit this comparison on 12 grids” tests three sampling densities and four
offsets, with coverage and outlier counts included in the JSON. Any layer
failure retains review status; incomplete audits cannot confer a pass. See
[the thin-layer investigation](notes/thin-layer-visibility.md).

The geometric table also bounds distance between the filled exposed regions
in both directions, before rounding or sampling. A budget-straddling interval
stays unresolved; a geometric pass never waives a pixel failure. Witness SVGs
join a source point to its nearest target point. A large distance can come
from a tiny remote fragment, rather than a large material displacement. The
JSON includes unrounded polygons, witnesses and termination reasons; see
[the distance study](notes/exposed-layer-distance.md). Missing source files require
generating the earlier study first; this command never starts it implicitly.

The area table measures exposure farther than two pixels from its counterpart
in each direction. It reports source area, outside-area bounds and unclassified
area; JSON also retains split counts and termination. The precision target is
0.00001 px² unclassified, with at most 100,000 splits per direction. A work cap
leaves its interval visible. This is measurement accuracy, not an acceptance
waiver: small area never overrides distance, pixel or material/contact checks.
See [the area study](notes/exposed-area-budget.md).

“Locate the exposed-area difference” shows the contributing regions at 1× beside
32× details. The two shortcut buttons open the above/low-angle length cases;
layer, direction and tile selectors cover the other comparisons. Red is
definitely outside, amber is unclassified. Purple tile frames are optional
navigation aids, not measured area. Each 16×16-pixel tile becomes a 512-pixel
detail plus margins, rendered from unrounded coordinates. These scales stay
fixed when the ordinary inspection zoom changes. Links retain standalone SVGs
and raw contributing triangles; see [the location study](notes/exposed-area-highlights.md).

Paper validity, illustration suitability and material convergence are separate.
Crossing controls remain ineligible and unresolved visibility gets no graded
fallback. Half-pixel mask sampling can miss smaller features, so inspect the
drawings as well as the numbers. See [the study](notes/illustration-scale-refinement.md).
The fast mask regressions run with `make study-js-check` (Node.js 20 or later)
and are included in `make check` and CI.

### The 8 by 2 refinement decision

```bash
stack run senbazuru-material-study -- --band-refinement-8x2 build/fold-material
```

Open [the 8×2 comparison](http://127.0.0.1:8000/band-refinement-8x2.html).
Matched, distributed-band and band contact-off controls run on `4×2`, `8×1`
and `8×2` (256, 256 and 512 triangles). Every run keeps the common six-stage
length schedule through `1e10`, progressive contact exchange, forty iterations
per stage, physical controls and endpoint acceptance caps.

Twenty-seven complete FOLD/GLB states, 81 SVG plots and `checks.json` retain
accepted and failed endpoints. A separate table compares length and width
refinement against the study's 0.1% position, 5% opening and 5% separate-energy
targets. Near-zero references show absolute changes; invalid endpoints cannot
satisfy study targets. Inspect contact maps too. A tighter-solve confirmation
remains a separate requirement; these static experiments do not establish
calibrated material properties or a continuous flexible route. Earlier
commands remain unchanged. This opt-in viewer reuses
`checked-flap/node_modules`; see [the study](notes/band-refinement-8x2.md).

### One more band length doubling

```bash
stack run senbazuru-material-study -- --band-refinement-8 build/fold-material
```

Open [the 8×1 band comparison](http://127.0.0.1:8000/band-refinement-8.html).
Matched holds, the distributed-band preference and its contact-off control
are each solved on `2×1`, `4×1` and `8×1` (64, 128 and 256 triangles).
All nine runs use the same six length weights through `1e10`, progressive
contact exchange and forty iterations per stage. Width, material, holds,
loading and every acceptance cap stay fixed. Earlier commands are unchanged.

The twenty-seven complete FOLD/GLB states, 81 SVG plots and `checks.json`
retain numerical and physical acceptance separately, including crossing or
unconverged diagnostics. Compare matching positions, exact gap extrema,
fixed-grid contact samples and passive/control energies across both length
doublings. These static, known-order controls use illustrative material
parameters; acceptance alone does not establish shape convergence or a
continuous flexible route. This expensive command is opt-in, and its viewer
reuses `checked-flap/node_modules`. See
[the study](notes/band-refinement-8.md) for measurements and the next step.

### Refining the band with one common solver policy

```bash
stack run senbazuru-material-study -- --combined-band-refinement build/fold-material
```

Open [the combined band grid](http://127.0.0.1:8000/combined-band-refinement.html).
All six length × width meshes (`1×1`, `2×1`, `4×1`, `1×2`, `2×2`, `4×2`)
use progressive contact exchange and length weights `1e2`, `1e4`, `1e6`,
`1e8`, `1e9`, `1e10`, with forty iterations per stage. Each has matched holds,
three-line and distributed-band preferences, and contact-off versions of both
loads. Material, held regions, loading and acceptance caps are unchanged.
Earlier commands retain their original numerical policies and results.

The opt-in run exports ninety FOLD/GLB states, 270 SVG plots and `checks.json`
with step histories, matching-material comparisons, fixed-grid gap samples,
and separate passive/control energies. Numerical convergence is reported
separately from physical acceptance; crossing contact-off endpoints remain
diagnostics. The 3D view reuses `checked-flap/node_modules`. These are static
states with known z order and illustrative material parameters, not a
continuously checked flexible route or proof of mesh independence. See
[the study](notes/combined-band-refinement.md) for the measured results.

### Enforcing lengths in the fine band controls

```bash
stack run senbazuru-material-study -- --band-length build/fold-material
```

Open [the fine-band length comparison](http://127.0.0.1:8000/band-length.html).
It compares `4×1` and `4×2` schedules ending at `1e9` or `1e10`, with matched
holds and the distributed preference with contact disabled. The original
failures remain available; all controls, holds, iteration budgets and
acceptance limits stay fixed. Crossing still fails independent contact checks,
even if length enforcement permits numerical convergence.

The page shows per-edge lengths and replays each original failed contact-off
endpoint with a fresh budget at the same weight and at the larger weight.
Downloadable `*-length-replay.json` files retain coordinates, step histories
and endpoint measurements. This isolates additional work from stronger
enforcement. The twenty-four FOLD/GLB states and gap/profile plots are static
numerical states, not a folding route. The expensive comparison is opt-in;
its 3D view reuses `checked-flap/node_modules`. See
[the study](notes/fine-band-length-enforcement.md) for evidence and limits.

### Replaying the failed band contact steps

```bash
stack run senbazuru-material-study -- --band-contact build/fold-material
```

Open [the band contact replay](http://127.0.0.1:8000/band-contact.html).
It compares the single-exchange and progressive-exchange policies on the
`2×1` and `2×2` meshes, keeping all five band-study controls, holds, loading,
length weights and acceptance limits unchanged. The progressive method can
replace several selected contact equalities in succession; each reduces
aggregate gap violation, but only the unchanged final checks permit convergence.

For each width the page replays the original failed band endpoint using
three contact methods. Downloadable `*-contact-step.json` files retain the
equations, proposed steps, constraint/source-row mapping, residuals and
exchange sequence. This replay is separate from the selected paper stage.
The complete comparison saves sixty FOLD/GLB states and their gap/profile
plots. It is opt-in, and reuses `checked-flap/node_modules` for the 3D view.
Known z order, held crease strips, uncalibrated material, and static-endpoint
limitations remain. This is a bounded solver fallback, not a guarantee of
convergence for arbitrary contact. See [the study](notes/several-contact-exchanges.md).

### Distributed bending over a material band

```bash
stack run senbazuru-material-study -- --band-refinement build/fold-material
```

Open [the band comparison](http://127.0.0.1:8000/band-refinement.html).
It compares matched holds, the original three upper line loads and a
preference distributed over the material interval `0.125` to `0.4375` from
the shared crease. Both loading styles have a contact-off diagnostic. All
six meshes use the unchanged combined solver and acceptance limits.

The distributed preference keeps its total desired turn and flat-paper
control energy fixed under refinement. Per-edge interval lengths determine
both preferred angles and stiffnesses; boundary intervals are clipped using
exact fractions. `band-refinement/checks.json` records those intervals, the
band's normalization, achieved turns, energies and endpoint diagnostics.
All stages have complete FOLD/GLB exports and the existing gap/profile plots.
The command is opt-in and reuses `checked-flap/node_modules` for the 3D view.
Known z order, the discrete treatment of band boundaries, static endpoints
and uncalibrated material remain limitations. See
[the study](notes/distributed-bend-preference.md).

### Refinement with one combined solver policy

```bash
stack run senbazuru-material-study -- --combined-refinement build/fold-material
```

Open [the common-policy comparison](http://127.0.0.1:8000/combined-refinement.html).
It extends the original five length/width meshes with `4×2` (256 triangles),
using the same length stages through `1e9` and the contact-exchange method
on every run. Each mesh has
matched, upper-preference and contact-off controls. Holds, control strength,
40-iteration stage budgets and acceptance limits are unchanged.

`combined-refinement/` retains all starting guesses, numerical starts and
endpoints as complete FOLDs and GLBs, side profiles, magnified gap plots and
fixed-grid gap maps. `checks.json` records solver settings, convergence,
material/contact measurements and changes at matching material points.
`bending` separates lower/upper passive energy from imposed control energy
and records achieved/preferred turns, stiffnesses and energies per width
segment at each imposed line. The page shows these turns for the selected
stage and compares endpoint energies across meshes.
The table shows edge error and convergence separately from geometric checks;
an unconverged result remains diagnostic. The 3D view reuses
`checked-flap/node_modules`. This command is opt-in; earlier gallery commands
keep their original policies. Known z order, static endpoints and uncalibrated
material remain limitations. See [the five-mesh comparison](notes/combined-crease-refinement.md)
and [the 4×2 follow-up](notes/two-direction-crease-refinement.md).

### Isolating fine-mesh solver failures

```bash
stack run senbazuru-material-study -- --fine-crease build/fold-material
```

Open [the fine-mesh solver comparison](http://127.0.0.1:8000/fine-crease.html).
The same 128-triangle sheet is tested with the original policy, one extra
length-penalty stage, a contact equality exchange, and both changes together.
Each has matched, upper-preference and contact-off controls. No physical
acceptance cap is changed. The policy selector, convergence row, plots and
endpoint checks distinguish the two failure mechanisms.

`fine-crease/` retains 36 complete FOLDs, 36 GLBs, 108 plot SVGs and
`checks.json`. `contact-step.json` saves the original failed inner problem and
its replay with both contact policies. The 3D view reuses
`checked-flap/node_modules`. Contact-off and unconverged endpoints remain
explicit diagnostics. A single equality exchange is not a general remedy
for dependent constraints; the known-z-order and static-endpoint limits
remain. The command is opt-in, outside the all-gallery run. See
[the finding](notes/fine-crease-solver.md).

<a id="continuously-checked-bird-petal"></a>

### Continuously checked bird base

A petal fold lifts one flap of the square base and folds its sides inward.
This recipe first collapses the prepared open sheet into the square base,
then folds the front petal to 175°, holds it while folding the back petal
underneath to 175°, and presses both to 180°. Seven crease angles per petal
change together; this is a separate study recipe from the single-hinge `CheckedFlap` operation.

```bash
stack run senbazuru-material-study -- --petal build/fold-material
npm install --prefix build/fold-material/checked-flap --no-audit --no-fund three@0.186.0
python3 -m http.server 8000 --bind 127.0.0.1 --directory build/fold-material
```

Open [the petal instructions](http://127.0.0.1:8000/petal.html). `checked-petal/`
contains twenty-three-figure SVGs from above and below, each with a common side
camera at 45°, a FOLD sequence, twenty-three GLBs with visible/complete scenes, and
measurements in `checks.json`. The viewer shares the checked-flap Three.js
installation. Each stage checks all 120 panel pairs and all 28 material edge
lengths using exact arithmetic on the ideal path. Certificates cover full
turns; the route uses their appropriate prefixes or suffix. Touching endpoint
orders and all three stage joins are checked separately.
Each displayed pose is rebuilt from crease angles and compared with that path
within `1e-12` model units, with shared-vertex, achieved-angle and contact checks.

This accepts the known bird fixture and its declared layer order. It does not
find arbitrary coupled motions, simulate thickness, or check how the initial
pre-creases were made. See [the collapse note](notes/checked-square-collapse.md)
and [the two-petal note](notes/checked-bird-base.md)
for why flat endpoint order and the floating-point comparison remain separate
from the exact interval result.

### Experimental bending

For the experimental crease/panel mechanics, run
`stack run senbazuru-material-study -- --bending build/fold-material` and open
`build/fold-material/bending.html`. This compares single/double packets and
diagonal/kite controls with illustrative stiffnesses. The latter use shared
crease ids and independent endpoint contact diagnostics, without contact forces.
The opposing-flap comparison adds corrective forces for declared directional
panel orders. Its unconstrained endpoint crosses; the corrected endpoint keeps
the order while missing the preferred crease angles. The numerical clearance
between unjoined panels is separate from physical thickness. The discovered-contact
variant learns those orders from a separated reference pose and rescans later
shapes; a new pair whose order the reference cannot establish is refused.
**Opposing flaps · first contact** adds a **Folding state** selector for a
supplied approach from 145° / 105° to 145° / 121°. It learns the previously absent
flap relationship at the first sampled overlap, then freezes that history for
correction. Each of its four rigid crease rotations is checked over its angular
interval before accepting the next pose. **Rejected route · full turn** shows
a crossing between valid endpoints. Failed or unresolved motions add no
relationships. This does not check arbitrary bending or the numerical
correction trajectory, or plan an approach automatically.
**Curled panel · self-contact** compares one uncreased strip with and without
local contact correction. Additional bending controls curl the strip while
its passive springs prefer flatness. Supplied triangle pairs keep the returning
end above the starting end without splitting the panel. These contacts are not
discovered automatically, and the check still applies only to saved states.
**Curled panel · discovered contact** removes that pair list. It discovers
nearby triangle partners from a separated 44.5° curl, extending their order
across flat reference patches. Search distance, model direction and numerical
clearance are supplied controls. Uncovered new contacts are refused; it does
not discover or certify a continuous bending route.
**Curled panel · growing contact history** adds separated encounters from accepted
solver steps. Its sixteen-span strip learns six new relationships while keeping
the original four, and passes independent endpoint checks. **Contact history**
selects the reference, learning pose or settled endpoint; the left picture keeps
the stalled fixed-reference result. Rejected trials add nothing. Numerical
iterations still do not certify the continuous bending route.
**Contact between numerical poses** adds a **Correction case** selector for a
connected square's clear endpoints and its rejected numerical shortcut, plus
checked closing and opening strips. The new mode requires whole-interval
separation before accepting any correction or new contact history. The opening
settles; the closing solve reports whether it settles or stalls with remaining
length error, since the numerical route can vary across platforms. Numerical
straight vertex paths can stretch, so these are not physical folding steps.
The checked-strip views include **Why trial corrections were refused**, with
counts and first/last examples for energy, contact-history and motion failures.
The downloaded JSON includes their positions and settings. An exhausted line
search ends its penalty stage as unconverged instead of repeating identical
work; this does not repair the closing strip's remaining material error. See
[the rejection diagnosis](notes/rejected-bending-trials.md).
**Distance barrier · closing** compares that strict solver with an energy that
resists a layer reversal before projected overlap. **Distance barrier · opening**
keeps the opening control. Both settle in the recorded run, with the same path,
material and endpoint contact checks. JSON includes the contact-energy name and
activation range; these are numerical settings, not paper thickness. Retained
directional orders and discovery from separated encounters still limit this
mode. See [the distance formulation](notes/directional-contact-distance.md).
This experiment does not add a general mechanics flag to `render` or `export`. The [study guide](../study/fold-material/README.md#crease-preferences-and-panel-bending)
describes its measurements and contact limits.

## `crease`

Draws a crease on a pattern and writes the whole document back out as FOLD.
The one command that produces a crease pattern rather than a picture of one.

```bash
stack run -- crease examples/quarter-fold.fold --from 0,0 --to 1,1 --valley -o creased.fold
```

| Option | Meaning |
| --- | --- |
| `--from X,Y` | One end of the crease |
| `--to X,Y` | The other end |
| `--mountain` / `--valley` / `--flat` / `--unassigned` | What kind of crease it is. Exactly one, and required |
| `--folded` | Read `--from` and `--to` on the model the pattern folds into, and crease every layer under that line. What is written out is still the pattern |
| `--frame N` | Which frame to crease (default 0). The others are carried through untouched |
| `-o`, `--output` | Where to write. Default is stdout |

The ends join whatever is already at them: a corner they land on, or a crease
they land in the middle of, which is cut there. Anything the new crease crosses
on the way is cut too, and the faces are worked out again afterwards — so what
comes out is a pattern in the same good order as one that was read.

**A negative coordinate needs the `=` form**, because otherwise the argument
parser reads it as an option:

```bash
stack run -- crease examples/bird-base.cp --from=100,-200 --to=100,200 --flat
```

That is not a corner case. Every `.cp` and `.opx` in existence is drawn on the
square from `(-200, -200)` to `(200, 200)`. (The line above is a vertical one
through the right-hand half of the bird base, which crosses five of its creases
and takes it from 26 creases to 37. Its own diagonals are already creased, so
drawing one of those is refused — see below.)

Four creases it will not draw, each refused naming what is wrong: one with no
length, or with two ends the sheet counts as one point; one drawn along a crease
that is already there, where the paper would have two ways to fold along the
stretch they share; one on a folded form, which is `--folded`'s business below;
and one whose end does not land on any edge or corner the pattern already has,
so it would stop there and divide nothing. The last names the point:

```console
$ senbazuru crease square.fold --from 0,0 --to 3,3 --valley
senbazuru: cannot crease square.fold: the end at (3.0, 3.0) does not meet any crease
or edge the pattern already has, so the crease would stop there and divide nothing
```

It says that rather than "that end is off the paper" because the second is not
always true — [the tour](tour.md#what-it-creases) has the case that shows why.
An end part-way *along* an existing crease is not refused: it meets something.

### `--folded`, creasing through the layers

A book almost never gives its instructions on the flat sheet. Step 4 says "fold
the top corner down" about paper that was folded in half in step 2, and the
reader is creasing every layer under their fingers at once. `--folded` is that
move: the two ends are read on the model the pattern folds into, and what comes
back is the pattern with everything that line creases marked on it.

```bash
stack run -- crease examples/diagonal-cp.fold --folded --from 0,0.5 --to 0.5,0 --valley
```

`diagonal-cp.fold` is the unit square with a valley down the diagonal, so it
folds in half onto a triangle. That command draws the triangle's midline, which
reaches both layers, and the pattern comes back with two new creases —
mirror images about the existing fold, and **one of each kind**:

| | |
| --- | --- |
| `(0, 0.5)` to `(0.5, 0)` | valley, as asked |
| `(0.5, 1)` to `(1, 0.5)` | **mountain** |

That is not a bug and it is what paper does. Every layer of a packet creases the
same physical way, but a flap folded over is upside down, so the same fold is a
valley where the sheet is face up and a mountain where it is face down. Fold a
square in half, crease the packet, unfold, and you have one of each. Ask for a
valley across the quarter fold, which is four layers, and the kinds alternate
through the stack: mountain, valley, mountain, valley. Which way up a layer lies
flips across every crease the paper actually folds along, so it is a parity count
of the folds between that layer and whichever face was held still.

A line drawn on a folded model is **one crease per face it crosses**, which is
not the same as one per layer and is usually more: across the folded crane, the
worst line crosses 56 of its 72 faces, where the deepest stack of paper found
over any single point is 24 and the deepest layer number is 32.

**Neither end may be in the middle of a face**, because that layer would then be
creased only part of the way across, and a crease that stops in the middle of
the paper divides nothing:

```console
$ senbazuru crease examples/bird-base.cp --folded --from=-200,150 --to=-100,150 --valley
senbazuru: cannot crease examples/bird-base.cp: the end at (-200.0, 150.0) is inside face
12 of the folded model rather than on that face's edge, so that layer would be creased
only part of the way across. Each layer the line reaches has to be creased right across,
so move this end onto an edge or clear of the paper
```

The end is named by the point that was given for it, here `--from`, so that
the sentence reads the same to someone who typed no flags: a fold sequence
reaches this refusal too.

An end *on* a face's edge is fine, wherever it is — including well inside the
model's outline. What matters is only that every layer the line reaches gets
creased right across, and an end sitting on the edge of each face it touches
does exactly that. This is why a line can be drawn from one crease of the
quarter fold to another.

How often a crease of a folded model is such a place depends on whether the
layers' edges line up there, and that varies a lot. Of the folded crane's 248
face-edge midpoints, 120 sit on the edge of every face they touch; the other 128
are in the middle of some other layer's paper and are refused. The bird base
splits 24 to 20. The quarter fold, whose four layers land exactly on top of one
another, is 16 to nothing.

Moving that end off the paper creases the bird base through all fourteen of its
layers, and the result folds:

```bash
stack run -- crease examples/bird-base.cp --folded --from=-300,150 --to=-100,150 --valley -o bird.fold
```

Three things it will not do. It creases *every* layer under the line — "fold the
top layer only" is a different instruction, and is part of
[#60](https://github.com/avalonalex/senbazuru/issues/60). It wants a model that
folds *flat*, because a line drawn on the page of a model with paper still in
the air is a ray rather than a point and names no one place on the sheet. And it
takes the **pattern**, not a file that is already a folded form: the line is
mapped back by undoing the motion that placed each face, and those motions exist
only because we did the folding. A file that arrives already folded carries
neither them nor a sheet to map back to, and recovering one is unfolding.

Without `--folded` a folded form is refused outright, as it always was: the
regions between a folded form's creases are not its faces, so there is nothing
to draw a line on.

## `fold`

Folds a crease pattern and writes the folded shape out as FOLD, with the layer
order it worked out. `render --fold` computes all of this and then draws it;
this is the same computation with the answer kept.

```bash
stack run -- fold examples/crane.fold -o crane-folded.fold
stack run -- render crane-folded.fold -o crane.svg     # the same picture, from the file
```

| Option | Meaning |
| --- | --- |
| `--frame N` | Which frame to fold (default 0, the key frame) |
| `--stacking N[,N...]` | Which layer order to write, when the model has several. `info --fold` lists the choices |
| `--layer-budget N` | How many guesses the layer solver may make before giving up |
| `-o`, `--output` | Where to write. Default is stdout |

**One frame comes out, and it is the folded shape.** The other frames of the
input are not carried through, and neither is the pattern: the input file still
holds it, and a file whose first frame is a folded form followed by the flat
sheet is a picture of the model coming undone, since `--steps` draws frames in
file order.

What comes out carries `frame_classes: ["foldedForm"]`, 3D coordinates when the
model leaves the plane, the fold angles it folded by, and `faceOrders` when the
layer order can be worked out. A model the solver does not cover — one not
folded flat, or with a face that is not convex — gets no `faceOrders` rather
than an empty list, because "no two faces overlap" and "nobody knows" are not
the same claim.

Two deliberate omissions. The vendor keys of the input do not survive, which is
[#73](https://github.com/avalonalex/senbazuru/issues/73): folding rewrites every
coordinate, and nothing can judge which unknown keys still hold. And
`file_creator` is left alone, so a file that says another tool made it goes on
saying so; `crease` behaves the same way.

## `check`

Takes `--frame` as well, and one option of its own.

| Option | Meaning |
| --- | --- |
| `--tolerance DEG` | How far Kawasaki's alternating sum may sit from zero and still pass (default `0.000573`, which is 1e-5 radians). Raise it for files whose coordinates are heavily rounded |

It exits non-zero when it finds a violation, so it drops into a build or a hook
without anyone grepping the output.

## `info`

| Option | Meaning |
| --- | --- |
| `--fold` | Report the layers of each frame folded along its own angles, as `render --fold` draws it. A crease pattern has no layers until it is folded, so this is the only way to see what `--stacking` can choose between |
| `--layer-budget N` | As for `render` |

The `layers` line is where to look when a folded form comes out as a wireframe:
it reports the `faceOrders` the file carries, or, for a folded form without any,
whether one could be worked out and if not why. Where a model has more than one
valid layer order, a `stacking` line follows it with the indices `--stacking`
will accept.

```console
$ senbazuru info examples/crane.fold --fold
...
    layers:   (none in the file; 892 overlapping pairs in 2 components, 5 valid orders)
    stacking: 1 component with a choice; --stacking takes 0-4
```

The two counts differ by one on purpose. The first counts components the way
[Flat-Folder](https://github.com/origamimagiro/flat-folder) does, with the pairs
that were settled outright among them, so that its published figures can be
compared with these. The second counts what you can actually choose. See
[notes/several-stackings.md](notes/several-stackings.md).

## `run`

```bash
stack run -- run blintz.foldseq --check
```
```text
blintz.foldseq: 5 steps, 5 moves, checked without geometry
```

`run` reads a fold sequence source. With `--check`, it reads the source,
parses it and checks it: that every name is defined
before it is used and used as the kind of thing it names, that no step is
empty, and that every number is in range. It prints one line and folds no
paper. It opens no sheet either, so a source whose `sheet` or `checkpoint`
file is missing still checks; the files are read when a run needs them.

A source it refuses is shown with where the mistake is, what it is, and the
line it is on, and `run` exits nonzero:

```text
senbazuru: blintz.foldseq:10:35: step 5: "c9" is not defined here; a name can be used only after the step or move that gives it
   |
10 | step "Reopen the first corner." { unfold c9 }
   |                                   ^^^^^^^^^
```

A sequence built in Haskell has no lines to point at, so its refusals name
the step instead, as `step 5` does here.

Without `--check`, `run` runs the sequence: it opens the sheet the source
names, folds the paper move by move, and writes what `-o` names, by its
extension.

```bash
stack run -- run blintz.foldseq -o blintz.fold --report
stack run -- run blintz.foldseq -o blintz.svg
stack run -- run blintz.foldseq -o blintz.glb --frame 6
stack run -- run blintz.foldseq > blintz.fold
```

- **`.fold`, or no `-o`**: the *sequence file*, a FOLD file holding every state
  the run reached, written to standard output when there is no `-o`. Its key
  frame holds only the file's metadata, and state k is `file_frames[k]`: the
  sheet laid flat, then the state after each step. `render --steps` draws it
  and `export --frame` takes a state from it. Every verb counts the key frame
  as frame 0, so state k is `--frame k+1`. `--author` and `--description` fill
  `file_author` and `file_description`.
- **`.glb`**: one state as a 3D model, the last unless `--frame N` names
  another, counted the same way, so `--frame 1` is the sheet laid flat. It
  is the same file `export --frame N` makes from the written `.fold`, byte for
  byte. `--all-layers` writes only the complete paper, as for `export`.
- **`.svg`**: the *page of steps*, one numbered figure for each state the
  run writes, in order, so figure k is state k − 1 and `--frame k` of the
  written `.fold`. A step whose moves were all `expect refused` moved no
  paper, writes no state and has no figure. Each figure's paper is drawn as
  `render --steps` draws that state of the written `.fold`, and the page is
  titled with the source's `title`.

  On each figure are the [fold arrows](glossary.md#origami) of the step that
  starts from it, read from the run's
  [move records](glossary.md#fold-sequences) and so drawn by the kind each
  move was written as: a solid head for a fold `in front`, a valley; a
  hollow half head for a fold `behind`, a mountain; and the hollow head of an
  unfold. Two frames of a file cannot say which kind a fold was, which is why
  `render --steps --arrows` draws every head solid. An arrow runs from the
  middle of the paper a move turns to where that paper lands, one arrow for
  each piece of paper that moves as one; a step of several moves draws each
  move's; and an `unfold` that turns back several folds is drawn as one move,
  from the paper as its figure shows it to the paper opened, so two folds of
  the same paper opened together make one arrow, and four separate corners
  opened together make four. A
  [pre-crease](glossary.md#origami), folded and laid flat again, ends where
  it began, so its arrow runs to where its fold took the paper: one arc
  there and back, its fold's head at the far end and the hollow unfold head
  at its tail, as books draw "fold and unfold". A step that pre-creases a
  line and then folds along it draws both arrows: moving the same paper they
  lie on one curve, and moving the other side they run opposite ways and
  cross as a lens. On one curve a mountain's half head does not read against
  a valley's solid head, whichever is drawn first, so a mountain written
  there is lost. The last
  figure has none, and
  neither has the last figure of a run stopped at `not modelled`, whose
  caption names a step the page does not draw the end of. `--view bottom`
  shows the paper from behind, where a valley is a mountain, so it swaps the
  two fold heads, and an unfold's head is the same from either side;
  `--view front` and `--view side` see flat paper edge on, cannot
  show which side they see, and so draw each head as written and put the
  [edge-on mark](glossary.md#geometry) on every figure. An arrow there
  bows to the left of the way it travels on the page, so one travelling
  right bows above the line the paper is and one travelling left bows below
  it, into the caption under its figure, which nothing moves out of its way
  yet. A pre-crease's arc is one arrow, and does the same.

  Each figure also carries the [fold-here lines](glossary.md#origami) of
  the step that starts from it, a dashed line along the line each fold and
  each pre-crease turns its paper about, whether or not the paper is
  creased there yet: the valley dash for a fold `in front`, the mountain
  dash for one `behind`, swapped from below as the heads are. An `unfold`
  draws none, since a dash says "fold here". A hinge cut where other creases
  cross it is drawn in its pieces, so its dash starts again at each cut.
  Lines of one kind that overlap on one line, as a fold through two layers
  gives one on each, are drawn as one line, the span they cover, since two
  dashes over each other fill each other's gaps and read solid. A valley
  and a mountain line in one place, as a step that pre-creases a line in
  front and then folds it behind gives, are both drawn, and their dashes
  blend. A line that lies along an edge of paper folded earlier, such as a
  flap's raw edge, is drawn over that edge in ink and does not read
  ([#694](https://github.com/avalonalex/senbazuru/issues/694)). Seen edge
  on, a line lies along the line the paper is, and what the edge-on mark
  says of its kind cannot be seen.

  Under each figure is its [caption](glossary.md#origami), the instruction
  of the step that starts from that state, because that is the picture the
  reader folds it from. So the sheet, figure 1, carries step 1's caption, and
  the last figure carries the source's `closing` line, or, for a run stopped
  at `not modelled`, the caption of the step it stopped at. A step that
  writes no state has its caption under no figure. The caption is the
  state's `frame_title` in the written `.fold`, which is why a mid-sequence
  state's title reads like the next instruction rather than a name for the
  state; `info`, a single-frame `render` and an exported `.glb` show that
  same title. A caption is wrapped at word boundaries to the width on the
  page of the box every figure is centred in, the same for every figure, so
  a folded figure's caption is no narrower than the sheet's, by an estimate
  of 0.55 of the type size a character, since nothing here measures the
  font; it is never cut short. A word longer than
  a line keeps a line of its own and runs past it, and a font wider than the
  estimate can run past it too. Tab, newline, carriage return, vertical tab
  and form feed are white space, places a line may break, and are drawn as
  spaces. Any other control character below U+0020, such as `\u{7}`, and
  U+FFFE and U+FFFF, which XML cannot hold, are drawn as U+FFFD, the
  replacement character, as they are in any title an SVG carries.

  The page takes `render`'s page flags, with `render`'s defaults:
  `--columns N`, figures across the page (3); `--view NAME`, where to look
  from (chosen from the geometry); `--width PT` (400); `--height PT`; and
  `--no-fan`, below.
  With no `--height`, a page with captions is as tall as its rows need, the
  figures as large as the width allows, and a page with none is 400 tall, as
  `render --steps`' page is, unless it is seen edge on: the arrows and
  fold-here lines then bring the edge-on mark, and a page with a mark above
  its figures is
  fitted to its rows as one with captions is. With
  `--height`, the figures shrink until the bands under their rows fit the
  height. Only the height is fitted: shrinking a figure narrows its
  captions' lines too, so on a page much shorter than its rows need a
  caption can wrap a word to a line, its longer words running past the
  figure into the next column. With no `--height` the captions wrap at the
  width's scale, as wide as they can be. A page too short for its captions
  however small its figures are drawn is refused, with the bands of the
  last size it tried, which smaller figures only make taller:

  ```text
  senbazuru: blintz.foldseq: a page 300 tall is too short for its captions: however small its figures are drawn, their captions wrap to bands at least 299.200000 tall, and it has 268 inside its margins of 16; give a taller --height, or none
  ```

  A width or height of 32 or less is refused: the page keeps a margin of 16
  on each side, and anything smaller leaves no room to draw in. With
  `--view bottom` the page shows the paper from the side opposite the
  [reader's side](glossary.md#fold-sequences), and `run` warns once. A state
  the page cannot draw is refused by the step that ended at it, never by its
  figure's number:
  `step 2 (quarter): the page cannot draw the state it ends at: …`.

  Each flat folded figure is drawn [fanned](glossary.md#origami), as
  `render --fan` draws one: each corner of the paper 1.5 page units toward
  the lower left for each sheet lying over it, at most 6, so the sheets a
  fold stacked show as fine lines from under the top one. `--no-fan` draws
  them laid flat instead, the page `run` wrote before the fan. The fan moves
  paper and nothing else: arrows, fold-here lines, loops, mark labels and
  captions stay where the paper lies. A figure that cannot be fanned, or
  with a face the page would draw inside out, is drawn laid flat while the
  others fan; the cases are under [`render`](#render)'s `--fan`. Known
  limits, which no guard removes:
  - On the helmet's page the fan reaches 1.06 page units below its first
    row's figures into the band their captions sit in, which stays clear of
    the type by about 7. A move reaches at most 6.4 down and 6.4 left.
    Columns are a gutter of a tenth of a figure's size apart, captions or
    none, so it reaches into the column to the left once figures are drawn
    under 64 units a side: `--columns 6` or more at the default width, or a
    `--height` that shrinks them. Rows without captions are as close, and
    the same holds below.
  - On a deep model a fan leans what it shows. `crane-wing.foldseq` starts
    from the folded crane, so its page's first figure is the crane, fanned,
    seen isometrically and drawn larger than a flat page draws it; the page
    passes the guard. What the fan does to it was measured not there but on
    the crane seen from above at 115 page units a sheet length
    ([notes/fan-faults.md](notes/fan-faults.md)): seven visible faces lean by up to
    2.92 page units (eight, by 2.75, from below), so a fold-here line, drawn
    where the paper lies, sits that far from the paper it marks; four
    stretches are drawn as a buried sheet's border that moves up to 9 units
    from the fold; and lines stop short of the paper they met, by 1.72 and
    0.19 units. The helmet, the blintz and the bird base's flat states have
    none of these.
  - Most of a shallow model's paper has nothing over its corners, so its
    fan is small: on the helmet's page it is a hair along two edges of the
    last two figures.

  The page draws the paper, the figure numbers, the captions, the fold
  arrows, the fold-here lines, the loop or the mark for turning the model
  over or round, a change of
  [presentation](glossary.md#fold-sequences), and the labels of points a
  source names with `mark`, and nothing else yet. Not drawn so far:
  - the mark for a `repeat` of earlier steps (milestone M4): the repeat
    itself runs, and its folds are drawn;
  - sample figures (milestone M5).

Each flag goes only with the output it shapes, and is refused with any other,
so that a flag never silently does nothing:

```text
senbazuru: -o .fold takes no --frame
senbazuru: --frame 0: the file has 6 states, frames 1 to 6 (frame 0 is the key frame, which holds none)
```

`--report` prints what each move did to standard error, under the source's
name, so it composes with a sequence file on standard output: what checked
the move, the fold line and the paper its references named, the faces it
moved, its hinge and the face it held still, with the ids the run gave them,
and its work. The work is counted, not timed, so it is the same on every
machine: the intervals the sweep examined, and the refolds, each a fold of
the whole pattern afresh from its angles. A change that makes a run do more
work shows as a larger count.

```text
blintz.foldseq
  step 1 (c1), move 1: fold mountain corner south-east to centre
    checked: the whole turn, swept, with no paper in its way
    line corner south-east to centre: through (0.75, 0.25), along (0.707107, 0.707107)
    named by corner south-east: the paper at (1, 0)
    moving: (internal face 2)
    hinge: (internal edge 8)
    held still: (internal face 0)
    work: 1 sweep interval, 8 refolds
```

An `expect refused` move has no record, and the report is where its outcome
shows; the work of its refused attempt is not counted. `--layer-budget N` bounds the layer solver, as it does for `render`
and `export`, and `run` hands it to the run and to the page or the model it
writes. It changes nothing yet. No move chooses among layer orders until
milestone M4, and the page and the model look for a layer order only for a
state that carries none, while a run writes each state with the layer order
its moves checked, and the sheet laid flat with no paper over other paper. A
budget of 1 writes the blintz's, the helmet's and the quarter fold's pages,
and their models at frames 1 to 3, byte for byte as the default does.

The `sheet` path is read relative to the source's own directory, so a
sequence reads the same sheet wherever `run` is started from. A run that
reaches `not modelled` still writes the states before it, as a sequence
file, a page or a model, then says where it stopped and exits nonzero, so the
work up to the gap is kept:

```text
senbazuru: quarter-stop.foldseq:10:3: step 2 (quarter): "fold in quarters" is not modelled, so the run stops here and keeps the moves before it
   |
10 |   not modelled "fold in quarters"
   |   ^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^^
```

Any other refusal writes nothing. What a run can fold so far, and what it
refuses as not run yet, is in `Senbazuru.Sequence.Run`'s header.

A run starts from its sheet laid flat, whatever angles the file wrote, unless
the header says `start folded`. That keeps the file's angles, or with none
written folds every mountain and valley flat over, and the run begins from the
folded model. Folded paper has layers, and a model usually has several valid
[layer orders](glossary.md#origami), so the block says which is meant, by
relations: `layers A above B` says the paper at point A of the sheet lies over
the paper at B, as the reader sees it. The relations have to leave exactly one
order. The crane has five, and these two leave the one with its tail tucked
between the sides of its body:

```text
sheet "examples/crane.fold"
start folded {
  layers (2/5, 1/8) above (3/8, 5/9)
  layers (4/9, 3/8) above (1/8, 2/5)
}
```

`crane-wing.foldseq`, at the repository's root, starts this way, and
goes on to lower one wing about its root, the line where the wing leaves the
body:

```bash
stack run -- run crane-wing.foldseq -o crane-wing.svg
```

With the second relation left out the run is refused, and the refusal counts what is
left and offers relations that would narrow it:

```text
sheet "examples/crane.fold": folded by its own angles, the relations given leave 3 layer orders, and they have to leave one; another relation would narrow them, such as layers (0.668894, 0.058459) above (0.094409, 0.30796) (internal faces 0 and 8), ...
```

`start folded { stacking first }` takes the solver's first order and says so in
the source; an empty block is refused when there is more than one. Under
`white side up` a relation is still read from the reader's side, which is then
the other side of the paper.

A step may replace the paper part-way through a run, with `checkpoint`. It is
for a stretch of folding the language cannot say yet: fold it by hand or in
another tool, save the crease pattern, and hand the run the paper as it then
is.

```text
step { checkpoint "thirds-valleys.fold" { layers (1/6, 1/2) above (5/6, 1/2) } }
```

The file is read as a `start folded` sheet is: a crease pattern, folded by its
own angles, with its layer order chosen by the block's relations, which have to
leave exactly one. A relation is read from the side the reader is on at that
step, so after a `turn over` it is the other side of the paper. Three things
are held across a checkpoint:

- **The sheet.** The file's outline has to be the outline the run holds, or it
  is refused as `CheckpointOutlineDiffers`. Its creases may be anything; the
  report counts the stretches of crease added and taken away.
- **The anchor.** The point of paper held still stays held still, so the model
  stays where it stood. If that point lies on one of the file's creases the
  checkpoint is refused, and an `anchor P` in a step before it moves the anchor
  off the crease.
- **The view.** A turn-over or rotate made before it is kept.

A checkpoint is a step by itself. A step has one figure, drawn from the paper
it starts with, so a checkpoint that shares its step with another move is
refused, and so is a `repeat` that copies one beside anything else.

Nothing is claimed about how the paper got from one state to the other: the
written state's `senbazuru:assurance` says `StateOnly`, and the page draws a
new figure with no arrow. The file numbers its paper its own way, so an
`unfold` of a step made before the checkpoint is refused, and so is a fold
about the `hinge of` one. A run's page does not yet say in words that a figure
was loaded.

A fold may run across paper that is already folded, where no crease runs yet.
The paper under the line is then several layers, and the run creases only
the ones that move: the [flap](glossary.md#origami) containing the fold's
seed, which is its `moving P` or, for a fold such as `P to Q`, its first
point. Cut the model along the line with scissors, and the flap is the piece
that holds that point. So on a square folded corner to corner,
`fold in front corner north-east to centre` creases both layers, since the
corner is where both end, and on a square folded in half
`fold in front corner north-west to (3/4, 3/4)` creases the upper layer
alone and leaves the lower one as it was. The report lists each new crease
where it lies on the sheet, and about half are the other letter from the fold
as written: a layer lying face down shows the sheet's other side, so a valley
to the reader is a mountain on it.

```text
  step 2, move 1: fold valley corner north-east to centre
    new crease: (0.75, 0.75) to (1, 0.5), valley (internal edge 8)
    new crease: (0.75, 0.75) to (0.5, 1), mountain (internal edge 9)
```

Three things this does not do, each on purpose for now:

- **It does not turn several separate pieces of paper in one fold.** `top
  layer`, `top N layers` and `top flap` choose layers by counting them from
  the reader's side, and with one of them `moving P` says only which side of
  the line moves: P may be on a layer that stays, and so may the P of `P to
  Q`, which then is not brought to Q. Fold a square in half,
  left over right, and `fold in front [(0.9, 0), (0.9, 1)] top layer moving
  (0.95, 0.3)` creases and turns the upper layer's loose strip alone. `top 2
  layers` there is both loose strips, which are joined to each other nowhere
  on the moving side: two pieces, and the run refuses them as not run yet,
  saying how many. `top flap` is the fewest layers that turn by themselves.
  A counted fold `behind` is refused unless it takes every layer, since the
  layers are counted from the front and would turn through the ones behind.
  `all layers` counts nothing: it creases every layer the line crosses that
  has no crease there yet, and turns the paper beside every crease along
  the line on the side named, in front or behind. It is held to one piece
  too. On the flat sheet there is one layer, and the words change nothing.
- **It asks what covers a flap only under the fold line.** A layer in the
  middle of a stack cannot turn through the layers around it. Where paper
  that stays lies over the fold line, the run says so before it tries the
  turn, as `FlapCovered`, naming a face in the way. Two folds are not seen
  that way: one about a crease the paper already has, which has no paper
  under its line, and one covered by paper that stops short of the line,
  as when a strip folded over at x = 0.7 lies on a flap folded again at
  x = 0.35. Those are refused only once the turn is checked, in the
  library's words about the layer order (`FlapEndpointOrder`), which do not
  say which paper is in the way.
- **It does not crease folded paper that has a face that is not
  [convex](glossary.md#geometry).** The library's cutting of a line across a
  face is only right for convex faces, and it says so. A flat sheet with such
  a face still folds, since the flat sheet is creased another way.

A step is one figure, and every move in it, a `repeat`'s copies included, is
drawn on the state the step starts from, so a run refuses two things a figure
could not show. A move that
turns paper an earlier move of the same step left somewhere else is refused as
`MoveLeavesFigure`, naming a point of that paper on the sheet: the helmet's
diagonal fold and then its first corner, written as one step, are refused, and
its two steps run. And a step may end with one `turn over` or `rotate`, and any
move after one in the same step is refused as `MoveAfterPresentation`. Either
way the message ends "start a new step for this move". A fold then a turn-over
is one step; a turn-over then a fold is two. The page draws the turn on
the figure its step starts from: for a `turn over`, the
[turn-over loop](glossary.md#origami) beside the figure, and for a `rotate`
the rotate mark above it, a ring holding the fraction as written, its arrow
head pointing the way the model turns. A step that folds and then turns over
has both its fold's arrow and the loop.

`repeat NAME` does a named step again, and `repeat A..B` the steps from A to
B, the unnamed ones between them too. A book writes "repeat steps 3 and 4 on
the other side", and the two longer forms say which other side:
`mirrored across [P, Q]`, in the line through two points, or
`turned k/4 about P`, by quarter turns anticlockwise as the sheet is drawn. A
blintz is then one fold and three repeats:

```text
step c1 { fold behind corner south-east to centre }
step { repeat c1 turned 1/4 about centre }
step { repeat c1 turned 2/4 about centre }
step { repeat c1 turned 3/4 about centre }
```

The repeat moves the names in the step: `corner south-east`, turned a quarter
about the centre, is `corner north-east`, and the report prints the fold the
copy made, `fold mountain corner north-east to centre`. A valley stays a
valley under a mirror too, since a mirror in the sheet swaps left and right
and not the paper's two sides. A `turn over` or `rotate` is kept as written.
The run writes exactly what the same folds typed out would write.

A repeat is refused as `RepeatNotSymmetric`, naming the step repeated, in two
cases. The mirror or turn has to map the sheet's outline to itself, and the
message names a side of the sheet that it carries off it:

```text
senbazuru: blintz.foldseq:6:10: step 2: this is not step 1 (c1) over again: its mirror or turn does not map the sheet to itself: the sheet's side from (0, 0) to (0, 1) is carried onto the stretch from (0.5, 0) to (-0.5, 0), which is no side of the sheet
```

And after each move of the copy the run compares the creases it folded, those
it turned about or drew, with the creases the original folded, carried over:
each must be there with the same letter and the same change of angle. Moving
names does not guarantee that. `unfold c1` names a step, not a place, so a
turned repeat of a step holding it opens the same corner again, not the next
one round, and is refused, naming the crease and where it is carried.

Four things about `repeat`, each on purpose for now:

- **A name inside a repeat means the copy.** In `repeat A..B`, a move of B
  that says `unfold A` or `hinge of A` is carried to the copy of A that the
  repeat has just made. A step outside the range keeps meaning itself. After
  the repeat, its copies are reached together by the name of the step that
  holds the `repeat`, so `unfold` of that step turns them all back. No copy
  has a name of its own that a source can write.
- **A repeat is one figure,** so its copies are held to it as any step's
  moves are, by the two rules below. `repeat A..B` is refused as
  `MoveLeavesFigure` when B turns paper that A moved, as a fold and its
  unfold do, though A and B were two steps and each had its own figure.
- **A step holding a `mark` is not repeated,** since the copy would give the
  mark's name a second time, and neither is a step holding a `repeat` when
  the outer one is mirrored or turned. Both are refused as not run yet.
- **The page does not draw a repeat's mark yet** (milestone M4). Each copy's fold is
  drawn as any fold is.

`mark A = P` names the point of paper P names on the sheet, for a page to
label: a corner, an edge's midpoint, `centre`, `(u, v)` or a point between two
of these. Each is one point of paper wherever it now lies, so after the
quarter fold `mark A = corner south-east` names that corner, not the three
folded onto it. A mark moves no paper. A step holding only a mark writes a
state, the state before it again, and the report gives the point in sheet
lengths, `mark A: the paper at (1, 0)`. A point off the paper is refused as
`OffThePaper`, and a typed `(u, v)` near a vertex is the vertex or a near
miss, as it is in a fold. A point measured where the paper lies now, `meet`, and
`in face containing S`, which picks one of the layers lying there, are
refused as not run yet until milestone M4, as is a mark used as a point.

A run's page labels a mark with a dot and its name, on every figure from the
one that draws the state its step ends at, and only where its paper shows:
under other paper it has no label, and it has one again when a later fold
brings that paper to the front. The figure the marking step starts from, which
carries the step's caption, does not have it yet. A figure with any paper
standing up off the table labels no mark at all, even one in plain view: where
a point shows is worked out only for a model lying flat.

The flag rules and every line `run` prints are functions of
`Senbazuru.Sequence.RunPlan`, tested there, since the command line is not.

## Fold-material experiment

`stack run senbazuru-material-study -- build/fold-material` generates a single fold
and two perpendicular folds, with sharp and rounded variants plus a before/after
length and contact correction. It produces a rotatable viewer, baseline SVG previews,
indexed OBJ and FOLD surfaces for each recorded checkpoint, material-length
measurements and solver progress. Open
`build/fold-material/index.html`. The [study guide](../study/fold-material/README.md)
explains how to run and inspect it. The corrected double fold meets both its
edge-length and packet-order targets. The viewer also reports crossings in
unfinished iterations. Bending stiffness, crease-angle preferences, finite
thickness and general collision handling remain unsolved. Solver checkpoints
have no SVG preview because the study painter would hide intermediate crossings. This experiment does not change
`render` or `export`.

The [fish and bird fixtures](../examples/README.md#fish-and-bird-bases-opening-and-reshaping-flaps)
can be drawn with `render examples/fish-base.fold --fold` and
`render examples/bird-base.fold --fold`. Their crease patterns and closed
endpoints are checked. In the study viewer, select **Fish base** for fifteen
states gathering its two rabbit ears in sequence. The first stays at its 175°
inspection state while the second moves; the final view leaves both slightly
open. Select **Bird base** for sixteen states: the square base, the first petal,
the second petal on the underside, and a final press of both petals to the flat
bird base. During the second stage, the first petal stays at 175°. Drag to see
the underside. Continuous collision certification and paper thickness remain
unsupported; see [the study guide](../study/fold-material/README.md#two-petals-form-the-bird-base).

The checked bird sequence is also an ordinary FOLD example for the main CLI:

```bash
stack run -- render examples/bird-base-sequence.fold --steps --columns 4 --view iso --width 1000 --height 1000 -o bird-steps.svg
stack run -- render examples/bird-base-sequence.fold --steps --columns 4 --view bottom --width 1000 --height 1000 -o bird-underneath.svg
stack run -- render examples/bird-base-sequence.fold --frame 12 --view iso -o second-petal.svg
```

Frame zero holds file metadata; frames 1–16 are the folding states, so frame
12 shows the second petal at 90°. These frames already contain folded geometry;
omit `--fold`. The page keeps one camera and scale and adds no arrows unless
requested. Open convex planar panels use depth over projected overlaps to hide
covered paper and creases. Coplanar contact still needs `faceOrders`.
Intersecting depths, unsupported faces and free edge-on outlines retain the
older fallback. `--no-fill` remains available for a wireframe, including a file
whose faces are malformed. See [the visibility note](notes/projected-panel-visibility.md).

## Saved body-patch checkpoints

Inspect the two archived 5° body-patch runs from #318 without solving again:

```bash
stack run senbazuru-material-study -- --body-checkpoints build/fold-material/body-patch build/fold-material
```

Open `build/fold-material/body-checkpoints.html`. The source directory must
contain the original combined/individual reports, initial and endpoint FOLDs,
and both saved histories. Missing or inconsistent archives are refused; this
command never regenerates them. It copies the inputs unchanged into
`body-checkpoints/source`, which can also be used as a later input directory.
Output must not overlap the source. The 50 snapshots retain their original
positions; fixed wire views mark the worst strained edge and reversed layer
order on both the folded patch and the original sheet. Separate costs and
net movement between saved points explain the history without treating it as
a folding route or evidence of equilibrium. No full correction proposals were
archived. See [the audit](notes/body-patch-checkpoints.md).


## Recovered body subdivision

```bash
stack run senbazuru-material-study -- --body-subdivision build/fold-material/body-patch build/fold-material
```

Open `build/fold-material/body-subdivision.html`. This needs the same original
archive as `--body-checkpoints`, validates both 5° controls, and copies their
source bytes into `body-subdivision/source`. It must write outside that source
directory. It subdivides the recovered coarse endpoint's current triangles,
retaining the original material reference and the fine fixture's constraints.

Only a passing inherited seed permits the **one new solve**: at most forty
corrections at length weight `1e8`, with unchanged contact and stopping rules.
Every invocation repeats that bounded experiment. To inspect an existing run,
open its HTML or JSON instead. `trace.json` retains every full proposal,
line-search candidate and refused trial; returned checkpoint FOLDs and wire
SVGs distinguish these from the actual endpoint. No physical motion or
whole-crane inflation is certified. See [the result](notes/recovered-body-subdivision.md).

Every gallery below this one reads a saved `body-subdivision` archive and
checks the run it recorded, including that correction 2 took a quarter of its
full proposal (the archive's `scale` field, 0.25). Since #566's fix to the
contact clip (2026-10-21), a new run takes that quarter step at correction 1 and
correction 2 at about 2.4e-7 of its proposal, so those galleries refuse
a newly made archive with `changed archive field: "scale"`. Their sections and
notes record runs made before the fix (owner decision 60,
[#605](https://github.com/avalonalex/senbazuru/issues/605)).

### Saved body contact diagnosis

```bash
stack run senbazuru-material-study -- --body-contact build/fold-material/body-subdivision build/fold-material
```

Open `build/fold-material/body-contact.html`. This reads the saved subdivision
report, full trace and seed/step-1/step-2 FOLDs; it does not rerun the continuation.
Material identities, exact holds, measurements and trace positions must agree
before output is written. Source and output directories must not overlap.
Select one of the three first reported crossing pairs, then actual-size context,
a shared magnified crop or sampled height gaps. The chart caps large gaps at its
edge; the table and JSON preserve their full values. Source bytes are copied
under `body-contact/source`. No acceptance criteria or solver policies change,
and no route between checkpoints is certified. See [the diagnosis](notes/body-contact-diagnosis.md).

### Saved body-correction replay

```bash
stack run senbazuru-material-study -- --body-replay build/fold-material/body-subdivision build/fold-material
```

Open `build/fold-material/body-replay.html`. Reuse the existing subdivision
archive; do not rerun its solver to produce this page. The command replays
correction 2 at 31 fractions, remeasures unchanged cost and geometry checks,
and selects the largest fraction passing both. The original quarter-step and
unchanged start remain controls. All candidates are numerical trials, not a
physical folding animation or converged endpoint.

The gallery offers fixed full-sheet views, magnified crossing pairs, separate
costs, contact reports and every candidate FOLD. Source bytes stay unchanged
and are copied under `body-replay/source`; mismatched archives and overlapping
source/output directories are refused before writing. See
[the result and limits](notes/body-correction-replay.md).

### Geometry-gated body continuation

```bash
stack run senbazuru-material-study -- --body-geometry build/fold-material/body-subdivision build/fold-material
```

Open `build/fold-material/body-geometry.html`. This explicitly runs one
continuation of at most forty corrections from saved subdivision step 1.
Reuse that archive; do not rerun `--body-subdivision`. The new opt-in gate
requires both total cost descent and the existing independent geometry checks
on each accepted candidate. Material, exact holds, penalty weights, contact
orders, tolerances and full-proposal convergence are unchanged. A failed search
stops with the retained mesh and is not success.

Source bytes and the original forty-step trace are copied unchanged under
`body-geometry/source`. New returned meshes, complete proposal/refusal trace,
separate costs, body depth, crease angles and attachment positions accompany
matched full-sheet and magnified views. The counter restarts at zero for the
saved shape; it counts numerical corrections, not folding instructions. No
continuous motion or full-crane inflation is certified. This expensive run is
outside CI; small fixtures test the acceptance behavior. See
[the study note](notes/body-geometry-continuation.md).

### One contact-aware body correction

```bash
stack run senbazuru-material-study -- --body-direction build/fold-material/body-geometry build/fold-material
```

Open `build/fold-material/body-direction.html`. Reuse the saved blocked
continuation archive; do not rerun its earlier solves. This opt-in comparison
computes one constrained direction at pair 22–63 and one matched unconstrained
control, alongside the archived ordinary proposal. It evaluates all 31 search
fractions under the same cost, material, exact holds and geometry limits. Only
a verified quadratic may supply a selected trial; full proposed movement still
determines equilibrium. The new guard preserves a tiny negative starting gap's
first-order floor without changing its measured value or the tolerance.

The export keeps every trial FOLD, separate costs, angles, attachment positions,
raw corrections, quadratic equations and residuals. Actual-size and magnified
overlap/contact-tip views share cameras and scales; large diagnostic trials
can leave the fixed tip crop. Original source bytes are copied unchanged into
`body-direction/source`. This is not a continuation, a whole-crane solve or a
continuous motion certificate. It is outside CI. See
[the result and next blocker](notes/body-contact-direction.md).

### Two contact pairs in one body correction

```bash
stack run senbazuru-material-study -- --body-pairs build/fold-material/body-geometry build/fold-material
```

Open `build/fold-material/body-pairs.html`. This uses the same saved blocked
shape as `--body-direction`; it does not rerun the earlier continuation.
The archived proposal, matched unconstrained quadratic and guard for 22–63
remain controls. One additional quadratic guards both 22–63 and 14–55, with
the same equations, damping and budget. Each direction receives the same 31
trial fractions and unchanged cost, geometry and equilibrium gates.

Select either contact pair for fixed overlap and tip close-ups, or use the
actual-size side/top/underside views. The constraint table identifies each
corner's pair, starting gap and role in the selected direction. Source ids
in the quadratic contact report index that direction's `constraintIds` list,
which points into the shared `constraints` array in `checks.json`. This
mapping keeps the single-pair control distinct from the two-pair calculation.
Every trial FOLD, separate cost, raw correction and original archive is kept
under `body-pairs`. This remains an opt-in direction comparison, not a settled
body opening or a continuously checked motion. See
[the comparison](notes/body-contact-pairs.md).

### A third contact pair at the saved body shape

```bash
stack run senbazuru-material-study -- --body-third build/fold-material/body-geometry build/fold-material
```

Open `build/fold-material/body-third.html`. This adds pair 46–70 to the same
saved blocked shape used by the one-pair and two-pair comparisons. It does
not start from their accepted trial, or rerun the earlier continuation. All
four previous directions remain controls. The new direction adds only this
pair's overlap-corner inequalities; the material, objective, exact holds,
damping, work budget, 31 fractions and acceptance gates remain unchanged.

Select any of the three pairs for fixed overlap and tip views. The page names
crossing pairs from the full geometry check, even when the displayed pair
passes. Every trial mesh, separate cost, raw correction, contact row and
original archive is retained under `body-third`. This is an opt-in direction
comparison, not a converged body opening, general contact-discovery policy or
certified flexible motion. See [the result](notes/body-third-contact.md).

### Short body corrections with refreshed guards

```bash
stack run senbazuru-material-study -- --body-short build/fold-material/body-geometry build/fold-material
```

Open `build/fold-material/body-short.html`. This validates the same saved blocked
body archive, then attempts at most ten corrections. Each retained shape gets
fresh material equations and guards for 22–63, 14–55 and 46–70, using the
unchanged weights, holds, 31 fractions and acceptance limits. An unverified
quadratic or exhausted search preserves the last valid shape and stops.

The gallery distinguishes retained shapes from trials, displays separate costs
and contact gaps, and offers all three pairs at fixed magnifications alongside
actual-size drawings. `body-short/checks.json` and `trace.json` keep raw
corrections, equations and all refusals; the source archive is copied unchanged.
This opt-in continuation does not discover contacts, certify intervening motion
or model the omitted crane's loads. See [the result](notes/body-short-corrections.md).


### Inspect the final saved body-contact refusal

```bash
stack run senbazuru-material-study -- --body-final build/fold-material/body-short build/fold-material
```

Open `build/fold-material/body-final.html`. This reads the ten-correction
archive, rechecks all 310 trials without solving, and compares the start of
attempt ten with its retained fraction and next larger refused fraction.
Fixed crops mark vertex 27 and the separate overlap-gap corner at pair 46–70.
A numerical chart magnifies distance to the plane threshold; paper drawings
retain their original coordinates. JSON contains all six signed plane
distances, intersection endpoints, overlap witnesses and remeasured checks.
Original source reports and FOLD files are preserved under `body-final/source/`.
No solver, geometry tolerance, layer order or equilibrium criterion changes.
This is an inspection of numerical trials, not a certified folding motion.
See [why the two contact measurements differ](notes/body-final-contact.md).


### Compare one additional body plane guard

```bash
stack run senbazuru-material-study -- --body-plane build/fold-material/body-short build/fold-material
```

Open `build/fold-material/body-plane.html`. This validates the same saved
archive and rebuilds the final attempt's material equations and twelve overlap
guards exactly. It solves one new quadratic with an additional local
vertex 27 → plane 70 guard, and compares all 31 fractions against the archived
three-pair control. No continuation runs. The gallery offers a shared fraction
or each direction's selected trial, fixed contact crops, actual-size paper,
guard activity and actual-versus-predicted plane distance. `body-plane/checks.json`
retains all rows, corrections and measurements; source files are copied unchanged.

The vertex lies outside the finite triangle, so this is a conservative local
policy, not automatic contact discovery. The signed-distance floor constrains
the linear prediction; actual positions must still pass every unchanged
geometry and cost check. A tiny passing fraction is not a settled endpoint or
a certified motion. See [the result and remaining limit](notes/body-plane-guard.md).


### Explain the saved plane-distance loss

```bash
stack run senbazuru-material-study -- --body-plane-loss build/fold-material/body-plane build/fold-material
```

Open `build/fold-material/body-plane-loss.html`. This reads the successful
archived comparison from #345, validates both proposals and all 62 trial
meshes against their stated fractions and unchanged paper checks, and computes
centroid-based distance accounting. It calls no quadratic or continuation
solver. Incomplete trials or inconsistent geometry and measurements are refused before
output is written.

Both directions share a fraction and paper view. Original FOLDs and six SVG
views per state are copied unchanged; new numerical charts show rotation,
interaction and rounding beyond the linear prediction. `body-plane-loss/checks.json`
retains all terms, normal vectors, second-order estimates and original reports.
The decomposition uses a stated reference point, not unique physical forces.
Second-order predictions are diagnostics; the original acceptance and equilibrium
criteria remain in force. See [the result](notes/body-plane-loss.md).

### Restore one saved body trial

```bash
stack run senbazuru-material-study -- --body-restoration build/fold-material/body-plane build/fold-material
```

Open `build/fold-material/body-restoration.html`. The shared archive reader
checks the original comparison before one minimum-movement projection repairs
the refused additional-guard 1/128 trial. It targets the original vertex
27–plane 70 distance, with exact holds excluded. No main material direction,
continuation or repeated restoration is solved.

The gallery compares the saved start, passing 1/256, refused 1/128 and repaired
candidate, with six shared-camera SVG views and FOLD exports.
`body-restoration/checks.json` includes raw correction vectors, plane derivatives,
predicted/actual distances, original/refreshed guard margins and separate costs.
Geometry and actual-cost criteria remain unchanged; a passing candidate is not
an equilibrium or a checked motion. See [the result](notes/body-contact-restoration.md).

### Compute one fresh direction after the saved repair

```bash
stack run senbazuru-material-study -- --body-fresh build/fold-material/body-restoration build/fold-material
```

Open `build/fold-material/body-fresh.html`. The reader validates the saved
repair and its unchanged control chain before computing one material direction.
It refreshes the same twelve overlap guards and vertex 27–plane 70 guard,
keeping the original material, exact holds, weights and quadratic budget.

The gallery compares the repaired start with all 31 trial fractions. Six shared
views include the contact tip and actual drawing size. `body-fresh/checks.json`
contains the refreshed rows, full proposal, quadratic report and contact
multipliers, separate costs, all-pair geometry and actual/predicted plane
distances. `body-fresh/source/` retains the validated source bytes.

Only a verified quadratic can select a trial; the trial must pass geometry and
lower actual cost from the repaired start. Full proposed movement still decides
equilibrium. This opt-in study performs no additional restoration or continuation
and adds no material solve to the default test suite. Numerical trial positions
are not a certified motion. See [the result](notes/body-fresh-direction.md).

### Repair the fresh direction's saved refused trial

```bash
stack run senbazuru-material-study -- --body-fresh-restoration build/fold-material/body-fresh build/fold-material
```

Open `build/fold-material/body-fresh-restoration.html`. This reads the saved fresh
direction and validates its 31 fractions and earlier source chain without
solving it again. It applies one minimum-movement repair at fresh 1/128,
restoring vertex 27's predicted distance to plane 70 toward this direction's
repaired starting distance. The original start and passing 1/256 stay as controls.

`body-fresh-restoration/checks.json` records raw and installed movement, original
and refreshed guard margins, separate costs and all-pair geometry. The four
states have FOLD exports and six shared-camera views. Source bytes are copied
unchanged. One algebraic repair runs, with no new material direction, repeated
repair, continuation or altered threshold. A passing candidate remains distinct
from equilibrium or a certified motion. See [the result](notes/body-fresh-restoration.md).

### Body corrections with one repair per trial

```bash
stack run senbazuru-material-study -- --body-restoration-loop build/fold-material/body-fresh-restoration build/fold-material
```

Open `build/fold-material/body-restoration-loop.html`. This authenticates the
fresh repaired archive, then runs at most ten material corrections. Each
verified direction gets the original 31-fraction search budget and at most one
plane-distance repair per refused trial. Only a candidate passing unchanged
original/refreshed guards, actual geometry and cost descent is retained.
A tiny selected fraction or repair cannot establish equilibrium.

Select a correction, its visited original/repaired trials and one of six views.
All cameras, scales and contact crops stay fixed. The output directory retains
source bytes, FOLD/SVG files, separate costs and `checks.json`/`trace.json`.
Failed repairs and fractions remain diagnostic; no automatic pair discovery,
production solver change, whole-crane inflation or continuously checked flexible
motion is provided. See [the result](notes/body-restoration-loop.md).

### Inspect the saved 55–93 refusal

```bash
stack run senbazuru-material-study -- --body-contact-55-93 build/fold-material/body-restoration-loop build/fold-material
```

Open `build/fold-material/body-contact-55-93.html`. This opt-in diagnostic
validates the saved ten-correction loop and its source chain, then copies
correction ten's start, refused 1/64 and passing 1/128. It does not run another
solve or repair. The source and output archive directories must be separate.

The gallery locates triangles 55 and 93 in material coordinates and compares
six signed plane distances, overlap corners and their derivatives. Pair order
is 93 below 55. Hypothetical overlap guards are evaluated along the saved
direction; none is installed, and all original acceptance decisions remain
unchanged. Enlarged views label vertex 30 and corners 4 and 5; paper views
retain the original camera, scale and bytes. The result does not certify
continuous motion, equilibrium or whole-crane contact. See
[the diagnosis and proposed comparison](notes/body-contact-55-93.md).

### Compare six additional body-overlap guards

```bash
stack run senbazuru-material-study -- --body-fourth-pair build/fold-material/body-restoration-loop build/fold-material
```

Open `build/fold-material/body-fourth-pair.html`. This opt-in experiment checks
the complete saved loop before computing one new direction from correction
ten's start. It appends the six 93-below-55 overlap guards after the original
thirteen. The control reuses the saved direction; it is not solved again.
Both use the same largest-first fractions, one permitted plane repair per
refusal, material settings and actual geometry/cost checks. Repair refreshes
all named overlaps, including the added pair. Every visited raw or repaired
state has FOLD, measurements and six SVG views. The output keeps source assets
unchanged under `body-fourth-pair/source/`; source and output must be separate.
No subsequent direction, new plane guard, changed tolerance or continuous
motion is included. See [the result](notes/body-fourth-pair.md).


### Inspect the saved guarded 14–55 refusal

```bash
stack run senbazuru-material-study -- --body-contact-14-55 build/fold-material/body-fourth-pair build/fold-material
```

Open `build/fold-material/body-contact-14-55.html`. This diagnostic authenticates
both saved directions and their source chain, then compares the start, passing
1/8 and refused 1/4 from the nineteen-guard direction. It runs no material solve,
installs no repair and changes no acceptance decision. The source and output
archive directories must be separate.

Material coordinates locate triangles 14 and 55. Fixed enlarged views mark
corner 0 and their finite intersection; paper views retain their original
bytes, camera and scale. Tables distinguish all six signed plane distances,
the four actual/predicted overlap gaps and the intersection-length threshold.
The inherited order is 55 below 14. Source assets are copied under
`body-contact-14-55/source/`. This inspection does not certify equilibrium,
continuous motion or whole-crane contact. See [the result](notes/body-contact-14-55.md).

### Restore one guarded overlap gap

```bash
stack run senbazuru-material-study -- --body-overlap-restoration build/fold-material/body-fourth-pair build/fold-material
```

Open `build/fold-material/body-overlap-restoration.html`. This opt-in experiment
authenticates the saved nineteen-guard comparison, retains its start, passing
1/8 and refused 1/4, and applies one minimum-movement overlap repair at the
refused trial. No new material direction, continuation or retry runs.

The repair targets 14–55 corner 0's original gap, then checks all nineteen
original guards, eighteen refreshed overlaps, actual target, material and
all-pair contact. The exported candidate clears the crossing but fails three
neighboring guard checks, so remains diagnostic. JSON records separate costs,
guard margins, raw and installed corrections. Paper views share camera and
scale; annotations use a fixed crop. Controls and source assets keep their
bytes under `body-overlap-restoration/` and its `source/` directory. Source and
output must be separate. No equilibrium, continuously checked motion or
whole-crane opening is certified. See [the result](notes/body-overlap-restoration.md).
