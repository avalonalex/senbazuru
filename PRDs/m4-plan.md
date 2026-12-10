# M4 plan: folding some layers

Written 2026-12-05 against `0b519f3`. **This file is the bookkeeping for M4**:
what is planned, in what order, what was found while planning, and where the
work stands. A new session picks M4 up from here. Update
[§Status](#status) in the PR that changes it.

M4 is the milestone that lets a fold reach through folded paper
([decisions §8](decisions.md#8-milestones)). Its design is in
[05](05-prd-library-additions.md) L6–L12,
[D8](decisions.md#d8-folding-some-layers),
[D11](decisions.md#d11-stacking-choices-are-relations) and
[02 §6.3](02-language-semantics.md#63-which-layers). This file does not restate
the design. It orders the work and records where the design's statements about
the code are no longer true.

**Why now.** [PRD 12](12-prd-folding-by-hand.md)'s spike found that folding by
hand stops after the first fold, because most second folds cross folded paper
where no crease runs. That makes M4 the critical path for the interactive
direction. The owner asked for M4 on 2026-12-05.

## Status

| When | What |
| --- | --- |
| 2026-12-05 | Plan written from five read-only reviews of the PRDs against `0b519f3`. **Nothing is built.** No issues are filed yet: filing one per lane, as M3 did in #635–#645, waits for the owner's word |
| 2026-12-05 | **N2 built** (#701): `StartError` and `untouchedFold` in `Origami.Folding`, called by `Flap.prepareHinge` before its surface check. `RunSpec`'s two `FlapSurface` cases pass unchanged. With the comparison of positions removed, the new `FlapSpec` case fails, and so does the older "forged starts" case, which had exercised the check without naming its refusal |
| 2026-12-05 | [§Roadmap](#roadmap) added, and one issue filed per lane at the owner's word: #700 to #706. Writing it found four slips in this file, corrected here: N8 was missing from the next action; N14 was said to wait on N4; no slice held #646, now N26; and N24 was said to close #560 |
| 2026-12-05 | **N8 built** ([#703](https://github.com/avalonalex/senbazuru/issues/703), [C165](decisions.md#changes-since-draft-v2)): `Origami.ThroughLayers.selectLayers` for the flap containing a seed, with `SelectLayersError`. It gives the crane's two wings at folded y = 1/4 and at `wingRoot`, the Haskell reproduction [D8](decisions.md#d8-folding-some-layers) asked of the first M4 PR. Not wired into the runner: that is N13 and N14. Two things N3 and N14 should know. The selection is the same a hundred-millionth either side of the root, though the faces crossed go from 40 to 48, so it is the creasing's counts and not the selection that need `wingRoot`'s exact height. And `selectLayers` reads its two points as the whole line through them, where `creaseThroughLayers` reads a segment, so N14 still has to give the creasing ends clear of the model |
| 2026-12-05 | **N3 built** ([#701](https://github.com/avalonalex/senbazuru/issues/701), [C166](decisions.md#changes-since-draft-v2)): `Origami.ThroughLayers.creaseLayersThrough` for one line, with `Creased`, `Share` and the three new `ThroughError` constructors. `creaseThroughLayers` is the same worker with every face chosen and no second fold. The crane rows came out as planned: at folded y = 1/4, faces {2, 3, 6, 7} give 4 edge ids and 76 faces; at `wingRoot`, faces {2, 3, 6, 7, 32, 34, 35, 38} give 8 ids and 80 faces; both sets of ids equal the study's hinge. **One row did not come out as written.** With every face chosen the result equals `creaseThroughLayers` on every `ThroughLayersSpec` line whose fixture records `edges_foldAngle`, and on every refusal. On the two that record none, `crane.fold` and `bird-base.cp`, it differs in that one array: `creaseLayersThrough` writes it whole, -180 on each mountain, 180 on each valley, 0 elsewhere, and `creaseThroughLayers` leaves it absent. The cause is L7's rule that a caller goes on with `untouchedFold`'s refold, whose pattern carries the fold's angles. Writing onto the pattern handed in makes the two equal on all of them (tried as a scratch build), at the price of reading a field `untouchedFold` does not compare. Left as built for the owner to weigh; the spec pins the difference so that either choice is a visible change. Not wired into the runner: that is N14 |
| 2026-12-06 | **N3's open question decided** (owner decision 80, [C167](decisions.md#changes-since-draft-v2)): `creaseLayersThrough` keeps writing onto `untouchedFold`'s refold. N3's "every face chosen equals `creaseThroughLayers`" is read with the exception found above: equal wherever the pattern records `edges_foldAngle` and on every refusal, different in that one array otherwise. No code changes |
| 2026-12-06 | **N6 built** ([#702](https://github.com/avalonalex/senbazuru/issues/702), [C168](decisions.md#changes-since-draft-v2)): `Origami.ThroughLayers.carryOrders`, with `CreasedNotAtRest`, `ChildOutsideParents` and `ParentsUnordered`. On the quarter fold creased `AtRest` along four lines, every rule of `stackingRules` on the creased fold holds under the carried orders, and they are the one order a fresh solve gives; the same four creased with `FlatForAssignment` are refused. Not wired into the runner: that is N14. **Three things for the owner and for N7 and N14.** (1) *R-05-33 looks one way only.* A child that has lost a parent crease passes: the quarter fold as parent and the square with one diagonal laid flat as child give `Right []`. No output of `creaseLayersThrough` is such a child; the spec pins it, and by owner decision 92 (2026-12-06) it stays: the refusal is owed by the first caller that is not N14's composition. (2) *N7's unverified question, measured* ([`carried-against-fresh.ghci`](research/scripts/m4/carried-against-fresh.ghci)): on the crane creased at folded y = 1/4, the parent's stacking k, carried, is the creased frame's stacking 4 − k for each of the five. So index 2 names the same stacking on both frames, as L10 guessed, and no other index does: a fresh solve after the crease would have swapped 0 with 4 and 1 with 3. N7 still chooses by relation. (3) *Creasing renumbers the faces, so the refold can sit somewhere else.* Folding leaves one face where it is on the sheet, and after a crease that face may be a piece of a different parent face. The carried orders do not mind, since a sign is read against a face's own normal, but N14 must not assume the child's folded positions are the parent's: the quarter fold lies over x from 0.5 to 1, and creased corner to corner and folded again it lies over x from 0 to 0.5, its mirror image. `Stacking` now exports `ruleHolds` and `rulePairs`, which the test needed |
| 2026-12-06 | **N1 built** ([#701](https://github.com/avalonalex/senbazuru/issues/701), [C169](decisions.md#changes-since-draft-v2)): `LineStopsOnTheModel !CreaseEnd !V2 !FaceId` carries the point given for the end, and its sentence starts "the end at (0.2, 0.2) is inside face 0", where it started `--from`. `Fold.Query` exports `coord` and `creaseEndFlag` is gone. `crease --folded` wrote the same bytes as `main` on five inputs; its refusal on stderr is the one text that moved, with the pinned sentence in `ThroughLayersSpec` and the example in `docs/usage.md`. **One premise did not hold, and three things for N14.** The roadmap lists `Sequence/Error.hs` among N1's files; it holds the constructor's name in a list and nothing of its shape, so only `ErrorSpec` changed. For N14: (1) the point is in the folded model's coordinates, where the line was drawn, so a runner that wraps this refusal shows an author a point that is neither on their sheet nor in sheet lengths; (2) `coord` writes a number in full, so an end the runner worked out reads as `0.30000000000000004` where an author's own `0.3` reads back as `0.3`; (3) `coord` writes negative zero as `-0.0`. None of the three can be seen from `crease --folded`, whose ends are typed. By the plan N14 gives the creasing ends clear of the model, so it should not meet this refusal for the line as a whole; if it can, those three are its to settle |
| 2026-12-06 | **N14 built, the gate** ([#704](https://github.com/avalonalex/senbazuru/issues/704), [C170](decisions.md#changes-since-draft-v2)): a plain `fold P to Q` runs on folded paper. `Run.creaseAcross` keeps the flat sheet's creasing as it was, and on folded paper chooses the flap containing the seed (`selectLayers`), creases those faces at rest along the line with both ends clear of the model (`foldLineAcross`, new, then `creaseLayersThrough`), carries the layer order (`carryOrders`), and records the shares joined into creases. `Resolve.hingeAlong` no longer refuses a line that crosses paper, and `uncreasedAmong` refuses a flap that still holds a crossed face. A library refusal reaches the author unreworded as `SelectLayersRefused` or `ThroughLayersRefused`. The fold `RunSpec` pinned as refused, corner north-east to the centre of a square folded corner to corner, runs: one valley and one mountain, four faces, the corner on the centre. Every tracked golden and both `examples/*-sequence.fold` are byte-identical. **Premises that did not hold, and what the owner should weigh.** (1) *The seed is needed before the crease, and for `L1 to L2` 02 §6.3's seed does not serve there.* It is a point inside the face beside L1, and until the fold line has cut that face the point can lie on the line: on a sheet folded in half, `edge north to edge south` has it at (0.25, 0.5). So the layers are chosen by the middle of that piece of L1, with its face, and the record keeps §6.3's seed as before, found once the face is cut. (2) *`LineStopsOnTheModel` cannot be met for a fold line*, as the plan expected: each end lies beyond every vertex along the line. N1's three points about that sentence therefore wait for the first move that draws a stretch. (3) *The wrapper is two constructors and neither is `ThroughRefused`*, D20's sketch: `ThroughError` already has a constructor of that name, and `selectLayers` has an error type of its own. (4) *No kind but `LineStopsOnTheModel`'s.* The rest are the runner's own fault, or a face that is not convex on folded paper, which the library does not cut and a flat sheet's creasing does. (5) *A layer in the middle of a stack is refused as `FlapEndpointOrder`*, in the library's words about a circle of layer orders, until N11's `FlapCovered` says it first. (6) *A pre-crease through two layers of the triangle is one crease*: its two shares have one letter, U, lie on one line of the sheet and meet end to end. (7) *Refusal order on a flat sheet with a face that is not convex*: a line through such a face's notch was refused before the seed was asked for, and is now refused after, or as no crease along the line where there is none. No written byte depends on it, and no run was found that reaches it: a sheet shaped like an L is refused at its first fold as `SurfaceNonConvex`, before either; and with `hingeAlong` no longer refusing, such a line is refused only when the notched face is in the moving flap. (8) *Some library sentences that now reach an author write a face id bare*, "face 3" where D20 asks for "(internal face 3)"; they are older than N14 and pass through unreworded. For the next slices: `Run.hs` is free, one at a time, for N15, N16, N19, N22 and N26; `creaseThrough` takes the chosen faces as a set, which is where N15's `all layers` and N16's counts hand theirs in |
| 2026-12-06 | **N5 built** ([#702](https://github.com/avalonalex/senbazuru/issues/702), [C171](decisions.md#changes-since-draft-v2)): `Origami.Visible.orderedCover` and `CoverStretch`, the faces under each stretch of a line, nearest the reader first. It reuses `CoverError` and `inOneStack` as planned, and the cuts come from the function that cuts `visibleForm`'s edges. The quarter fold reads 2, 1, 0, 3 from +z and 3, 0, 1, 2 from −z; each of its six orders taken away gives `UnorderedCover` naming that pair; a line down a shared edge lists neither face. On every flat fixture the first face of each stretch is the face `visibleForm` shows there. Not called by anything yet: that is N10 and N11. **Two things the plan did not say.** A line shorter than a hair gives `Right []`, since `CoverError` has no constructor for it. And Q2 names "the crane's 12 some-layer steps", but no folded state exists for most of them: the 12 were counted by reading a book, the runner stops at step 4, and the states in the tree are the square base (before step 5), the bird base (after step 11) and the finished crane. **Q2, measured on those three** ([`cover-under-hinges.ghci`](research/scripts/m4/cover-under-hinges.ghci)), for the owner to decide. (1) On all 32 lines a mountain or valley lies along, the cover lists none of the faces with an edge along the line, 4 to 24 of them a line; that much is geometry, since a convex face with an edge on a line has no inside on it. On 15 of the 32 it lists no face at all, the square base's three among them; on the other 17 it lists only faces the line runs through the middle of, up to 36. So counted from the cover, `top N` along an existing crease takes none of the paper that hinges there, and the covered check sees only paper the fold would have to cut. (2) `DepthChangesAlong`, read as a face that is among the nearest N on one stretch and not on another: on the 11 crease lines of the two bases, never; on 8 of the crane's 21, for some N. On lines that need a new crease: never on the square base's kite fold or the crane at folded y = 1/4, and at the wing's root for N = 1, 2, 3, 5, 6 and 7 of 8, since the wing's faces lie over two stretches at different depths. (3) Counted along the whole line, `top N` takes N sheets from every stack the line crosses: at y = 1/4 from −z, top 4 is the wing {2, 3, 6, 7} with the other wing's four and four faces of the tail. The square base's top 2 from +z is {0, 1}, the flap the research note found |
| 2026-12-06 | **N0 built, the record** ([#700](https://github.com/avalonalex/senbazuru/issues/700), [C172](decisions.md#changes-since-draft-v2)): only `PRDs/` changes. **The crane's relations are `layers (2/5, 1/8) above (3/8, 5/9)` and `layers (4/9, 3/8) above (1/8, 2/5)`**, the solver's pairs (9, 27) and (29, 8), in D11, decisions §7, 02 §7 and 04. [`crane-relations-chosen.ghci`](research/scripts/m4/crane-relations-chosen.ghci) prints that together they leave exactly one of the five stackings and that it is the tucked one, and that either alone leaves three; its last line is `True` only then. The example's reader's side is raw +z, so by 02 §7 the pairs go to the solver as written, and no swap was needed for the fixture landing upside down (finding 1). `crane-parent-stacking.ghci`, which reads each face's normal, and the solver's own map agree on which stacking is tucked. `withPlanarFaces`, the clean-up a run applies, keeps the file's 72 faces, so the points name the same faces in a run. Findings 2, 3, 4 and 6 are corrected in 05 and PRD 12, with what N1, N8 and N14 found: 02 §6.3 on the point that chooses `L1 to L2`'s layers, and decisions §5 on `ThroughRefused`. **#60 has its done-when**: [the comment](https://github.com/avalonalex/senbazuru/issues/60#issuecomment-7473684542) was drafted in the pull request and posted at the owner's word on 2026-12-06, and [§3](decisions.md#3-recorded-text-this-design-changes) row 3 is marked for that part. 01 §4.3, which holds that rewrite, had three stale statements and is corrected. §10 item 31 already named #701, by N1. **For N17**: assert the tuck (every tail face, 8 to 15, above 27 and 65 and below 29 and 66), never index 2; (9, 27) alone must leave stackings 2, 3 and 4 and (29, 8) alone 0, 1 and 2 as today's indices run. For N19: the faces at the four points are 9, 27, 29 and 8 |
| 2026-12-06 | **N20 built** ([#706](https://github.com/avalonalex/senbazuru/issues/706), [#547](https://github.com/avalonalex/senbazuru/issues/547), [C173](decisions.md#changes-since-draft-v2)): `CheckedBirdSpec`, `CraneWingSpec` and `CheckedPetalSpec` build their fixtures in `beforeAll`. The compiled test binary, run with a `--match` that selects no example, took 8.29–8.70 s before (eight runs) and takes 0.09 s (five runs). At `06bb436` the same 2670 examples under the same names before and after; no golden changed; only `test/` and the record changed. **Two premises that moved, and one thing for N21.** (1) #547 measured 14.7–18.1 s for that run on `a71ac04`; on `06bb436` it is 8.3–8.7 s, and why was not traced. The three specs are still the whole of it. (2) *The move is not free by itself.* Two bird examples each certify the first petal alone, and GHC had been computing that once for both while the fixture was a name in scope. As an example's argument it is computed per example, about 1.5 s more on a full run, until the fixture carries it as a lazy field. A later move of a `runIO` spec should time its spec before and after for the same reason. (3) *For N21:* a fixture's seconds now show in the first example that runs under it (6.5 s on the bird's, 1.5 s on the petal's), so the "test of 10 s or more" measure at N21's base counts them there. The other seventeen `runIO` spec files stay: together they cost a filtered run nothing that shows in 0.09 s |
| 2026-12-07 | **N21 built** ([#706](https://github.com/avalonalex/senbazuru/issues/706), [C175](decisions.md#changes-since-draft-v2)): CI has a job named `slow tests` beside `build and test`, which now passes `--skip /slow/` where the new job passes `--match /slow/`. `Test.Slow.slow` makes the group, and ten spec files are wrapped in it whole. At `90991f4` the test binary lists 2,687 examples before and after, 2,550 under the skip and 137 under the match, the same names. No golden moved or changed. `make check` still runs every example in one `stack test`; `make test-fast` and `make test-slow` are CI's halves. AGENTS.md names four checks. **Three premises that moved.** (1) *Ten files, not twenty.* Five runs of command 14 found eight files with a test of 10 s or more every time, and in CI's run of the base; `CraneRootSpec` and `CraneSpreadSpec` crossed in four runs and in two and went too, as crane settles. (2) *Three goldens, not four.* `checked-crane.svg` stays in the default job: `CraneWingSpec`'s slowest example is 2 s. (3) *The default job gets quicker by its tests only.* Each job still builds the project, which was most of the old job's time. **For the owner:** add `slow tests` to `main`'s required checks. **For N24 and S38:** wrap in `Test.Slow.slow`; never write `describe "slow"` by hand |
| 2026-12-07 | **N9 built** ([#703](https://github.com/avalonalex/senbazuru/issues/703), [C174](decisions.md#changes-since-draft-v2)): `Origami.ThroughLayers.uncoupled`, step 3 of 02 §6.3, with `SelectionCoupled`, `ChosenFaceNotInFold` and `ChosenFaceStays`, the last for a chosen face lying wholly beyond the line, which the review found being named as a face lying across it. It takes the faces chosen as a set and the moving side as a point of the sheet with its faces, cuts only the chosen faces along the line, and walks from their moving halves; reaching the far half of a cut face is the refusal, which names that face and the face left whole that the walk first crosses the line by. On the crane at folded y = 1/4, {6, 7} is `SelectionCoupled 6 2` and {2, 3} is `SelectionCoupled 2 6`; of the sixteen subsets of the wing {2, 3, 6, 7} only the whole wing and the empty set pass. On the square base's kite line, {1} is `SelectionCoupled 1 0` and {0, 1} passes; at its top corner, of the 256 choices, only all eight faces and the empty set pass, the research note's finding 17. Our tracer numbers the square base's faces as the note's did. **`selectLayers` now asks the same of its own flap**, which closes half of what N8 left open: a face the line sees less than a hair's width of, such as one with a sharp corner poking just past it, is not crossed and joins both sides, and where that led round to a cut face the answer was the whole model; it is now refused, naming the face. Not wired into the runner, and `Run.hs` is untouched. **For N16, N12 and the owner.** (1) *`Resolve.uncreasedAmong` should already refuse a coupled choice in a run, later and less clearly; this is read from the two functions and not run, since no layer word runs yet.* A coupled choice, once creased, leaves the joining face whole with corners on both sides of the line, in the flap; that is what `uncreasedAmong` refuses, after the creasing is paid for, as not run yet, "a fold whose line crosses paper where no crease runs", naming no face. N16 should call `uncoupled` between choosing and `creaseThrough`. Until a layer word runs, the runner chooses only by `selectLayers`, so `uncoupled` has no caller there. (2) *02's table gives `SelectionCoupled` to the runner's `SelectionError`, carrying the joining face as a material point.* The library carries two face ids, and `SelectLayersRefused` has no refusal kind, so an `expect refused` cannot name it yet. Both are N16's. (3) *The rule as written misses one shape, which was not found on any fixture*: a walk that reaches a whole face lying across the line and no far half of a cut face. `uncreasedAmong` would still refuse it. (4) *Which selector yields {6, 7} is still unverified*; N5's measurement has `top 4` from −z taking the wing with eight other faces. (5) The walk still joins across a `C` edge, as N8 recorded |
| 2026-12-07 | **Q2 decided** ([#703](https://github.com/avalonalex/senbazuru/issues/703), [owner decision 93](decisions.md#9-owner-decisions), [C177](decisions.md#changes-since-draft-v2)): only `PRDs/` changes. As recommended on N5's measurements. (1) `top N layers` and `top flap` are refused on a line along existing creases, where the cover lists none of the paper that hinges, by a refusal N10 names; the author writes `moving P` there. (2) `DepthChangesAlong` stays as 02 §6.3 writes it, so the crane wing's root accepts N = 4 and N = 8 only. (3) `top N` counts along the whole line. **Left open:** whether `top N` folded `behind` is always covered was never measured; N10 measures it and reports before N11 |
| 2026-12-07 | **N17 built** ([#705](https://github.com/avalonalex/senbazuru/issues/705), [C176](decisions.md#changes-since-draft-v2)): `Origami.Stacking.stackingWhere`, with `RelationOnOneFace`, `RelationNotOverlapping` and `RelationsContradict`, to L12's sketch. The relations go into the decided pairs before propagation; no list of stackings is filtered. **What N0 left unverified holds through the function itself** ([`crane-relations-through-where.ghci`](research/scripts/m4/crane-relations-through-where.ghci), last line `True`): (9, 27) alone leaves three stackings and (29, 8) alone three, each the three a filter of the five keeps; both leave one, the tucked one, in either order of writing; (27, 10) gives `RelationsContradict [(27, 10)] [15, 65]`, not `Unstackable`. With no relations it equals `stackingSpace` on fifteen frames, the refused and declined ones among them. **Three things the plan did not say.** (1) *Both relations need no search.* One relation settles 39 of the crane's 87 open pairs and leaves four guesses; both settle all 892 pairs by propagation, so the answer stands with a budget of no guesses at all, where `stackingSpace` gives up. (2) *L12's fourth acceptance row has no fixture and no test.* It asks for relations that pass propagation and fail only in the search. None exists on the crane, the kabuto or the 2×2 grid among the 5,050 pairs and 11,161 triples of relations tried; 05 says how they were tried, with a scratch program that is not in the tree. (3) *#705's done-when says "(27, 10) reads as `Unstackable`"*, which is this plan's red-if copied as a done-when; R-05-38 and the N17 row mean the opposite, and the code follows them. **For N18 and N19.** `RelationsContradict` names every relation given unless two say opposite things about one pair, since the solver knows the rule that broke and not the relation that broke it. A pair a relation decided is in `stackingsForced` and in no `Choice`, so N18's "open pairs" for `StillAmbiguous` are what is left in `stackingsChoices`. `Stackings` says which face is above which in the solver's sense; making `faceOrders` of the chosen one is `ordersFrom`, which is not exported, so N19 needs a way through that this slice does not add. The new sentences write "(internal face 9)" as D20 asks; the runner will want its points beside them |
| 2026-12-07 | **N22 built** ([#706](https://github.com/avalonalex/senbazuru/issues/706), [C179](decisions.md#changes-since-draft-v2)): `repeat` runs. `Sequence.Repeat`, new, holds the mirror or turn as an exact map of the sheet, the carrying of a move's names, and the checks; `Run.repeatSteps` makes each carried move as a move of the repeat's own step. A map that does not carry the sheet's outline onto itself is `RepeatNotSymmetric`, naming the step and the side. A blintz written as one corner fold and three turned repeats writes the bytes and the report four folds write. No golden and no `examples/*-sequence.fold` changed. **Three premises that moved** ([decisions §10](decisions.md#10-corrections), items 46 to 48). (1) *The check as written refuses every plain repeat of a fold that drew its crease*, since the crease is there the second time and the copy draws none. Built instead: the creases each move folded, turned about or drawn, with letters and changes of angle. (2) *A test is named*: 09's M4 (c), senses compared in material terms, which this row and #706 said was missing. It is built: a corner folded in front, the model turned over, and the fold repeated turned half way is refused. (3) *09 §5's quarter-turned petal* would be refused, if it is, by the petal's own move, since names are carried; the kind is unverified until M5. **For the owner:** the rule for a copy's name (inside a repeat a step's name means its copy; no copy has a name a source can write); copies held to the step's one figure, so `repeat c1..u` is refused; and what is refused as not run yet, a repeat of a `mark` and a mirrored or turned repeat of a repeat or a macro. The page's range follows #643 |
| 2026-12-07 | **N18 built** ([#705](https://github.com/avalonalex/senbazuru/issues/705), [C180](decisions.md#changes-since-draft-v2)): `StackingChoiceError` in `Sequence.Error`, with `StillAmbiguous`, `SeveralStackings` and `StackingNotSolved`, which carries the solver's `StackingError` beside the relations as the author wrote them, and `MoveFailure` gains `ChoosingStacking` to hold one. Each of the five kinds the catalogue lists for a layer order, and `GaveUpStacking`, is what `refusalKindOf` gives its refusal, which is all `expect refused` compares. A refused relation is quoted as the author wrote it, beside the internal faces; the two counting refusals give the count, `at least` when the search was cut short, and up to three open pairs written as `layers A above B`. Nothing raises any of them yet, `Sequence/Run.hs` is untouched, and no golden changed. **Four things the plan did not say.** (1) *The row's red-if cannot be run in this slice.* An `expect refused` wraps a move, and the only moves that choose a stacking are `checkpoint`, which is N19's, and a macro landing flat, which is M5's. So N18 pins the kind of each refusal, where the runner's comparison reads it, and its words; the run is N19's. (2) *`start folded` is a header line, so no `expect refused` can wrap it.* Its refusal will be a `SheetRefused`, which has no kind, and N19 needs a `SheetProblem` constructor to carry a `StackingChoiceError` there. #705's done-when for N19, the crane with one relation dropped refused as `StillAmbiguous`, is then a match on the constructor, not on a kind. (3) *A count can be `at least`.* A search the budget cuts short after finding some stackings hands them back with `choiceCapped`, and is `GaveUpStacking` only when it found none. Two or more found is truthfully `StillAmbiguous (AtLeast n)`. One found and capped is not a choice: N19 must refuse it as `GaveUpStacking`, since a second may exist. (4) *An open pair has to be one whose order differs among the stackings found*, which a `Choice`'s `choicePairs` need not all be: propagation leaves them undecided and the search can still find a pair the same in every stacking. On the crane all 87 differ, and all 48 either relation leaves, so the two lists are the same there. **For N19.** Hand `StackingNotSolved` each relation as the pair given to `stackingWhere`, after the swap for the reader's side: the message finds the author's line by that pair exactly. Write an open pair's two points as `SeedMissing`'s seeds are written, each inside its face on the sheet |
| 2026-12-07 | **N23 built** ([#706](https://github.com/avalonalex/senbazuru/issues/706), [C181](decisions.md#changes-since-draft-v2)): quarter-fold test 2 runs. Its source is `test/fixtures/quarter-fold-square.foldseq`, test 1's with `sheet square`, and it runs whole on `d7d0886` with no change to the runner. **State 2 is 9 vertices, 12 edges and 4 faces as the runner writes it**, the counts 09 §2.3 worked out by hand, so 09 is not corrected, only no longer unverified. `QuarterFoldSquareSpec` holds the three states to rules T1 to T5 against the fixture by material coordinates, and makes each rule's red-when case by changing a written state by hand: 17 items, 0.01 s, so none is under `slow`. State 2's four creases read M, M, V, M: the valley as written on the layer that stays, a mountain on the layer step 1 turned over. No golden and no `examples/` file changed, and none is added. **Three things 09 did not say, now in 09 §2.3, and a fourth that is the runner's.** (1) *T1 to T5 do not see a crease drawn flat a step early.* Test 1's written states pass all five; the counts are what tell the two tests apart, and the spec pins them. (2) *T1 as written lets a border go missing*; the spec reads "a crease not yet made" as part of the rule. (3) *Creasing one layer fails T4 with T1*, where §11 command 4, which has no positions, saw T1 alone. (4) *The runner cannot be made to write that state*: with one of the two layers chosen it refuses step 2, "the paper that moves is named by (0.300000, 0.500000), which lies on the fold line and so on both sides of it", so the case is made by hand. **For N25:** the page golden draws `test/fixtures/quarter-fold-square.foldseq`; the fixture is built in `beforeAll`, since with `runIO` a refused run stopped the whole test program before any example ran |
| 2026-12-07 | **N10 built** ([#703](https://github.com/avalonalex/senbazuru/issues/703), [C178](decisions.md#changes-since-draft-v2)): `top N`, as `selectLayers (NearestLayers fromAbove n)`. The name is not the sketch's `TopLayers`, which `Sequence.Syntax` already has. It returns the faces to crease, those under the line that are among the nearest N wherever the line passes through them, and not the flap; `uncoupled` is still the caller's to ask. On the quarter fold the nearest 1 is {2} from +z and {3} from −z; on the square base's kite line the nearest 2 is {0, 1}, which `uncoupled` accepts where {1} is coupled; at the crane wing's root, of the counts 1 to 8, only 4 and 8 are accepted. Refusals: `LayerCountBelowOne`, `LineAlongACrease` (decision 93's, for an edge two faces share lying along the line, folded or not; the paper's own edge is not refused), `LayersNotCounted` wrapping `CoverError`, and `DepthChangesAlong`. Not wired into the runner. **The part of Q2 left open, measured** ([`top-n-behind.ghci`](research/scripts/m4/top-n-behind.ghci)), **put to the owner before N11.** Reading 02 §6.3 step 4 as "a face not chosen lies under the same stretch as a chosen one, on the side the flap turns towards", `top N` folded `behind` is covered on 36 of the 48 accepted cases on six lines of four models, and the 12 it is not are exactly those where N takes every layer under the line. That follows from the reading: the nearest N are counted from the reader, `behind` turns away, so whatever is left under a chosen face is in the way. So as 02 writes the check, `top N … behind` is refused unless it is `all layers`. **Decided 2026-12-08, [owner decision 94](decisions.md#9-owner-decisions): yes, as written.** The reading takes every face not chosen to stay, which N11 has to settle with the moving side. **Also for N16 and N12:** no count gives one side of the crane's wing, {6, 7}: at y = 1/4 from −z the nearest 1 is {2, 3, 15} and the nearest 2 is {2, 3, 6, 7, 12, 15}, so 05 L11's "which `Selector` yields {6, 7}" is answered, none |
| 2026-12-08 | **N12 built** ([#703](https://github.com/avalonalex/senbazuru/issues/703), [C182](decisions.md#changes-since-draft-v2)): `top flap`, as `selectLayers (FewestLayers fromAbove side faces)`, with `NoUncoupledFlap`. It tries N10's counts from one up and takes the first that `uncoupled` lets turn, with the side given moving. On the square base's kite line it is {0, 1} from +z and {6, 7} from −z with the side (1/2, 0) moving, and all four layers from the other side. On the quarter fold it is the one loose corner, {2} from +z, or all four. **On the crane it is every layer under the line, 16 faces at folded y = 1/4 and 40 at the wing's root, and never the wing**: the counts are taken on every stack (decision 93), and four layers is the wing with half the tail, which is coupled to its other half. So `top flap` does not name the crane's wing; a seed does. `NoUncoupledFlap` is reached only round a face the line passes over without cutting, N9's spike. **The coupling check is stricter, which N9 recorded as a gap**: a walk that steps onto a face left whole with a corner on each side of the line is coupled, whether or not it leads to a far half. That face could turn whole with what it hangs from, so this is the rule that a fold moves paper on one side of its line only, and not a fact about paper. **The owner kept it** ([owner decision 96](decisions.md#9-owner-decisions)). Without it `top flap` answered one layer on the square folded in half with the fold's side moving. Every earlier assertion of `SelectLayersSpec` holds under it, the crane's sixteen subsets and the square base's 256 among them. Not wired into the runner |
| 2026-12-08 | **N23's two questions decided** ([#706](https://github.com/avalonalex/senbazuru/issues/706), [owner decision 95](decisions.md#9-owner-decisions), [C183](decisions.md#changes-since-draft-v2)): only `PRDs/` changes. As recommended. No sixth rule for test 2: its counts per state are a row of 09 §2.3's table, and they are what refuse a crease drawn flat before its step. T1 says only a crease at angle 0 may lie inside no written edge, as the spec already asks. D16's copy of the table and 01 §4.3 follow |
| 2026-12-08 | **N11 built** ([#703](https://github.com/avalonalex/senbazuru/issues/703), [C185](decisions.md#changes-since-draft-v2)): the covered check, as `uncovered towardsAbove line chosen folded`, with `FlapCovered`. It reads the layers under the line from the side the paper turns towards and refuses where a face that was not chosen comes before a chosen one. On the quarter fold the seed near (1, 0) names face 0 and is covered both ways, by face 2 towards +z and face 3 towards −z; the seed near (0, 1) names the top face, 2, which turns towards +z and is covered towards −z. On the square base the top flap {0, 1} turns up and not down. **On the crane each wing turns away from the other and not towards it**, at the root and at y = 1/4, in all four stackings. It is a function of its own, not a step of `selectLayers`, which has no direction to give it: **a runner slice has to call it** and map `in front` and `behind` to its side, which is where 02 §9's `expect refused FlapCovered` (still UNVERIFIED) is settled. It reads under the line only, so paper lying over the flap further out is left to the sweep, and **a flap hinging on a crease already there is never refused as covered**: its paper has an edge on the line and is in no stretch (decision 93's first part, for a seed). **That is left as it is** ([owner decision 97](decisions.md#9-owner-decisions), [C186](decisions.md#changes-since-draft-v2)): no second check for such a fold. Not wired into the runner |
| 2026-12-09 | **N4 built** ([#701](https://github.com/avalonalex/senbazuru/issues/701), [C187](decisions.md#changes-since-draft-v2)): several lines creased in one call, as `creaseLinesThrough how requests folded`, with `Request`, `CreasedLines` and `RequestRefused`. Every request is read against the one fold handed in, so the faces chosen for a later line still name the paper they were chosen as, and all the shares go to one `creaseAllAlongWith` call. On the quarter fold, a valley down x = 0.6 through four layers and a mountain across the corner through faces 0 and 2 give 12 faces, and the shares on faces 0 and 2 come back as two edges each, cut by the other line. **Drawn in turn on the sheet the pattern is the same**; only the first line's reported edges are wrong, which is what the test reads. `creaseLayersThrough` keeps its signature and is this with one request. A refusal names its request from two requests up, and a refusal of the whole call names none, nor does `CannotCrease`, even where one request's share is at fault. **For N26:** the batch takes the lines of one step resolved on the step's start state, wants a `NonEmpty`, and one `NewCreaseAngle` for all; `carryOrders` then takes the one creased pattern as before. **`Run.hs` reads a bare `NoPaperUnderTheLine` as an answer, and from two requests up it arrives as `RequestRefused i NoPaperUnderTheLine`**, refusing the whole batch, so N26 has to say what a batch does with a line that needs no crease. Not wired into the runner |
| 2026-12-09 | **N7 built** ([#702](https://github.com/avalonalex/senbazuru/issues/702), [C188](decisions.md#changes-since-draft-v2)): the crane test of `carryOrders`, tests only, under `slow`. The wing is creased at rest at folded y = 1/4 and each of the crane's five stackings carried. **The tail is tucked after the crease exactly when it was before**, pair by pair on the same side of each body face's paper, and every rule of the creased crane holds for all five. **The UNVERIFIED, measured at N6, is now a test:** each carried order is one of the five the solver finds on the creased crane, and the tucked one is not the solver's first answer there, so solving afresh would untuck the tail. No stacking is named by index. **The creased crane comes out turned over**, because folding holds a different face still, so the tuck is read against the paper and not as above and below; the spec pins the turn so that it is met there. With N7 every slice of this lane (N5 to N7) is built |
| 2026-12-09 | **N16 built** ([#704](https://github.com/avalonalex/senbazuru/issues/704), [C189](decisions.md#changes-since-draft-v2)): `top layer`, `top N layers` and `top flap` run in the runner, where the chosen layers move as one piece of paper. It was built before N15, which the plan had it wait on: the two share only the reading of `moving P`, which the owner decided with Q4 ([decisions 98 and 99](decisions.md#9-owner-decisions)). With a word the seed says which side moves; the layers are `selectLayers`' count from the reader's side, asked `uncoupled` and then `uncovered`, and the paper that turns is the paper beside the creases just drawn (`Resolve.flapsBeside`). The record keeps a point inside that paper, since the seed may be on a layer that stays. **Several pieces are refused as not run yet, naming how many**, and that is common: on the half fold, both layers at the loose edges are two pieces. `all layers` is refused by name. On the flat sheet the words change nothing. `examples/traditional-crane.foldseq` still stops at step 4, a macro, before any layer word |
| 2026-12-09 | **N15 built** ([#704](https://github.com/avalonalex/senbazuru/issues/704), [C190](decisions.md#changes-since-draft-v2)): `all layers` runs, where the paper it moves is one piece. It chooses every face the fold line crosses, so a layer that already has a crease along the line is not chosen again, and it counts nothing, so a line along a crease of some layers is not the refusal a count gives ([owner decision 93](decisions.md#9-owner-decisions)). The paper that turns is the paper beside every crease along the line, new or old, on the side named ([owner decision 99](decisions.md#9-owner-decisions)). It may turn `behind`, since nothing that stays lies over all of the paper. Several pieces are refused as for a count ([owner decision 98](decisions.md#9-owner-decisions)): on the half fold, a corner folded through both layers is two |
| 2026-12-10 | **N19 built in part: `start folded`** ([#705](https://github.com/avalonalex/senbazuru/issues/705), [C191](decisions.md#changes-since-draft-v2)); `checkpoint` is left for a second pull request. A header's `start folded` keeps the file's angles as `foldAnglesOf` reads them, folds, and chooses the one stacking its relations leave (`Run.chooseStacking`, over `stackingWhere`), writing it on the working pattern. **The crane with 02 §7's two relations starts with its tail tucked**: all eight tail faces above the file's faces 27 and 65 and below 29 and 66, found in the run's frame by their corners since a run numbers faces otherwise. Either relation alone is `StillAmbiguous`, three left; none is `SeveralStackings`, five. Under `white side up` a relation goes to the solver turned round. `StartFoldedNotRunYet` is gone; the refusals are `SheetRefused … (StartStackingRefused …)`. The whole crane start takes under a second |

**Next action:** the gate is built, so [PRD 12](12-prd-folding-by-hand.md)'s P1
no longer waits on M4. **Q2 is decided** ([owner decision 93](decisions.md#9-owner-decisions)),
and N10 and N12 are built, the stricter coupling rule is kept ([owner decision 96](decisions.md#9-owner-decisions)), so N16 has what it waited on in this lane. N11 is built too:
the covered check is `uncovered`, as 02 writes it ([owner decision 94](decisions.md#9-owner-decisions)), so
`top N` folded `behind` is refused unless N takes every layer, and the runner slices have to call it, since `selectLayers` takes no direction. In the runner lane N16 is built, for layers that move as one piece (owner decisions 98 and 99); N15
is built too, on the same terms; turning several pieces in one fold is a slice not yet in the table; and N13 needs Q3; N4 is built, so N26 waits only on its runner
slices, and N7 is built, which ends the cover-and-orders lane. N17
and N18 are built, so N19 is unblocked. N20 and N21
are built, so N24 now waits only on N19. N23 is built, so N25 waits only
on M3's S40. The owner has listed `slow tests`
in `main`'s required checks (2026-12-07), so a pull request opened before
[#718](https://github.com/avalonalex/senbazuru/pull/718) merged has to take
`main` in before that check can report. One at a time in
`Origami/ThroughLayers.hs`, where every slice listed for it is now built, and in
`Sequence/Run.hs`, where N15, N16, N19 and N26 do. N22 is built, so of the
close only N23 to N26 are left; N22 added `Told` to `runStep`, `runMove` and
`makeMove`, which the next slice in `Run.hs` rebases over.

## What blocks hand folding today

Two refusals in the runner, both read at `0b519f3`:

- **Any new crease on paper that is not lying flat.**
  [`Run.hs:767-771`](../src/Senbazuru/Sequence/Run.hs#L767-L771), in
  `creaseAcross`: if any working fold angle is not at rest, the fold is refused
  as not run yet, "a fold whose line crosses folded paper where no crease runs,
  which creases through its layers". This is what the spike's second folds
  hit. [`Resolve.hs:603`](../src/Senbazuru/Sequence/Resolve.hs#L603), which
  PRD 12 cites, is only a backstop behind it.
- **Any layer words.**
  [`Run.hs:692`](../src/Senbazuru/Sequence/Run.hs#L692): `all layers`,
  `top N layers` and `top flap` are refused as "choosing which layers to
  fold", even with a seed. They already parse, check, elaborate and print.
  *Since N16 the text is gone:* `top N layers` and `top flap` run where the
  layers move as one piece, and since N15 so does `all layers`.

**What unblocks a plain `fold P to Q` on folded paper** is N14, which needs N1,
N6 and N8. N6 needs N3, and N3 needs N2, so the longest wait is
N2 → N3 → N6 → N14. Everything else in M4 can follow it.

## Slices

Each N is one pull request. *After* names what must merge first. *Red if* names
the change that would make its test fail, as
[AGENTS.md](../AGENTS.md)'s testing rules ask.

### Record

| N | Scope | After |
| --- | --- | --- |
| **N0** | Correct the PRDs where [§Findings](#findings-that-change-the-prds) says they are wrong: D11's crane relations (finding 1), the false claims (finding 3), PRD 12's citation (finding 2). Post [decisions §3](decisions.md#3-recorded-text-this-design-changes) row 3's rewrite of #60's done-when as a comment on #60. Record #701 as L6's issue ([§10](decisions.md#10-corrections) item 31, never filed): it carries L6 as N1, so no second issue is filed. Changes only `PRDs/` | — |

### Creasing ([05](05-prd-library-additions.md) L6–L8)

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N1** | L6: `LineStopsOnTheModel !CreaseEnd !V2 !FaceId`; export `coord`; delete `creaseEndFlag`. Update the pinned sentence in `ThroughLayersSpec`, `ErrorSpec.hs:386` (which the PRD missed) and the `usage.md` example, re-run on `bird-base.cp`. [§3](decisions.md#3-recorded-text-this-design-changes) row 17 | a flag name remains in the sentence; the carried point is not the end given | — |
| **N2** | L7: `StartError` and `untouchedFold` in `Origami.Folding`; `Flap.prepareHinge` calls it, then its surface check | a new `FlapSpec` case moving one vertex by 1e-6 no longer gives `FlapStartMismatch`. It is the first test of that check. `RunSpec`'s two `FlapSurface` cases must stay green | — |
| **N3** | L8a: `Creased` and `creaseLayersThrough` for one request, on chosen faces, with `NotTheWorkingFold`, `LayerNotInThisFold`, `NoLayersChosen`. `creaseThroughLayers` rewritten over the unchecked worker. `Creased` also returns each share's material segment and letter, which the runner's records need (finding 5) | every face chosen differs from `creaseThroughLayers` on a `ThroughLayersSpec` input; the crane rows differ: at y = 1/4, faces {2, 3, 6, 7}, 4 ids, 76 faces; at the wing root, faces {2, 3, 6, 7, 32, 34, 35, 38}, 8 ids, 80 faces against `buildCraneWingWith WithoutWidestJoin`, ids compared as sets; `AtRest` writes a piece off 0 | N2 |
| **N4** | L8b: several requests in one `creaseAllAlongWith` call; `RequestRefused i`; a single request's refusal stays bare. N26 needs it; N14 does not, since one fold line is one request | two requests differ from one call over the concatenated shares | N3 |

### Cover and orders (05 L9–L10)

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N5** | L9: `orderedCover` and `CoverStretch` in `Origami.Visible`. `CoverError` exists already, from M3's fan counts ([`Visible.hs:815`](../src/Senbazuru/Origami/Visible.hs#L815)); reuse it and `inOneStack` per stretch, so the two refusals cannot drift apart | folded `quarter-fold.fold`, line (0.5, 0)–(1, 0.5): not 2, 1, 0, 3 from +z or not 3, 0, 1, 2 from −z; a dropped order is not `UnorderedCover`; a stretch along a shared edge lists faces | — |
| **N6** | L10a: `carryOrders`, with `CreasedNotAtRest`, `ChildOutsideParents`, `ParentsUnordered` | on the quarter fold creased `AtRest` and refolded, a rule of `stackingRules child` fails under the carried orders; a `FlatForAssignment` child is accepted | N3 (for the child); N2 if merged |
| **N7** | L10b: the crane test. The parent stacking is chosen by the tail relations, never by index (finding 4). Whether the carried orders equal a fresh solve's on the creased frame was UNVERIFIED, was measured at N6 and is **pinned by N7**: each is one of the creased frame's five, and the tucked one is not the first | a carried pair is lost | N6 |

### Selection (05 L11)

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N8** | `selectLayers` for "the flap containing", pure, on a `Folded` and a line, taking the seed's picked faces. Its error type needs a name of its own: `Sequence.Error.SelectionError` exists (finding 6) | the crane's two wings at y = 1/4, {2, 3, 6, 7} and {0, 1, 4, 5}, or at the wing root, {2, 3, 6, 7, 32, 34, 35, 38} and {0, 1, 4, 5, 33, 36, 37, 39}, differ. **The root row is the Haskell reproduction D8 requires of the first M4 PR.** Build its line from `wingRoot`, not a typed decimal: a line 1e-8 lower crosses 48 faces, not 40 | — |
| **N9** | The coupling check: a selection still joined to paper that stays | {6, 7} on the crane at y = 1/4 is accepted; so is {1} alone on the square base | N8 |
| **N10** | `top N`, with `DepthChangesAlong` | quarter fold: top 1 is not {2} from +z or not {3} from −z | N5, N8; question Q2 |
| **N11** | `FlapCovered` | quarter fold, seed near (1, 0): accepted either way; the control near (0, 1), in front, refused | N5, N10; question Q2 |
| **N12** | `top flap`, with `NoUncoupledFlap` | square base: not {0, 1} | N9, N10 |

### Runner

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N13** | `Resolve.flapOf` calls `selectLayers` on existing-crease hinges, so the rule is written once | any golden or refusal changes, E10's `FlapEndpointOrder` included | N8; question Q3 |
| **N14** | **Fold through layers.** `creaseAcross` on folded paper: ends for the line clear of the model; select, then `creaseLayersThrough AtRest`; carry the orders; record each new crease with its letter, joined end to end as `chordsAcross` does; `hingeAlong` allows crossed paper that does not move; a `MoveFailure` wrapping `ThroughError`. **This unblocks hand folding** | the spike's refused second fold still refuses; a fold on a flat sheet changes any byte | N1, N6, N8 |
| **N15** | `all layers`. *Built for one piece, after N16* | — | N14; question Q1 |
| **N16** | `top N` and `top flap` in the runner; the record pins every moving piece's seed. *Built for one piece; several pieces are refused ([owner decision 98](decisions.md#9-owner-decisions))* | the `Run.hs:692` text survives | N10, N12, N15; question Q4 |
| **N26** | Batch a step's new creases into one call: [#646](https://github.com/avalonalex/senbazuru/issues/646), which owner decision 77 deferred to M4 and which holds the scope and the done-when | the first record's `recordBefore` does not already hold the second diagonal | N4, N14 |

### Stacking (05 L12, D11)

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N17** | L12: `stackingWhere`, with `RelationOnOneFace`, `RelationNotOverlapping`, `RelationsContradict` | `stackingWhere b []` differs from `stackingSpace b` on a `StackingSpec` fixture; crane, solver sense: (9, 27) leaves other than 3 states; (9, 27) with (29, 8) leaves other than the one tucked state; (27, 10) reads as `Unstackable` | N0 |
| **N18** | `StackingChoiceError` in `Sequence.Error`: `StillAmbiguous`, `SeveralStackings` | an `expect refused` of either kind does not match | N17 |
| **N19** | `start folded`: the file's angles, then relations or `stacking first`; `StartFoldedNotRunYet` goes. *Built.* Then `checkpoint`, reusing it, with `CheckpointOutlineDiffers`. *Not built yet* | crane with N0's relations writes other than the tucked orders; one relation dropped is not `StillAmbiguous` | N18 |

### Tests and CI

| N | Scope | After |
| --- | --- | --- |
| **N20** | [#547](https://github.com/avalonalex/senbazuru/issues/547): fixtures in `beforeAll`, not `runIO`. Decided 2026-10-12, never built. A zero-match `stack test` run is timed 3 times before and after | — |
| **N21** | The slow CI job (owner decision 12): re-measure the files holding a test of 10 s or more at the PR's base, by [decisions' appendix](decisions.md#appendix-commands-behind-the-numbers) command 14; move them and their four goldens; `--skip` and `--match`; [§3](decisions.md#3-recorded-text-this-design-changes) row 15. Coordinates with M3's S38 ([#644](https://github.com/avalonalex/senbazuru/issues/644)), which also uses `describe "slow"` | N20 |
| **N22** | `repeat` in the runner: the isometry maps the sheet to itself; `RepeatNotSymmetric`; derived names | N14 |
| **N23** | Quarter-fold test 2 ([09 §2.3](09-testing-and-acceptance.md)): its source, rules T1–T5, and state 2's counts (9, 12, 4), **UNVERIFIED** as runner output when this was planned and measured as written by N23 | N14 |
| **N24** | The crane-wing prefix in the slow job, compared within 1e-12 with `buildCraneWingWith WithoutWidestJoin` at `wingRoot`, and its root golden (owner decision 48). Advances [#560](https://github.com/avalonalex/senbazuru/issues/560), which stays open: its done-when also holds work before M6 | N14, N19, N21 |
| **N25** | Last: test 2's page golden; [§3](decisions.md#3-recorded-text-this-design-changes) rows 16 and 18. Closes [#60](https://github.com/avalonalex/senbazuru/issues/60) | N23; M3's S40 ([#644](https://github.com/avalonalex/senbazuru/issues/644)), which changes what `run` draws by default |

`repeat`'s and `checkpoint`'s notes on a run page touch `Render.Sequence`, so
they follow [#643](https://github.com/avalonalex/senbazuru/issues/643).

## Roadmap

The order to run the slices in, and what each stage waits on. A *lane* is a
chain of slices on one subject, with one issue.

| Lane | Slices | Issue |
| --- | --- | --- |
| Record | N0 | [#700](https://github.com/avalonalex/senbazuru/issues/700) |
| Creasing | N1–N4 | [#701](https://github.com/avalonalex/senbazuru/issues/701) |
| Cover and orders | N5–N7 | [#702](https://github.com/avalonalex/senbazuru/issues/702) |
| Selection | N8–N12 | [#703](https://github.com/avalonalex/senbazuru/issues/703) |
| Runner | N13–N16, N26 | [#704](https://github.com/avalonalex/senbazuru/issues/704) |
| Stacking | N17–N19 | [#705](https://github.com/avalonalex/senbazuru/issues/705) |
| Tests and CI | N20–N25 | [#706](https://github.com/avalonalex/senbazuru/issues/706) |

### Stages

Stages 4 and 5 do not wait on each other, and their library slices (N9 to N13,
N17 and N18) do not wait on the gate, so they start during stages 2 and 3.

| Stage | Slices | What it gives | Waits on |
| --- | --- | --- | --- |
| **1. Ground** | N8, N0, N1, N2, N5, N20 | The wing-root selection reproduced in Haskell; the PRDs corrected; an error that names its point; the untouched-fold check; ordered cover; fixtures in `beforeAll` | nothing |
| **2. Crease and carry** | N3, then N6 and N4, then N7 | Chosen layers creased at rest, and the layer order carried across the new creases | N2 |
| **3. The gate** | N14 | A plain `fold P to Q` runs on folded paper, which is the second half of [PRD 12](12-prd-folding-by-hand.md)'s P1 gate | N1, N6, N8 |
| **4. Layer words** | N9, N10, N11, N12, N13, then N15, N16 | `all layers`, `top N layers` and `top flap` run | N5, N8, N14; Q1 to Q4 |
| **5. Stacking** | N17, N18, N19 | Relations choose a stacking; `start folded` and `checkpoint` run | N0 |
| **6. Close** | N21, N22, N23, N24, N26, then N25 | The slow job, `repeat`, both of M4's tests, batching, and #60 closed | N14, N19, N20; M3's S40 |

The longest chain is N2 → N3 → N6 → N14 → N15 → N16, six pull requests. The gate
is the fourth.

### Slices that share a file

The *After* columns say what a slice needs. They do not say which slices edit
the same file, and two pull requests open on one file cost a rebase each. Where
two of these are ready at once, they merge in the order given, as M3's
`Render.Sequence` slices did (#643).

| File | Slices, in merge order | How it was found |
| --- | --- | --- |
| `Origami/ThroughLayers.hs` | N1, N8, N3, N6, N4, N9, N10, N11, N12 | 05's Module lines put L6, L8, L10 and L11 all in this module |
| `Sequence/Run.hs` | N14 first, then one at a time as each is ready: N15, N16, N19, N22, N26 | `creaseAcross` (`:766`), the selector refusal (`:692`), and `start folded`, `checkpoint` and `repeat` (`:457`, `:621`) |
| `Sequence/Resolve.hs` | N13, N14 | `flapOf` (`:790`) and `hingeAlong` (`:599`) |
| `Sequence/Error.hs` | N1, N14, N18 | each adds or changes a constructor |
| Spec files that build a fixture in `runIO` | N20 before any slice that edits `CraneWingSpec` | [#547](https://github.com/avalonalex/senbazuru/issues/547) moves three specs |

### What gates M4 from outside

- **M3 is not finished.** Eight of its slices were open on 2026-12-05: S35,
  S32b, S36 and S37 ([#643](https://github.com/avalonalex/senbazuru/issues/643)),
  S38, S39 and S40 ([#644](https://github.com/avalonalex/senbazuru/issues/644))
  and S41 ([#645](https://github.com/avalonalex/senbazuru/issues/645)). N25
  waits on S40, and S40 waits on S35, S36, S37 and S39. So M3's last slices run
  beside stages 1 to 5, or #60 cannot close.
- **Four questions for the owner**, [below](#questions-for-the-owner-asked-at-their-own-slice).
  Q2 is the one to ask early: it can be measured once N5 and N8 have merged, and
  N10, N11, N12 and N16 all wait on it.
- **Branch protection.** N21 added the slow job, `slow tests`, and the owner
  listed it as a required check on `main` on 2026-12-07. Done.

### What waits on M4

- [PRD 12](12-prd-folding-by-hand.md)'s P1, the second half of its gate, on N14.
- [#426](https://github.com/avalonalex/senbazuru/issues/426), the flat water
  bomb's tuck chosen by relations, waited on N17, which is built.
- M5 and M6 ([decisions §8](decisions.md#8-milestones)).

## Findings that change the PRDs

Each was read or measured at `0b519f3`. The three scripts are in
[`research/scripts/m4/`](research/scripts/m4/), each run as

```bash
stack ghci senbazuru:lib --ghci-options="-ghci-script=PRDs/research/scripts/m4/NAME.ghci"
```

1. **D11's example crane relations cannot choose a stacking.** A *stacking* is
   one complete layer order where a model has several
   ([glossary-additions](glossary-additions.md#running-a-sequence)); the crane
   has five. [D11](decisions.md#d11-stacking-choices-are-relations),
   [02 §7](02-language-semantics.md) and
   [decisions §7](decisions.md#7-examples) give two relations,
   `layers (1/4, 1/5) above (3/8, 5/9)` and `layers (4/9, 3/8) above (1/4, 1/5)`,
   and say they leave exactly one. The points are faces 10, 27 and 29, as the
   PRD says. But face 10 lies above 27 and below 29 in **all five** stackings,
   by rules alone. So the relations leave all five, or contradict, depending on
   the reader's side. What separates the five is the tail faces 8, 9, 11, 12,
   13 and 14. `crane-relations.ghci` prints this.
   - **Relations that work**, in the solver's sense (first face on the +z
     side): "9 above 27" leaves stackings 2, 3 and 4; "29 above 8" leaves 0, 1
     and 2; together they leave exactly 2. N0 chooses points inside faces 9 and
     8 and works out the reader's side: the crane fixture lands upside down.
   - **Stacking 2 is the tucked one**: all eight tail faces, 8–15, lie above
     faces 27 and 65 and below 29 and 66. No other stacking does this
     (`crane-parent-stacking.ghci`: only k = 2 gives `True`). Tests assert the
     tuck, never "index 2", which is an accident of face ids.
2. **PRD 12 cites the backstop.** The live refusal is `Run.hs:767-771`
   ([above](#what-blocks-hand-folding-today)).
3. **False claims in 05.**
   - L7 says no test names `FlapStartMismatch`, `FlapSurface` or
     `FlapGeometry`. `RunSpec.hs:1048` and `:1072` expect `FlapSurface` from
     real runs, and `ErrorSpec` and `ExplainSpec` list the names.
   - L6 says `coord` is exported. It is not
     ([`Query.hs:485`](../src/Senbazuru/Fold/Query.hs#L485)).
   - L6 misses `ErrorSpec.hs:386`, which builds the constructor it changes.
   - L10 cites `CraneWing.hs:135-138` for the stacking index; it is `:163`.
     About fifteen other line citations have drifted by a few lines. The owner
     accepted stale line numbers on 2026-10-03, so N0 fixes only those that
     now point at the wrong thing.
4. **The quarter fold's cover is as L9 says.** `quarter-fold-cover.ghci`:
   the four faces over (0.75, 0.25) read 2, 1, 0, 3 from +z and 3, 0, 1, 2
   from −z. L9's "UNVERIFIED in Haskell" can go.
5. **L8 alone does not serve the runner.** The runner holds an infinite line
   and needs two ends; it needs the selection first, since unselected layers
   get no crease; and its records need each crease's material segment and
   letter, which L8's `Creased` sketch does not return.
6. **Names that already exist.** `Sequence.Error.SelectionError` is the
   runner's type, with other constructors than L11's sketch. L9's
   `UnorderedOverlap` was built as `UnorderedCover`.
7. **#60's done-when 2 is false as written.** It says the quarter-fold golden
   does not move. `WriteSpec.hs:129-135` records that the written page cannot
   equal it, because the state rule writes `F`. Row 3's rewrite never reached
   the issue.
8. **`start folded`, `checkpoint` and `repeat` parse and print, and none
   runs** (`Run.hs:457`, `:621`). A run never chooses a stacking today: a
   fold's layer order comes from where the moving paper lands.

## Questions for the owner, asked at their own slice

Each is asked with measurements when its slice starts, and recorded as an owner
decision from 93 on. N3 took 80 and N6 took 92; this line first said
[PRD 12](12-prd-folding-by-hand.md) took 80–91, which decisions §9 does not
show and is **UNVERIFIED**.

| Q | Question | Asked by |
| --- | --- | --- |
| Q1 | `moving P` against `flap containing P`: 02 §6.3's table makes `moving P` a selection of its own, while the grammar and `examples/traditional-crane.foldseq` combine it with `top flap` and `all layers` as the moving side. And is `all layers` with no seed refused as `SeedMissing`? **Decided 2026-12-09** ([owner decision 99](decisions.md#9-owner-decisions)): with a layer word, P says which side moves and the word chooses the layers; with none, P chooses its flap; a layer word with no side is `SeedMissing` | N15 |
| Q2 | `top N` and the covered check on a hinge along existing creases. L9 leaves out faces that run down the line, so both count nothing there, and 6 of the crane's 12 some-layer steps are of that kind. Also: is `top N` folded `behind` always covered, and how often does `DepthChangesAlong` refuse? **Decided, [owner decision 93](decisions.md#9-owner-decisions)**, but for the `behind` part, which N10 measures | N10, N11 |
| Q3 | Does the covered check apply to today's flap-containing path? If so, E10's pinned refusal may change kind | N13 |
| Q4 | A `top N` selection may be several separate pieces. `Flap` takes one moving set and a record holds one seed, so `unfold` would break. **Decided 2026-12-09** ([owner decision 98](decisions.md#9-owner-decisions)): N16 runs a selection that is one piece and refuses several as not run yet; turning several together is a later slice | N16 |

## Picking this up

1. Read [§Status](#status) and `gh issue list` for anything filed since.
2. Check that the next slice's *After* column has merged.
3. One worktree and one branch per slice (AGENTS.md, Workflow). Open the PR,
   then review it.
4. Each PR that changes the design adds its C row to
   [decisions](decisions.md#changes-since-draft-v2), taking the next free
   number at its last rebase, as M3 did.
5. Update [§Status](#status) in the same PR.
