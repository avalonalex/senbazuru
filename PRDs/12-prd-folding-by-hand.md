# 12 — Folding by hand: play with paper, then render it as paper

Written 2026-12-04 against `a28b493`; requirements only. The one thing built is a
throwaway spike, draft PR [#697](https://github.com/avalonalex/senbazuru/pull/697),
on branch `spike/fold-by-hand`, and this file is written from what it showed.
It answers the owner's request of that day, after the hiatus that followed
#696:

> may be have an interactive application that we can play with simulated paper
> can be a great idea … for an activity like origami, may be we need to
> seriously consider a way for a human user to interact with rather than
> manipulate formal definitions of FOLD, the formal definitions of FOLD is
> important too, but origami is foremost an activity

The owner's later answers the same day shaped it, and are recorded as owner
decisions 80–84 in [§Open questions](#open-questions-for-the-owner):

- interactive use like [Origami Simulator](https://origamisimulator.org), which
  the owner judges "a lot less believable";
- a **Render** button that produces the believable version;
- interactive speed may be given up for the believable version, "as long as we
  can render a realistic video and realistic svg at the end".

The target look is a clip from the video accompanying Narain, Pfaff and O'Brien
2013, from 0:48 to 1:16 of <https://www.youtube.com/watch?v=1zWeYgRsMbU>, which
the paper calls the *Folds* example (its Figure 5). The owner took ten
screenshots of it.

Nothing under `PRDs/` edits any other file. Terms new to this file are defined
in [§Words](#words-this-file-uses). Terms already in use keep their meanings:
the [glossary](../docs/glossary.md),
[glossary-additions](glossary-additions.md), **SKETCH** and **UNVERIFIED**
([glossary-additions](glossary-additions.md#code-and-tests)).

## Summary

**Two modes share one record.** You fold by hand in a browser. Every gesture
becomes one line of an ordinary `.foldseq`, which the existing runner checks
and performs exactly. The record never holds anything else.

- **Play** shows the paper moving, quickly and roughly, with springs in the
  style of Origami Simulator. Panels stay nearly flat, creases swing toward
  their angles, and nothing is saved from the motion.
- **Render** takes the same `.foldseq` offline. It simulates each step as a
  real sheet that bends, creases plastically where it is pressed past a limit,
  springs back partway, and carries its old creases into new folds. It writes a
  video and a realistic SVG. A render may take hours.

Play and Render can never disagree about *what* was folded, only about how
real it looks.

**The spike showed three things**
([§What the spike showed](#what-the-spike-showed)):

1. A drag maps naturally onto `fold in front P to Q`: bring this point of the
   paper to that one.
2. Re-running the whole source on every gesture costs a few milliseconds at
   the spike's sizes. That is a single reading, **UNVERIFIED**.
3. **Milestone M4 is on the critical path.** After the first fold, most
   natural second folds cross folded paper where no crease runs yet. They need
   creasing through layers, which at the spike's commit, `0b519f3`, was
   refused as not run yet, in `Run.creaseAcross` (`Run.hs:767-771` there).
   N14 of the [M4 plan](m4-plan.md) has since built it.

**Render reuses PRD 11's shape track and adds two things.** PRD 11 already
plans the sheet energy, the Newton solver and contact that keeps paper out of
paper ([11 §3](11-prd-refined-final-forms.md#3-the-shape-track)). This file adds:

- **plasticity:** a crease's rest angle moves when it is bent past a yield
  limit, and the paper there weakens (Narain 2013);
- **a press:** a moving obstacle, such as the clip's rolling pin, that pushes
  the paper flat.

**Haskell stays the language of Render**, as PRD 11 §7 decided for its
solver, with a measured stop rule
([§Is Haskell the right language](#is-haskell-the-right-language-for-the-simulation)).
Play's springs run in the browser, because they are presentation, like the
three.js viewer that already exists.

## Words this file uses

- **Play mode.** The interactive page: drag to fold, with quick approximate
  motion.
- **Render.** The offline job, started by a button, that simulates a whole
  `.foldseq` as a sheet and writes a video and an SVG.
- **Bar-and-hinge model.** The model Origami Simulator uses. Each mesh edge is a
  stiff spring, a *bar*, that resists stretching. Each crease is a spring that
  pulls its fold angle toward a target. Each panel's diagonals are stiff
  springs that keep it nearly flat. It is fast because every spring is local.
- **Plastic yield.** Paper bent gently springs back flat. Bent past a limit, it
  keeps part of the bend. The limit is the *yield curvature*, κ. The part kept
  becomes the crease's new *rest angle*, the angle it relaxes to when let go.
- **Damage.** Paper creased once bends more easily there afterwards. Narain
  tracks this as a number δ per triangle that grows as the paper yields. It
  divides the bending stiffness by 1 + γδ, where γ says how much the material
  weakens.
- **Springback.** The fold opens partway when released, because the rest angle
  stays short of the angle the paper was pressed to.
- **Guided crease.** The exact crease line from the `.foldseq`, cut into
  Render's mesh and given a lower yield curvature, so that the paper yields
  there first. It is *guided*, not forced: the paper beside it may still yield
  if it is bent hard enough.
- **Press.** A moving obstacle that pushes paper flat during Render, as the
  rolling pin does in the clip.
- **Snap.** Moving a pointer position onto the nearest point the sequence
  language can name exactly: a vertex, a point on a crease or edge, or a simple
  fraction of the sheet.

## The clip, frame by frame

From the owner's screenshots, in the video's order. The frames without a
timestamp are placed where they most likely belong.

| Time | What happens | What it requires |
| --- | --- | --- |
| 0:48 | A flat sheet, two corners pinned | A sheet at rest; pins as loads |
| ~0:50 | One corner is carried over to the other. The paper curves like a cone, with no crease | Elastic bending; nothing yields yet |
| ~0:52 | A rolling pin presses it. A sharp crease forms along the diagonal, and the inset mesh refines along it | Contact with a moving press; plastic yield; a fine mesh at the crease |
| 0:56–0:59 | It settles as a loose triangle with a soft bulge, not a flat book | Springback; contact between the two layers |
| 1:05 | Released and opened, it springs partway back | The rest angle kept, short of flat |
| ~1:07 | Laid flat, it still shows the crease. The inset shows one line | The crease remembered while flat |
| 1:10 | The other diagonal is folded the other way and pressed | A second crease crossing the first |
| ~1:16 | The inset shows an X, one line blue and one red, with a knot of small yields where they cross, and wrinkles near the edges | Detail that emerges from the material |

The paper's text describes the same example: after the first fold the mesh has
"extremely fine, narrow elements along the crease and large elements over the
remaining smooth areas", and the second fold "produces some secondary
deformations in the sheet". Its Table 1 gives the example an average of 3,670
triangles and 22.8 s per frame: 9.43 s integration, 7.28 s plasticity, 4.31 s
collision and 0.14 s remeshing. Those are their numbers, on their 2013 hardware,
with the TAUCS sparse Cholesky solver. We have measured nothing of our own.

## What the spike showed

The spike is `study/fold-by-hand/` on draft PR #697: a local `warp` server,
about 380 lines, and one HTML page with no dependencies. Its README says how to
run it.

**How it works.** The server holds the session as `.foldseq` text. On every
gesture it re-runs the whole source through `parseSequence`, `checkSequence`,
`elaborate` and `runSequence`, and writes the result with `writeSequence`. It
sends the page what `Origami.Visible.visibleForm` says can be seen: regions,
with which side of the paper each shows, and edges. The page draws them in SVG
and sends drags back. No paper is computed in JavaScript.

**Findings**, each from the spike's own runs. A headless Chrome script drove
real pointer drags and took screenshots, and every screenshot was read:

1. **A drag is `P to Q`.** The server maps the pointer onto the top layer under
   it, through the face's material coordinates, and names that point on the
   sheet. At the north-west corner of a sheet folded along its diagonal, it
   correctly names the paper on top "corner south-east".
2. **Speed is not the problem at this size.** A preview or commit took 1–6 ms
   for sessions of up to seven steps, re-running everything. Single readings,
   **UNVERIFIED**.
3. **Snapping is required, not polish.** Owner decision 2 refuses a typed point
   within 1e-3 sheet lengths of a vertex but not on it, and a pointer is never
   exact. A snap radius of 0.03 sheet lengths missed by hand. 0.05 worked. That
   is one person's feel, **UNVERIFIED**.
4. **M4 blocks most second folds.** A fold whose line crosses folded paper where
   no crease runs is refused as not run yet (`Run.hs:767-771` at `0b519f3`, in
   `Run.creaseAcross`). So is choosing
   the layers to fold, M4's selectors. Folds along existing creases do run
   through layers, so pre-creasing first works. *Since N14 of the
   [M4 plan](m4-plan.md) the first half no longer holds:* such a fold runs,
   creasing the flap containing its first point. This item first cited `Resolve.hs:603`, in `hingeAlong`, which was
   a backstop behind that refusal (the plan's finding 2). The selectors are still refused.
5. **The record says geometry, not intent.** A drop just off the paper became
   `fold in front [centre, corner south-east] moving corner south-west`: the
   right fold, by an odd name. Points that snap to nothing come out as
   fractions like `(1/33, 1/49)`.

## Goals

1. Fold a square by hand and get a `.foldseq` that `senbazuru run` accepts,
   with every move checked exactly.
2. See the paper move while playing: in 3D, quickly, roughly.
3. Press Render and, some time later, get a video and an SVG that look like the
   clip.
4. Keep the record and the look apart, so the exact core stays testable. That is
   the argument for staying rigid in
   [#64](https://github.com/avalonalex/senbazuru/issues/64): a compliant core
   "replaces numbers you can check with numbers you can only eyeball". Here
   nothing compliant is ever the record.
5. Leave room for the owner's interest in inflatable and deformable models, the
   water bomb first ([#106](https://github.com/avalonalex/senbazuru/issues/106)).

## Non-goals

| Out of scope | Why |
| --- | --- |
| Render at interactive speed | Owner decision 83 gives it up for the look |
| Recording the hand's motion and replaying it in the video | The film is made from the `.foldseq` alone, so every existing example and every hand session films the same way (owner decision 88) |
| Editing a crease pattern directly | Oriedita and others do it well ([related projects](../docs/related-projects.md)); this is folding, not drafting |
| Creases that land somewhere the `.foldseq` does not say | Render's creases are guided (owner decision 89). Free creasing is research, row R |
| Cutting, gluing, tearing | Not origami as the project treats it |
| Calibrated paper; wet folding | As [D18](decisions.md#d18-non-goals): Render's stiffnesses are illustrative |
| Several people folding one sheet | No case for it yet |

## Design

### 1. The record: one `.foldseq`, written by gestures

- **R-12-1.** Every committed gesture appends one step to the session's
  `.foldseq`, and the server re-runs the whole source. The live state is always
  what `senbazuru run` would compute from the text shown. Undo removes the last
  step.
- **R-12-2.** A drag from P to Q writes `fold in front P to Q`, or `behind`. A
  drag held with shift writes `pre-crease`. A drop off the paper writes
  `fold [A, B] moving P`, with A and B on the fold line. Turn over, rotate and
  unfold write the existing forms.
- **R-12-3.** P is the top layer under the pointer at press, named by its sheet
  position. Q is where the pointer is released, on the same picture.
- **R-12-4.** Points snap before they are written, in this order: a vertex
  within the snap radius; a point on an existing crease or edge; a simple
  fraction (denominators 2, 3, 4, 6, 8, 12, 16); otherwise a rational close to
  the pointer. The snap radius is a setting, default 0.05 sheet lengths until
  measured.
- **R-12-5.** Points are written by name when they have one (`corner
  south-west`, `centre`, `midpoint of edge north`), and as `(n/d, n/d)`
  otherwise. Points on a crease are written as constructions on it once the
  language can name them (the `end of crease of NAME` and `meet L1 L2` forms
  are refused as not run yet today,
  [`Resolve.hs:176-177`](../src/Senbazuru/Sequence/Resolve.hs#L176-L177)).
- **R-12-6.** A refused gesture changes nothing, and the page shows the
  runner's own `Explain` text. The page never decides a fold is impossible by
  itself.
- **R-12-7.** While dragging, the page asks the server for a preview of the
  fold under the pointer, one request in flight at a time, and draws the
  answer. A preview is never kept.
- **R-12-8.** The session downloads as `.foldseq` and as the `.fold` it writes,
  and a `.foldseq` can be opened to continue folding.

### 2. Play mode's motion

- **R-12-9.** When a fold is committed, the page animates the paper from the
  state before to the state after with a bar-and-hinge model in the browser:
  bars along every edge, creases pulled toward their target angles, panels
  held nearly flat. The exact after-state is the target. The animation ends by
  snapping to it.
- **R-12-10.** The motion is presentation only, as the three.js viewer is
  (`study/gltf/viewer.html`). It decides nothing, it is never saved, and no
  test reads it. This is a stated exception to "do the geometry in Haskell",
  like `Render.Gltf`'s exception to `Diagram`: physics that only moves pixels
  between two states Haskell computed exactly.
- **R-12-11.** While dragging, before release, the paper may bend toward the
  pointer under the same springs, so the preview feels like paper rather than a
  sheet of card. The exact preview of R-12-7 is drawn on top as the fold line.
- **R-12-12.** The view is 3D, with orbit, turned over by `turn over`, using
  the same paper colours for the two sides as `Diagram.Style`.
- **R-12-13.** The bar-and-hinge model is reimplemented from Ghassaei, Demaine
  and Gershenfeld 2018. Origami Simulator's code is MIT, so its ideas and,
  with attribution, its code are usable. The first is preferred, so that the
  springs are code this project explains.

Whether Origami Simulator keeps paper out of paper is **UNVERIFIED**. Play mode
does not need it to: the exact state it lands on has a checked layer order.

### 3. Render

#### 3.1 What it simulates

- **R-12-14.** Render takes a `.foldseq` and simulates each step as a sheet,
  with PRD 11 §3.1's energy: a membrane that is a material, discrete-shell
  bending, creases as springs, and a contact barrier with the paper's thickness
  as its floor.
- **R-12-15.** **Plasticity, after Narain 2013.** Each triangle carries a plastic
  bend strain Sp. After each accepted step of the solve, where the elastic part
  of the bend, Se = S − Sp, exceeds the yield curvature κ, Sp moves toward S by
  the excess, and the triangle's damage δ grows by the excess over κ. Rest
  angles are recovered from Sp. Bending stiffness is divided by 1 + γδ. Narain
  used κ = 200 m⁻¹ and γ = ½ for paper. The equations are the paper's (1)–(3),
  reimplemented: ARCSim's licence allows non-profit use only, so it is never
  vendored or copied.
- **R-12-16.** **Guided creases.** Each fold's exact crease line is cut into the
  mesh before the fold is simulated, and its triangles get a yield curvature
  lower than the sheet's. The ratio is a setting, measured in P3.
- **R-12-17.** **Loads come from the moves.** A `fold P to Q` becomes pins that
  carry P to Q along a path, then a press that sweeps the folded part flat,
  then release. A `pre-crease` adds an unfold after the release. The paths are
  generated from the move, never recorded from a hand.
- **R-12-18.** **Quasi-static, not dynamic.** Each frame is an equilibrium found
  by PRD 11's path driver
  ([11 §3.3](11-prd-refined-final-forms.md#33-one-path)), with plastic updates
  between frames. Narain integrates in time. The clip's look comes from
  yielding and springback, which an equilibrium path has. Paper flying through
  the air does not appear in it. Inertia is row R.
- **R-12-19.** **The mesh is refined near creases.** At least along guided
  creases, as the clip's inset shows. Narain's general adaptive remeshing,
  which refines wherever the sheet bends, is row R, needed only for the
  emergent detail.

#### 3.2 What it writes

- **R-12-20.** A video: one frame per accepted state of the path, rendered as
  offline stills by [PRD 11 §2.2](11-prd-refined-final-forms.md#22-3d-viewer-and-offline-stills)'s route (owner decision 20's default, a Mitsuba
  script under MIT), encoded by an external program. The encoder's licence *as
  built* gets a row in `docs/related-projects.md`, as AGENTS.md requires.
- **R-12-21.** A realistic SVG of the final state. Its meaning is owner decision
  85. The recommended default: the book-style line drawing drawn on the
  simulated shape, PRD 11's F7, so that bends and bulges show in the lines; a
  shaded vector picture second.
- **R-12-22.** Each frame's mesh, so that a frame can be checked: by PRD 11's
  paper screen, and by an in-repo check that no paper passes through paper.

#### 3.3 The button

- **R-12-23.** Render runs as a background job on the server. The page shows its
  progress (step, frame and the time per frame so far) and offers the video and
  SVG when done. Play continues meanwhile. A new render of the same source and
  settings replaces the old one.

### 4. Where it lives

| Piece | Where | Why |
| --- | --- | --- |
| Play server | A new executable, `senbazuru-play`, or a `senbazuru play` verb (owner decision 87) | A front end like the CLI: it reads and writes text and calls the library |
| Picking paper under the pointer, snapping, naming points | Library, `Origami.Pick` (**SKETCH**) | Pure geometry on a state, property-testable; the spike's `sheetPointAt` and `snapped` |
| Play page and its springs | A static page served by the play server; three.js | Presentation (R-12-10) |
| Plasticity, the press, the guided mesh | Where PRD 11's F4 puts `Material.*` | One solver for both strands |
| Video stills | PRD 11's offline stills route | Decided there |

The direction of [docs/architecture.md](../docs/architecture.md) holds: the
library knows nothing about the server, and nothing in the browser decides
anything about paper.

### 5. Is Haskell the right language for the simulation

The owner asked. The short answer: **yes for Render, with a stop rule; no for
Play's springs**, which run in the browser anyway.

**What the evidence says.**

- **The study's slowness is data structures, not the language.** At 6,912
  unknowns, factorising and solving once took 61.7–66.5 s with the study's
  `SparseSolve`, which stores rows as `IntMap`s and factors as lists. A readable
  Haskell up-looking LDLᵀ with an AMD ordering took 0.27–0.29 s, over 200 times
  faster, in the same language
  ([11 §7](11-prd-refined-final-forms.md#7-where-it-lives),
  re-run by [V](research/V-verification.md)).
- **Good Haskell is still slower than the best C++.** Eigen's `SimplicialLDLT`
  took 72 ms on the same system, about 4 times faster, and CHOLMOD took 15–17
  ms, about 18 times faster.
- **The quick tier's profile points the same way.** 65% of its time and 81% of
  its allocation was measuring contact, mostly arithmetic on a derivative type
  held in `IntMap`s
  ([crane-solve-profile](../docs/notes/crane-solve-profile.md)). Unboxed arrays
  would address that.
- **The derivatives can be fast.** A hand-written hyper-dual number gave a
  12-input hinge Hessian in 39–40 µs, against 0.5–3.6 ms with the `ad` package
  ([H7](research/H7-tooling.md) findings 7–8).

**What that means for Render.** The clip's 3,670 triangles have about 1,800
vertices, so about 5,500 unknowns, the scale of the measurement above. Narain
spent 22.8 s a frame. If our solve runs 4–18 times slower than theirs, which is
the gap measured for the factorisation alone, a 10-second clip of 300 frames
takes 8–34 hours, against their 1.9. That is offline, as owner decision 83 allows,
but long enough that the speed matters. These figures are **UNVERIFIED**: they
compare different solvers on different machines.

**What Haskell lacks.**

- No mature sparse direct solver in the ecosystem: we write our own, as PRD 11's
  F3 plans.
- No GPU path in practice.
- No collision-detection library: CCD and a broad phase are ours to write.

Each of those is also what the project's learning goal asks to be written and
explained here (11 §7). The real alternative would be Rust: `faer` (MIT) has
sparse Cholesky, and Rust compiles to WebAssembly, so one codebase could serve
Render and Play. The cost is a second language in a learning project about
Haskell, and an FFI boundary.

**The recommendation is owner decision 91.** Keep Render in Haskell, written
with unboxed arrays from the start. P3 measures the time per frame on the clip's
single diagonal fold. If that measurement extrapolates to more than 48 hours for
the clip, the language is asked again, with the number, before P4 starts.

## Milestones

P for *play*, to keep them apart from M0–M8 and PRD 11's F0–F7. Effort: S a
few days, M one to two weeks, L three to six weeks, XL more.

| P | Delivers | Effort | Gate to leave it |
| --- | --- | --- | --- |
| **P0** | The spike (#697) and this file; owner decisions 80–84 recorded | S | done when this file merges |
| **P1** | Play, exact and flat: the spike rebuilt as a real front end (R-12-1 to R-12-8); `Origami.Pick` in the library with property tests; snapping to creases and edges; open a `.foldseq` | M | A hand-folded blintz and a hand-folded helmet, both of which run today, each save a `.foldseq` that `senbazuru run` accepts and whose page matches the checked sequence's (`test/golden/blintz.foldseq`; the helmet of [usage](../docs/usage.md#checked-helmet-sequence)); after M4, the same for a model whose folds go through layers |
| **P2** | Play's motion: a 3D view and the bar-and-hinge springs (R-12-9 to R-12-13) | M | Every committed fold of P1's two models animates and ends on the exact state; the springs' parameters and their source are in the page's header |
| **P3** | Render, one fold: plasticity (R-12-15), the guided crease (R-12-16), pins and a press (R-12-17), on a single sheet with no layer contact beyond the two halves of one fold; frames and a video | L | **Go/no-go**: the clip's first half (one diagonal folded, pressed, released and opened) shows a soft bend before the press, a springback angle between 10° and 60° after release, and a crease line still visible when flat; time per frame measured over 3–5 runs |
| **P4** | Render, many folds: the X, guided creases crossing; contact between layers from PRD 11's F4; the Render button and job (R-12-23); the realistic SVG (R-12-21) | L–XL | A-12-3 and A-12-4 |
| **P5** | Inflation: the water bomb, with PRD 11's F6 | L | PRD 11's F6 gates |
| **R** | Research: free creases with Narain's adaptive remeshing; inertia; Stein, Grinspun and Crane 2018's hinge measure to place crimps | — | Each its own bounded study |

**Order.**

- P0 → P1 → P2.
- M4 → the second half of P1's gate, and to anything much past a first fold.
- P0 → P3, in parallel with P1 and P2.
- P3 → P4. P4 waits on PRD 11's F2 go/no-go and F4.
- P5 waits on PRD 11's F6a.

**Stop rule.** If P3's go/no-go fails within its declared budget, P4 does not
start. Play stays exact with its springs, and the gap is written up as a note.

## Proposed amendments to the decision record

| Decision | Change | Why |
| --- | --- | --- |
| [D18](decisions.md#d18-non-goals) | Sliding contact and pressure stop being non-goals for Render; they stay non-goals for the runner and the exact core | Layers resting on layers need contact, and the owner's inflatable models need pressure (owner decision 86) |
| [D19](decisions.md#d19-realistic-rendering) | Add a fidelity value for "simulated with plasticity" | A render's output must say how it was made, as PRD 08's fidelity axes require |
| §8 Milestones | Add P0–P5 beside M and F, with the order above; note that M4 now gates P1 | M4 is on the critical path for hand folding |
| §8 row R | "springback rest angles" moves out of research into P3 | This file specifies it |

## Acceptance criteria

| # | Test | Fails if |
| --- | --- | --- |
| A-12-1 | P1's gate: hand-folded blintz and helmet; their `.foldseq` run with `senbazuru run`, and their pages compared with the checked sequences' | a saved file is refused, or draws differently |
| A-12-2 | Property tests on `Origami.Pick`: a point picked on a face maps back to the same sheet position; a snapped point lies within the snap radius; a named point resolves to the position it names | any fails at awkward inputs: on an edge, at a vertex, on a face of zero width |
| A-12-3 | The clip, rendered from a `.foldseq` of two pre-creases along the two diagonals, one each way, each pressed and opened; reviewed by the owner beside the ten screenshots | the owner does not accept it as the same effect |
| A-12-4 | Every Render frame passes the in-repo check that no paper passes through paper, and PRD 11's paper screen | any frame fails |
| A-12-5 | Render's time per frame reported over 3–5 runs, per milestone | the number is missing or from one run |

## Risks

| Risk | Effect | Mitigation |
| --- | --- | --- |
| M4 is larger than hand folding can wait for | Play stays a toy of first folds and pre-creases | P1's gate is split at M4; until then, pre-crease first |
| Render is days per clip | Rendering is unusable for iteration | P3 measures before P4; a short preview render at low resolution |
| PRD 11's F2 fails its go/no-go | P4 has no contact | P3 needs only one fold's two halves; P4 waits |
| Snapping makes folding feel stiff | Play is unpleasant | The snap radius is a setting; measured with the owner in P1 |
| Play's springs and Haskell's exact state disagree visibly at the end of an animation | A jump at the end of each fold | R-12-9 ends by snapping; the jump's size is reported |
| The encoder's licence as built is GPL | A row in related projects; it may not be vendored | It is run, never vendored, as AGENTS.md allows |

## Open questions for the owner

Numbered to continue [decisions §9](decisions.md#9-owner-decisions). 80–84 were
decided on 2026-12-04, when this direction was set.

| # | Decision | Recommended default | If decided otherwise | Before |
| --- | --- | --- | --- | --- |
| 80 | The stack for folding by hand | **decided 2026-12-04**: a local Haskell server owns paper state and exact moves; the browser draws and sends gestures | all in the browser: geometry written twice; all native: no browser | P0 |
| 81 | The first scope | **decided 2026-12-04**: fold by hand, exact; soft motion only as presentation | soft physics first: the record has nothing exact to hold | P0 |
| 82 | The process | **decided 2026-12-04**: a throwaway spike, then this PRD | — | P0 |
| 83 | Speed against realism | **decided 2026-12-04**: interactive speed may be given up for Render, "as long as we can render a realistic video and realistic svg at the end" | — | P3 |
| 84 | Interaction | **decided 2026-12-04**: two modes, Play like Origami Simulator and a Render button | — | P2 |
| 85 | What "realistic SVG" means | the book-style line drawing on the simulated shape first; a shaded vector picture second | shaded first: R-12-21 needs gradients and shadows in the SVG backend before F7's lines | P4 |
| 86 | D18's sliding contact and pressure | non-goals for the exact core, in scope for Render | stay non-goals: Render cannot rest one layer on another, and P5 goes | P4 |
| 87 | The play front end: a separate executable, or a `senbazuru play` verb | a separate executable while P1–P2 settle, then a verb | a verb now: `senbazuru` gains `warp` and a page to serve | P1 |
| 88 | What Render films | the `.foldseq` alone, with generated pins and press | recorded gestures too: the record grows a second channel no other tool reads | P3 |
| 89 | Render's creases: guided or free | guided: exact lines yield first, the rest may still yield | free: a render may crease somewhere the record does not say | P3 |
| 90 | Play's springs: in the browser or in Haskell | the browser (R-12-10) | Haskell: a stream of positions over a WebSocket, and a real-time solver in Haskell | P2 |
| 91 | Render's language | Haskell with unboxed arrays, asked again if P3 extrapolates to more than 48 h for the clip | Rust with `faer`, one solver for Render and Play through WebAssembly, and a second language in the repository | P3 |

## Corrections to file

- `docs/related-projects.md`'s Origami Simulator row calls it "the compliant
  model senbazuru deliberately is not (#64)". After P2 it is also the model
  Play mode's springs follow, as presentation. The row and #64 need a sentence
  when P2 lands.
- New terms in [§Words](#words-this-file-uses) move to
  [glossary-additions](glossary-additions.md) when P1 starts.

## Research links

- R. Narain, T. Pfaff, J. F. O'Brien. *Folding and Crumpling Adaptive Sheets*.
  ACM Transactions on Graphics 32(4), 2013 (SIGGRAPH). Plasticity and damage,
  §3.2–3.3; the Folds example, Figure 5 and Table 1. Code: ARCSim, non-profit
  use only.
- The paper's video: <https://www.youtube.com/watch?v=1zWeYgRsMbU>, 0:48–1:16.
- A. Ghassaei, E. D. Demaine, N. Gershenfeld. *Fast, Interactive Origami
  Simulation using GPU Computation*. Origami⁷ (7OSME), 2018. Code: Origami
  Simulator, MIT.
- O. Stein, E. Grinspun, K. Crane. *Developability of Triangle Meshes*. ACM
  Transactions on Graphics 37(4), 2018. The hinge measure, a candidate for
  placing crimps (row R). Code GPLv2: research only.
- [PRD 11](11-prd-refined-final-forms.md): the shape track, contact, the paper
  screen, offline stills.
- Draft PR [#697](https://github.com/avalonalex/senbazuru/pull/697): the spike.
