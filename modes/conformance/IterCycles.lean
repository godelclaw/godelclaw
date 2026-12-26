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
  samples : Array Sample
  deriving FromJson

def observe (limit cap : Nat) (s : Sample) : Except String Json := do
  let signal : Signal := match s.userTask with
    | none => .quiet
    | some true => .user
    | some false => .notice
  let p : Upstream.Pace := ⟨s.count, s.burst, s.post⟩
  -- The fixture has an empty executable snapshot. No tool gets a receipt.
  let v : Upstream.Cycle := ⟨signal, s.names.map (fun name => ⟨name, none⟩)⟩
  let q := Upstream.next limit cap p v
  let .prepare direction _ _ := Upstream.prompt p signal
    | throw "poll did not prepare a request"
  let label := match direction with
    | .direct => "Direct"
    | .select => "Select"
    | .continue => "Continue"
    | .explore => "Explore"
  return Json.arr #[toJson label, toJson q.post, toJson q.count, toJson q.burst,
    toJson (Upstream.rest limit cap p v), toJson (s.names.take cap)]

def main : IO Unit := do
  let line ← (← IO.getStdin).getLine
  let batch : Batch ← IO.ofExcept (Json.parse line >>= fromJson?)
  for sample in batch.samples do
    let result ← IO.ofExcept (observe batch.limit batch.cap sample)
    IO.println result.compress
