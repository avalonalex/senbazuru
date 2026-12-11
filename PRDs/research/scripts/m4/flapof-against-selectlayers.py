"""Does `Resolve.flapOf` choose the paper `selectLayers` chooses?

N13 of the M4 plan asked for `flapOf` to call `selectLayers`, so that the rule
for the flap containing a seed is written once. This patches the runner to ask
both at every fold that names its paper by a seed, and to stop the step with a
line starting XCHECK where they differ or where `selectLayers` refuses.

Run from the repository's root, on a clean checkout, and put the file back
afterwards:

    python3 PRDs/research/scripts/m4/flapof-against-selectlayers.py
    stack test --ta '--match Senbazuru.Sequence --match CraneWing' 2>&1 | grep -ao 'XCHECK.*' | sort | uniq -c
    git checkout src/Senbazuru/Sequence/Run.hs

As run on 2026-12-10 (decisions C196): no "XCHECK differ" in 719 examples,
and five "XCHECK refused", four for a face that is not convex and one for a
face with no area on a sheet scaled by 1e-5.
"""

import io

RUN = "src/Senbazuru/Sequence/Run.hs"
source = io.open(RUN, encoding="utf-8").read()


def swap(old, new):
    global source
    assert source.count(old) == 1, old
    source = source.replace(old, new)


swap("  let choose flat' at = do\n", "  let choose fd flat' at = do\n")
swap(
    "          Nothing -> (,) m <$> first (refusedAt place . Selecting) (flapOf flat' at candidates m picked)\n",
    """          Nothing -> do
            sel <- first (refusedAt place . Selecting) (flapOf flat' at candidates m picked)
            case selectLayers (FlapContaining m picked) (twoPointsOf at) fd of
              Right faces | faces == S.fromList (selectionMoving sel) -> Right ()
              Right faces -> Left (refusedAt place (JoinBroken ("XCHECK differ " <> tshow (length (selectionMoving sel), S.size faces))))
              Left err -> Left (refusedAt place (JoinBroken ("XCHECK refused " <> explain err)))
            pure (m, sel)
""",
)
swap("      (_, _, turning) <- choose flatCreased foldAt\n", "      (_, _, turning) <- choose foldedCreased flatCreased foldAt\n")
swap("  chosen@(_, _, turning) <- choose flatAnchored foldAt\n", "  chosen@(_, _, turning) <- choose foldedAnchored flatAnchored foldAt\n")
swap("        picked <- choose renamed at\n", "        picked <- choose refolded renamed at\n")
io.open(RUN, "w", encoding="utf-8").write(source)
