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

**Next action:** N0, and in parallel N1, N2, N5 and N20, which wait on nothing.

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

**The shortest chain that unblocks a plain `fold P to Q` on folded paper** is
N2 → N3 → N6 → N8 → N14, with N1 before N14. Everything else in M4 can follow
it.

## Slices

Each N is one pull request. *After* names what must merge first. *Red if* names
the change that would make its test fail, as
[AGENTS.md](../AGENTS.md)'s testing rules ask.

### Record

| N | Scope | After |
| --- | --- | --- |
| **N0** | Correct the PRDs where [§Findings](#findings-that-change-the-prds) says they are wrong: D11's crane relations (finding 1), the false claims (finding 3), PRD 12's citation (finding 2). Post [decisions §3](decisions.md#3-recorded-text-this-design-changes) row 3's rewrite of #60's done-when as a comment on #60. File L6's issue ([§10](decisions.md#10-corrections) item 31, never filed). Changes only `PRDs/` | — |

### Creasing ([05](05-prd-library-additions.md) L6–L8)

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N1** | L6: `LineStopsOnTheModel !CreaseEnd !V2 !FaceId`; export `coord`; delete `creaseEndFlag`. Update the pinned sentence in `ThroughLayersSpec`, `ErrorSpec.hs:386` (which the PRD missed) and the `usage.md` example, re-run on `bird-base.cp`. [§3](decisions.md#3-recorded-text-this-design-changes) row 17 | a flag name remains in the sentence; the carried point is not the end given | — |
| **N2** | L7: `StartError` and `untouchedFold` in `Origami.Folding`; `Flap.prepareHinge` calls it, then its surface check | a new `FlapSpec` case moving one vertex by 1e-6 no longer gives `FlapStartMismatch`. It is the first test of that check. `RunSpec`'s two `FlapSurface` cases must stay green | — |
| **N3** | L8a: `Creased` and `creaseLayersThrough` for one request, on chosen faces, with `NotTheWorkingFold`, `LayerNotInThisFold`, `NoLayersChosen`. `creaseThroughLayers` rewritten over the unchecked worker. `Creased` also returns each share's material segment and letter, which the runner's records need (finding 5) | every face chosen differs from `creaseThroughLayers` on a `ThroughLayersSpec` input; the crane rows differ: at y = 1/4, faces {2, 3, 6, 7}, 4 ids, 76 faces; at the wing root, faces {2, 3, 6, 7, 32, 34, 35, 38}, 8 ids, 80 faces against `buildCraneWingWith WithoutWidestJoin`, ids compared as sets; `AtRest` writes a piece off 0 | N2 |
| **N4** | L8b: several requests in one `creaseAllAlongWith` call; `RequestRefused i`; a single request's refusal stays bare | two requests differ from one call over the concatenated shares | N3 |

### Cover and orders (05 L9–L10)

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N5** | L9: `orderedCover` and `CoverStretch` in `Origami.Visible`. `CoverError` exists already, from M3's fan counts ([`Visible.hs:815`](../src/Senbazuru/Origami/Visible.hs#L815)); reuse it and `inOneStack` per stretch, so the two refusals cannot drift apart | folded `quarter-fold.fold`, line (0.5, 0)–(1, 0.5): not 2, 1, 0, 3 from +z or not 3, 0, 1, 2 from −z; a dropped order is not `UnorderedCover`; a stretch along a shared edge lists faces | — |
| **N6** | L10a: `carryOrders`, with `CreasedNotAtRest`, `ChildOutsideParents`, `ParentsUnordered` | on the quarter fold creased `AtRest` and refolded, a rule of `stackingRules child` fails under the carried orders; a `FlatForAssignment` child is accepted | N3 (for the child); N2 if merged |
| **N7** | L10b: the crane test. The parent stacking is chosen by the tail relations, never by index (finding 4). Whether the carried orders equal a fresh solve's on the creased frame is **UNVERIFIED**; if they differ, that is a finding to raise, not a bug to work around | a carried pair is lost | N6 |

### Selection (05 L11)

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N8** | `selectLayers` for "the flap containing", pure, on a `Folded` and a line, taking the seed's picked faces. Its error type needs a name of its own: `Sequence.Error.SelectionError` exists (finding 6) | the crane's two wings at y = 1/4, {2, 3, 6, 7} and {0, 1, 4, 5}, or at the wing root, {2, 3, 6, 7, 32, 34, 35, 38} and {0, 1, 4, 5, 33, 36, 37, 39}, differ. **The root row is the Haskell reproduction D8 requires of the first M4 PR.** Build its line from `wingRoot`, not a typed decimal: a line 1e-8 lower crosses 48 faces, not 40 | — |
| **N9** | The coupling check: a selection still joined to paper that stays | {6, 7} on the crane at y = 1/4 is accepted; so is {1} alone on the square base | N8 |
| **N10** | `top N`, with `DepthChangesAlong` | quarter fold: top 1 is not {2} from +z or not {3} from −z | N5, N8; question Q2 |
| **N11** | `FlapCovered` | quarter fold, seed near (1, 0): accepted either way; the control near (0, 1), in front, refused | N5, N8; question Q2 |
| **N12** | `top flap`, with `NoUncoupledFlap` | square base: not {0, 1} | N9, N10 |

### Runner

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N13** | `Resolve.flapOf` calls `selectLayers` on existing-crease hinges, so the rule is written once | any golden or refusal changes, E10's `FlapEndpointOrder` included | N8; question Q3 |
| **N14** | **Fold through layers.** `creaseAcross` on folded paper: ends for the line clear of the model; select, then `creaseLayersThrough AtRest`; carry the orders; record each new crease with its letter, joined end to end as `chordsAcross` does; `hingeAlong` allows crossed paper that does not move; a `MoveFailure` wrapping `ThroughError`. **This unblocks hand folding** | the spike's refused second fold still refuses; a fold on a flat sheet changes any byte | N1, N4, N6, N8 |
| **N15** | `all layers` | — | N14; question Q1 |
| **N16** | `top N` and `top flap` in the runner; the record pins every moving piece's seed | the `Run.hs:692` text survives | N10, N12, N15; question Q4 |

### Stacking (05 L12, D11)

| N | Scope | Red if | After |
| --- | --- | --- | --- |
| **N17** | L12: `stackingWhere`, with `RelationOnOneFace`, `RelationNotOverlapping`, `RelationsContradict` | `stackingWhere b []` differs from `stackingSpace b` on a `StackingSpec` fixture; crane, solver sense: (9, 27) leaves other than 3 states; (9, 27) with (29, 8) leaves other than the one tucked state; (27, 10) reads as `Unstackable` | N0 |
| **N18** | `StackingChoiceError` in `Sequence.Error`: `StillAmbiguous`, `SeveralStackings` | an `expect refused` of either kind does not match | N17 |
| **N19** | `start folded`: the file's angles, then relations or `stacking first`; `StartFoldedNotRunYet` goes. Then `checkpoint`, reusing it, with `CheckpointOutlineDiffers` | crane with N0's relations writes other than the tucked orders; one relation dropped is not `StillAmbiguous` | N18 |

### Tests and CI

| N | Scope | After |
| --- | --- | --- |
| **N20** | [#547](https://github.com/avalonalex/senbazuru/issues/547): fixtures in `beforeAll`, not `runIO`. Decided 2026-10-12, never built. A zero-match `stack test` run is timed 3 times before and after | — |
| **N21** | The slow CI job (owner decision 12): re-measure the files holding a test of 10 s or more at the PR's base, by [decisions' appendix](decisions.md#appendix-commands-behind-the-numbers) command 14; move them and their four goldens; `--skip` and `--match`; [§3](decisions.md#3-recorded-text-this-design-changes) row 15. Coordinates with M3's S38 ([#644](https://github.com/avalonalex/senbazuru/issues/644)), which also uses `describe "slow"` | N20 |
| **N22** | `repeat` in the runner: the isometry maps the sheet to itself; `RepeatNotSymmetric`; derived names | N14 |
| **N23** | Quarter-fold test 2 ([09 §2.3](09-testing-and-acceptance.md)): its source, rules T1–T5, and state 2's counts (9, 12, 4), which are **UNVERIFIED** as runner output | N14 |
| **N24** | The crane-wing prefix in the slow job, compared within 1e-12 with `buildCraneWingWith WithoutWidestJoin` at `wingRoot`, and its root golden. Closes [#560](https://github.com/avalonalex/senbazuru/issues/560) | N14, N19, N21 |
| **N25** | Last: test 2's page golden; [§3](decisions.md#3-recorded-text-this-design-changes) rows 16 and 18. Closes [#60](https://github.com/avalonalex/senbazuru/issues/60) | N23; M3's S40 ([#644](https://github.com/avalonalex/senbazuru/issues/644)), which changes what `run` draws by default |

`repeat`'s and `checkpoint`'s notes on a run page touch `Render.Sequence`, so
they follow [#643](https://github.com/avalonalex/senbazuru/issues/643).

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
decision from 92 on ([PRD 12](12-prd-folding-by-hand.md) took 80–91).

| Q | Question | Asked by |
| --- | --- | --- |
| Q1 | `moving P` against `flap containing P`: 02 §6.3's table makes `moving P` a selection of its own, while the grammar and `examples/traditional-crane.foldseq` combine it with `top flap` and `all layers` as the moving side. And is `all layers` with no seed refused as `SeedMissing`? | N15 |
| Q2 | `top N` and the covered check on a hinge along existing creases. L9 leaves out faces that run down the line, so both count nothing there, and 6 of the crane's 12 some-layer steps are of that kind. Also: is `top N` folded `behind` always covered, and how often does `DepthChangesAlong` refuse? | N10, N11 |
| Q3 | Does the covered check apply to today's flap-containing path? If so, E10's pinned refusal may change kind | N13 |
| Q4 | A `top N` selection may be several separate pieces. `Flap` takes one moving set and a record holds one seed, so `unfold` would break | N16 |

## Picking this up

1. Read [§Status](#status) and `gh issue list` for anything filed since.
2. Check that the next slice's *After* column has merged.
3. One worktree and one branch per slice (AGENTS.md, Workflow). Open the PR,
   then review it.
4. Each PR that changes the design adds its C row to
   [decisions](decisions.md#changes-since-draft-v2), taking the next free
   number at its last rebase, as M3 did.
5. Update [§Status](#status) in the same PR.
