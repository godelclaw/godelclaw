import Mettapedia.Machines.Intention

/- Print closed pairs of input and expected output for Plan.module.
   The actual controller runs in CeTTa. -/
open Mettapedia.Machines.Intention

def slot : Nat → String
  | 0 => "(\"Here\")"
  | n + 1 => s!"(\"There\" {slot n})"

def code : Plan Nat → String
  | .stop _ => "(\"Ask\")"
  | .trial a p q => s!"(\"Try\" {slot a} {code p} {code q})"
  | .repeatWhile a q => s!"(\"While\" {slot a} {code q})"

def reason : Reason → String
  | .choice => "Choice"
  | .done => "Done"
  | .lost => "Lost"
  | .interrupted => "Interrupted"

def evidence : Evidence → String
  | .holds => "Holds"
  | .breaks => "Breaks"
  | .stop r => reason r

def tests (p : Plan Nat) : IO Unit := do
  let next := match p.request with
    | none => "(\"Return\" (\"Choice\"))"
    | some a => s!"(\"Need\" {slot a})"
  IO.println s!"((\"Next\" {code p}) {next})"
  if p.request.isSome then
    for e in [Evidence.holds, .breaks, .stop .choice, .stop .done, .stop .lost, .stop .interrupted] do
      let q := p.after e
      let expected := match e, q with
        | .stop _, .stop r => s!"(\"Return\" (\"{reason r}\"))"
        | _, _ => s!"(\"Resume\" {code q})"
      IO.println s!"((\"Observe\" {code p} (\"{evidence e}\")) {expected})"

def main : IO Unit := do
  let ask : Plan Nat := .stop .choice
  let continuations := [ask, .trial 1 ask ask, .repeatWhile 2 ask]
  tests ask
  for a in [0, 1, 2] do
    for no in continuations do
      tests (.repeatWhile a no)
      for yes in continuations do tests (.trial a yes no)
