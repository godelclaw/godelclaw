import Lean.Data.Json
import Mettapedia.Machines.IterStream

/-!
Check the decision tables observed from the receiving Iter module. The
input contains no proposed witnesses. For each clock and starting bit,
return the first distinguishing suffix, or null when none exists.
An empty list is an immediate difference at the save boundary.
-/

open Lean Mettapedia.Machines.IterController

namespace Handoff

structure Save where
  rest : Bool
  fresh : Bool
  reset : Bool
  deriving FromJson

def Save.answer (s : Save) : Answer := .boundary s.rest s.fresh s.reset

/-- Each tally field names the previous bit followed by the new name.
The finish rows come from applying the actual received continuation. -/
structure Reading where
  full : Bool
  offOff : Bool
  offOn : Bool
  onOff : Bool
  onOn : Bool
  clear : Save
  seen : Save
  deriving FromJson

def Reading.table (row : Reading) : Revision.Table Answer where
  tally s b := if s then (if b then row.onOn else row.onOff)
               else (if b then row.offOn else row.offOff)
  finish s := if s then row.seen.answer else row.clear.answer

def witness (row : Reading) (prior : Bool) : Option (List Bool) :=
  Revision.difference (Revision.upstream row.full) row.table prior prior

theorem no_difference_iff (row : Reading) (prior : Bool) :
    witness row prior = none ↔
      ∀ xs : List Bool, Revision.run row.table prior xs =
        (Stream.save (xs.foldl (· || ·) prior) row.full).answer := by
  rw [witness, Revision.difference_none]
  simp only [Stream.finish]
  exact ⟨fun h xs => (h xs).symm, fun h xs => (h xs).symm⟩

/-- A difference can be too long for the remaining positions. Empty
is a real suffix of length zero and rules out even an immediate save. -/
def throughCap (row : Reading) (prior : Bool) (remaining : Nat) : Bool :=
  match witness row prior with
  | none => true
  | some xs => decide (remaining < xs.length)

theorem throughCap_iff (row : Reading) (prior : Bool) (remaining : Nat) :
    throughCap row prior remaining = true ↔
      ∀ xs : List Bool, xs.length ≤ remaining →
        Revision.run row.table prior xs =
          Revision.run (Revision.upstream row.full) prior xs := by
  unfold throughCap
  cases h : witness row prior with
  | none =>
    have all := (Revision.difference_none ..).mp (show
        Revision.difference (Revision.upstream row.full) row.table prior prior = none from h)
    exact ⟨fun _ xs _ => (all xs).symm, fun _ => rfl⟩
  | some xs =>
    change Revision.difference (Revision.upstream row.full) row.table prior prior = some xs at h
    rw [decide_eq_true_eq]
    constructor
    · intro longer ys fit
      exact (Revision.difference_shortest h ys (Nat.lt_of_le_of_lt fit longer)).symm
    · intro ok
      exact Nat.lt_of_not_ge (fun fit => (Revision.difference_some h).2 (ok xs fit).symm)

theorem saved_replays (row : Reading) (prior : Bool) (cap : Nat)
    (pass : throughCap row prior cap = true) (calls : List Upstream.Call) (layers : Layers) :
    step (.finish (prior || Upstream.calledNop cap calls) row.full) layers =
      some (Revision.run row.table prior (Revision.names (calls.take cap)), layers) := by
  have fit : (Revision.names (calls.take cap)).length ≤ cap := by
    simp [Revision.names, Nat.min_le_left]
  rw [(throughCap_iff ..).mp pass _ fit, Revision.run, Revision.tally_retained]
  rfl

/-- At the start of the batch this agrees with the clock, pace and
task selection of the upstream cycle model. -/
theorem whole_batch (row : Reading) (limit cap : Nat) (p : Upstream.Pace) (v : Upstream.Cycle)
    (clock : row.full = Upstream.full limit p v) (pass : throughCap row false cap = true) :
    let pause := Upstream.rest limit cap p v
    Revision.run row.table false (Revision.names (v.calls.take cap)) =
      .boundary pause (Upstream.next limit cap p v).burst pause := by
  have replay := saved_replays row false cap pass v.calls {}
  rw [clock, Bool.false_or] at replay
  exact (Prod.mk.inj (Option.some.inj replay.symm)).1

end Handoff

def main : IO Unit := do
  let line ← (← IO.getStdin).getLine
  let rows : Array Handoff.Reading ← IO.ofExcept (Json.parse line >>= fromJson?)
  for row in rows do
    IO.println (toJson [Handoff.witness row false, Handoff.witness row true]).compress
