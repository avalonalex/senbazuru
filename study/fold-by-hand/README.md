# Fold paper by hand

A throwaway spike. It asks whether folding a square with the pointer can
write an ordinary `.foldseq`, with the existing runner deciding every fold.
The server keeps the session as `.foldseq` text and re-runs the whole source
on every gesture. The page only draws what `Origami.Visible` says can be seen,
and sends drags back. Start from the repository root, because the server reads
`study/fold-by-hand/index.html` by that relative path:

```bash
stack build senbazuru:exe:senbazuru-fold-by-hand
./.stack-work/dist/aarch64-osx/ghc-9.6.7/build/senbazuru-fold-by-hand/senbazuru-fold-by-hand
```

Then open <http://127.0.0.1:8765/>. A port given as an argument replaces 8765.
`stack exec` can launch an older build, so the binary is named by path. On
another machine, `stack path --dist-dir` gives the first part of that path.

- **Drag** a point of the paper to where it should go. The paper follows,
  and letting go creases it: `fold in front P to Q`. Points snap to corners,
  crease ends and simple fractions.
- **Shift-drag** creases and opens again (a pre-crease).
- `m` changes between in front (valley) and behind (mountain). `a` asks for
  all layers, which the runner cannot do yet. `z` undoes, `u` unfolds the
  last fold, `t` turns over and `r` rotates. Escape cancels a drag.
- The links download the session as `.foldseq` or as the `.fold` it writes.

A second fold runs. A fold whose line crosses folded paper where no crease
runs yet creases through the layers that move, the flap containing the point
dragged (N14 of `PRDs/m4-plan.md`). When this spike was written such a fold
was refused, and pre-creasing first was the way round it. `all layers` is
still refused: the words that choose layers are later slices of milestone M4.
