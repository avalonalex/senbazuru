-- |
-- Module      : Test.Slow
-- Description : The one group name that sends a test to CI's slow job.
--
-- CI runs the suite as two jobs. The one every push waits on, @build and
-- test@, passes hspec @--skip \/slow\/@; the other, @slow tests@, passes
-- @--match \/slow\/@ and runs beside it. Owner decision 12 of
-- @PRDs\/decisions.md@ makes both required before a merge, so nothing is
-- tested less: the slow tests only stop holding up the quick ones. (Required
-- means listed by name in @main@'s branch protection, which only the owner
-- can do.) @stack test@ with no
-- arguments, and so @make check@, still runs every example.
--
-- == Why this is a module, when it is one line
--
-- hspec has no tags. A filter is a piece of text looked for in an example's
-- /path/, which is the names of the groups around it and then its own name,
-- joined by slashes: @CraneWing\/slow\/checked crane wing\/adds only four
-- wing creases ...@. So \"slow\" is nothing but a group's name, and the two
-- jobs agree on which examples are slow only while every such group is
-- spelled the same way. 'slow' is that spelling, written once. A spec that
-- wrote @describe \"Slow\"@ or @describe \"slow tests\"@ by hand would run in
-- the quick job and nobody would be told.
--
-- == What goes under it
--
-- * __A spec file holding a test of ten seconds or more, whole.__ Never the
--   one slow test alone: a file's tests share a fixture, and the fixture is
--   usually where the time goes. The time is each example's own, as
--   @--print-slow-items@ prints it in a full run with CI's arguments. Wrap
--   the whole of the file's @spec@.
-- * __A crane-sized fixture__ (@crane.fold@ has 72 faces) in a file that is
--   otherwise quick: wrap the group that builds it.
--
-- == What a newcomer would get wrong
--
-- * __The fixture has to be built in @beforeAll@, not @runIO@.__ hspec runs a
--   @runIO@ action while it builds the tree of examples, before any filter
--   chooses among them, so the quick job would still pay for it.
--   @beforeAll@ runs when the first example under it does.
-- * __The pattern has a slash on both sides, and that is deliberate.__ It
--   matches a group named exactly @slow@, wherever it sits in the path.
--   Without the slashes, @--skip slow@ would also drop any example whose own
--   sentence has the word in it.
-- * __No other group may be named @slow@,__ and no example's name may contain
--   @\/slow\/@, or it changes jobs.
module Test.Slow
  ( slow,
  )
where

import Test.Hspec (SpecWith, describe)

-- | Put a group of examples in CI's slow job.
--
-- Its type takes any fixture argument, so it wraps a @spec@ that begins with
-- @beforeAll@ as well as one that does not, and goes inside or outside
-- @parallel@ alike.
slow :: SpecWith a -> SpecWith a
slow = describe "slow"
