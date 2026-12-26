import Lean.Data.Json
import Mettapedia.Machines.IterBehavior

/-!
Replay the same proposed calls as the native loop and pinned Iter.
Only the fixture inputs cross this boundary. In particular Lean computes
the retained prefix, the two finish bits and the next clock itself.
-/

open Lean Mettapedia.Machines.IterController

structure Sample where
  userTask : Option Bool
  burst : Bool
  post : Bool
  count : Nat
  names : List String
  deriving FromJson

structure Batch where
  limit : Nat
  cap : Nat
  installed : Bool
  samples : Array Sample
  deriving FromJson

def observe (limit cap : Nat) (installed : Bool) (s : Sample) : Except String Json := do
  let signal : Signal := match s.userTask with
    | none => .quiet
    | some true => .user
    | some false => .notice
  let p : Upstream.Pace := ⟨s.count, s.burst, s.post⟩
  -- The fixture can install only the built-in nop. Each proposal has
  -- valid object arguments. The observation applies the call cap first.
  let v : Upstream.Cycle := ⟨signal, s.names.map (fun name =>
    ⟨name, if installed && name == "nop" then some .returned else none⟩)⟩
  let .prepare direction _ _ := Upstream.prompt p signal
    | throw "poll did not prepare a request"
  let label := match direction with
    | .direct => "Direct"
    | .select => "Select"
    | .continue => "Continue"
    | .explore => "Explore"
  let row (cycle : Upstream.Cycle) :=
    let q := Upstream.next limit cap p cycle
    Json.arr #[toJson label, toJson q.post, toJson q.count, toJson q.burst,
      toJson (Upstream.rest limit cap p cycle), toJson (s.names.take cap)]
  return Json.arr #[row v, row (SuccessfulNop.observed cap v)]

def main : IO Unit := do
  let line ← (← IO.getStdin).getLine
  let batch : Batch ← IO.ofExcept (Json.parse line >>= fromJson?)
  for sample in batch.samples do
    let result ← IO.ofExcept (observe batch.limit batch.cap batch.installed sample)
    IO.println result.compress
