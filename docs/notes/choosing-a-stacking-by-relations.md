# Say which layer order you mean by saying what lies on what

A flat-folded model usually has several valid
[layer orders](../glossary.md#origami)
([several-stackings.md](several-stackings.md)); the crane fixture has five. To
draw or go on folding one of them, something has to say which. There are two
ways to say it, and this note is about why the second is the better one and
what it costs.

**By number.** `--stacking 2` asks for the third order the search finds. That
number is an accident: the search tries pairs of faces in id order, so
renumbering the faces renumbers the orders. And it says nothing to a reader. "2"
does not tell you what the model looks like.

**By relation.** A *relation* is a pair of faces, the first *above* the second.
A model folded flat lies in one plane, z = 0, and "above" means on the +z side
of the other face where the two overlap. "Face 9 is above face 27" is a fact about
the paper that stays true however the orders are numbered, and a person can
check it against a folded crane. `Origami.Stacking.stackingWhere` takes a list
of relations and hands back every layer order in which all of them hold.

## Put the relations in before the search, not after

The plain way to build that is to list every order and keep the ones that
agree. It works on the crane, which has five. It does not work in general, for
the reason [several-stackings.md](several-stackings.md) gives for not listing
orders at all: there can be more of them than atoms in the universe, and the
search is cut off by a budget of guesses, so the list a filter reads may not
hold the order asked for.

So the relations are written in as *decided pairs* before the solver starts,
exactly as if a crease had said them. The solver's first stage, propagation,
takes each rule the paper imposes ([taco-taco.md](taco-taco.md)) and settles
any pair the rule leaves only one answer for. A relation gives it more to work
from, and it carries each one as far as the rules reach.

On the crane that is a long way. These numbers are from
`PRDs/research/scripts/m4/crane-relations-through-where.ghci`:

| relations | pairs settled, of 892 | pairs left open | guesses | orders left |
| --- | --- | --- | --- | --- |
| none | 805 | 87 | 8 | 5 |
| 9 above 27 | 844 | 48 | 4 | 3 |
| 29 above 8 | 844 | 48 | 4 | 3 |
| both | 892 | 0 | 0 | 1 |

Faces 8 and 9 are two of the eight faces at the tip of the tail, and 27 and 29 are faces of
the body on either side of where the tail can be tucked. One relation settles 39 pairs that were
open. Both settle all 87, so the answer comes from propagation alone and the
search has nothing to do. A filter would have needed the eight guesses first.

The one order left is the crane with its tail tucked: each of the eight faces at
the tip of the tail, 8 to 15, above body faces 27 and 65 and below 29 and 66.

## A relation can be wrong, and that is not the paper's fault

Face 10 is above face 27 in all five of the crane's orders. Ask for 27 above 10
and the solver fails the way it fails on paper that cannot be folded at all: a
rule with no way to hold. Reporting that as "the layers cannot be stacked" would
blame the model for the question.

So when a solve with relations fails that way, the model is solved once more
without them. If that fails too, the model is at fault and says so as it always
did. If it succeeds, the relations are: the refusal is `RelationsContradict`,
with the relations and the faces that show it. Two relations that say opposite
things about one pair are caught before any solving and named as those two.

It is fair to ask whether propagation always catches a set of relations no
order satisfies, or whether some sets get past it and are only refused when the
search comes up empty. The code handles both. On the fixtures here only the
first was ever seen, in a trial made once with a scratch program that is not
in the tree. On the crane, the kabuto and the 2×2 grid there are 5,050
pairs of relations where each alone leaves some order and the two together
leave none, and propagation refused every one. The same goes for the 11,161
triples on the crane where any two leave an order and all three leave none.

## What a relation is not

- **Not FOLD's `faceOrders` sign.** FOLD writes a pair's order against the
  second face's normal ([glossary](../glossary.md#the-fold-format)), so the same
  stack reads `1` or `-1` depending on which way up that face lies. A relation
  is against +z and does not care.
- **Not "above as you see it".** Turn the model over and what you see on top is
  what was underneath. A caller that means the reader's side swaps the pair
  when the reader is looking from −z.

## References

- `Senbazuru.Origami.Stacking`, `stackingWhere`, whose comment has the line
  that looks like a typo: `(f, g)` is stored as "is the lower id above?", so it
  is stored as `True` exactly when `f` is the smaller number.
- [several-stackings.md](several-stackings.md) on why orders are counted as a
  product and never listed.
- `PRDs/decisions.md`, D11, for why a fold sequence chooses its stacking this
  way and what the runner does when the relations leave more than one.
