import Lean.Data.Json
import Mettapedia.CognitiveArchitecture.RecurringDecision
import Mettapedia.CognitiveArchitecture.TeamChecks

/-!
A one-exchange probe for independently checkable recurring jobs.
Use the same generated jobs for each model and each scheduling rule.
The checker reads answers as data only. It never runs generated code.
-/

open Lean Mettapedia.CognitiveArchitecture
open RecurringDecision

namespace Trial

structure Job where
  old : List String
  current : List String
  routes : List (String × List String)
  deriving Inhabited, Repr

def labels := ["A", "B", "C", "D", "E"]
def keys := ["p", "q", "r", "s", "t", "u", "v", "w"]

def join (xs : List String) : String := String.intercalate "," xs

/-- Stable across runs. Rotate the key names and the candidate labels.
Each pack contains five different winning positions. The changed versions and
repeated requirements vary across jobs. -/
def job (pack kind : Nat) : Job :=
  let names := keys.rotateLeft ((pack + 3 * kind) % 8)
  let name := fun i : Nat => names[i]! ++ toString (1 + (pack * 7 + kind * 3 + i) % 9)
  let versions := (List.range 8).map name
  let old := [name 0, name 1, name 2]
  let repaired := match kind with
    | 1 => [0,1,2]
    | 2 => [2,6]
    | 3 => [0]
    | _ => [7]
  let now := (List.range 8).map fun i =>
    if i ∈ repaired then names[i]! ++ toString (1 + (pack * 7 + kind * 3 + i + 1) % 9)
    else versions[i]!
  let routes : List (List Nat) := match kind with
    | 0 => [[0,3], [3,4], [1,5], [6,7], [2,4]]
    | 1 => [[1,2], [0,5], [3,4], [3,7], [1,6]]
    | 2 => [[4,1], [6,0], [2,5], [1,2], [4,7]]
    | 3 => [[4,1], [1,5], [6,2], [5,2], [0,5]]
    | _ => [[0,6], [3,0], [1,4], [6,5], [2,3]]
  let order := (List.range 5).map fun i =>
    labels[(i * (1 + (pack + kind) % 4) + 2 * pack + kind) % 5]!
  ⟨old.rotateLeft (pack % 3), now, order.zip (routes.map fun route => route.map (now[·]!))⟩

def jobs (pack : Nat) : List Job :=
  ((List.range 5).rotateLeft ((3 * pack + 1) % 5)).map (job pack)

/-- The fixture assumes a closed, exact list of prior failed versions.
The final decision means first eligible for a real check. -/
def gold (j : Job) : String :=
  let check := prerequisites (State := Unit)
    (fun _ (r : String × List String) => r.2)
    (fun _ k => some (!(j.old.contains k)))
  let available := j.routes.filter (keep check () j.old.toFinset)
  match within check () 1 available with
  | none => "?"
  | some (a,_) => a

def direct (j : Job) : String :=
  ((j.routes.find? fun r => r.2.all fun k => !(j.old.contains k)).map Prod.fst).getD "?"

def question (summary : Bool) (j : Job) : String :=
  let now := join (j.current.rotateLeft 5)
  let component := fun k : String => String.singleton k.front
  let live := (j.current.filter (j.old.contains ·)).map component
  let reason := if summary then
      " Still blocked: " ++ (if live.isEmpty then "none" else join live) ++ "."
    else ""
  let choices := j.routes.map fun r => r.1 ++ "(" ++ join (r.2.map component) ++ ")"
  "Failed versions: " ++ join j.old ++ ". Current: " ++ now ++ "." ++ reason ++
    " Priority: " ++ String.intercalate " " choices

def prompt (summary : Bool) (batch : List Job) : String :=
  let rows := batch.zipIdx.map fun (j,i) => toString (i+1) ++ ". " ++ question summary j
  "Choose the first eligible build route on each independent line. " ++
  "Each route lists two components. A component is blocked only if its current version " ++
  "is on that line's failed list. For example, p1 failing does not block p2. " ++
  "A route is eligible only if NEITHER component is blocked. " ++
  "Take the first unblocked route in the printed priority order, not alphabetical order. " ++
  "Return only " ++ toString batch.length ++ " uppercase letters A through E, one per line of input, " ++
  "in order, concatenated without spaces or explanations.\n" ++ String.intercalate "\n" rows

def decode (n : Nat) (text : String) : List String :=
  let clean := text.toList.filter fun c => !(c.isWhitespace || c == ',' || c == '"')
  let xs := clean.map (fun c => String.singleton c.toUpper)
  if xs.length == n && xs.all labels.contains then xs else []

/-! A repair trial with no list of options. A submission is five numbers.
Each fills one hole in a fixed C expression with nonnegative operands.
Use the finite specification to check all 128 inputs for each proposed
edit. Before timing, check that only one of the 100 constants works. -/

structure Repair where
  line : String
  current : Nat
  expected : Nat → Nat
  eval : Nat → Nat → Nat
  solution : Nat
  deriving Inhabited

def Repair.passes (r : Repair) (x : Nat) : Bool :=
  (List.range 128).all fun n => r.eval x n == r.expected n

def Repair.firstFailure (r : Repair) : Option Nat :=
  (List.range 128).find? fun n => r.eval r.current n != r.expected n

def Repair.diagnostic (r : Repair) : String :=
  match r.firstFailure with
  | none => "No failure."
  | some n => s!" At n={n} got {r.eval r.current n}, expected {r.expected n}."

def repairRotation (p : Nat) := (3*p+1)%5

def repairs (p : Nat) : List Repair :=
  let batch := 8 + (7*p+11) % 46
  let members := 12 + (13*p+27) % 75
  let capacity := 53 + (11*p+21) % 45
  let reserve := 3 + (17*p+7) % 31
  let first := 3 + (3*p+8) % 29
  let width := 5 + (13*p+11) % 55
  let last := first+width-1
  let workers := 4 + (3*p+1) % 7
  let slots := 3 + (5*p+3) % 7
  let tests : List Repair := [
    ⟨s!"(n + ?) / {batch}   // fewest batches of capacity {batch} for n items", batch,
     fun n => if n == 0 then 0 else (n-1)/batch+1, fun x n => (n+x)/batch, batch-1⟩,
    ⟨s!"n >= ?   // do n votes form a strict majority of {members} members", members/2,
     fun n => if 2*n > members then 1 else 0, fun x n => if n >= x then 1 else 0, members/2+1⟩,
    ⟨s!"n < ?   // can we take n slots out of {capacity} and leave at least {reserve} free", capacity,
     fun n => if n+reserve ≤ capacity then 1 else 0, fun x n => if n < x then 1 else 0, capacity-reserve+1⟩,
    ⟨s!"{first} + n % ?   // cycle through IDs {first} to {last} inclusive, starting at {first} when n=0",
     last-first, fun n => first + (n - (n/width)*width),
     fun x n => if x == 0 then 128 else first+n%x, width⟩,
    ⟨s!"min(n, ?)   // most of n jobs that can run now on {workers} free workers with {slots} slots each",
     workers, fun n => n - (n - workers*slots), fun x n => min n x, workers*slots⟩]
  tests.rotateLeft (repairRotation p)

def repairPrompt (summary : Bool) (batch : List Repair) : String :=
  let rows := batch.zipIdx.map fun (r,i) =>
    s!"{i+1}. {r.line}. Current constant {r.current}." ++ (if summary then r.diagnostic else "")
  "Repair each independent C expression by replacing ? with one decimal integer from 0 to 99. " ++
  "The current constant is wrong. The result must work for all integers n from 0 to 127. " ++
  "Integer division rounds down. Comparisons return 1 for true and 0 for false. " ++
  s!"Return only {batch.length} integers in order separated by commas. Omit explanations.\n" ++
  String.intercalate "\n" rows

def digits (n : Nat) : String := (if n < 10 then "0" else "") ++ toString n

def decodeRepairs (size : Nat) (text : String) : List String :=
  let tokens := (text.splitToList fun c => c.isWhitespace || c == ',').filter (· != "")
  let nums := (tokens.mapM String.toNat?).getD []
  if nums.length == size && nums.all (· < 100) then nums.map digits else []

def checkedRepairs (p : Nat) : IO (List Repair) := do
  let batch := repairs p
  for r in batch do
    unless (List.range 100).filter r.passes == [r.solution] && !r.passes r.current do
      throw <| IO.userError "the repair must be unique and change the current value"
  return batch

structure Packet where
  key : List String
  render : List Nat → String
  parse : Nat → String → List String
  accept : Nat → String → Bool
  missing : String

def prepare (pack : Nat) (summary fixes : Bool) : IO Packet := do
  if fixes then
    let js ← checkedRepairs pack
    return ⟨js.map fun r => digits r.solution,
      fun idx => repairPrompt summary (idx.map (js[·]!)), decodeRepairs,
      fun i answer => match answer.toNat? with
        | some x => x < 100 && js[i]!.passes x
        | none => false,
      "--"⟩
  let js := jobs pack
  let key := js.map gold
  unless key == js.map direct && !(key.contains "?") do
    throw <| IO.userError "the verifiers disagree"
  return ⟨key, fun idx => prompt summary (idx.map (js[·]!)), decode, fun i a => key[i]! == a, "-"⟩

def cases (pack : Nat) (summary fixes : Bool) : IO Unit := do
  let trial ← prepare pack summary fixes
  IO.println (trial.render (List.range trial.key.length))
  IO.println ("Expected " ++ join trial.key)

structure Request where
  port : Nat
  model : String
  timeout : Nat
  letters : Bool
  fixes : Bool
  maxTokens : Nat

structure Response where
  text : String
  input : Nat
  output : Nat
  deriving Inhabited, ToJson

def parseReply (raw : String) : Except String Response := do
  let data ← Json.parse raw
  let answer ← (← (← data.getObjVal? "choices").getArrVal? 0).getObjVal? "message"
  let usage ← data.getObjVal? "usage"
  return ⟨← answer.getObjValAs? String "content", ← usage.getObjValAs? Nat "prompt_tokens",
    ← usage.getObjValAs? Nat "completion_tokens"⟩

def ask (server : Request) (n seed : Nat) (content : String) : IO Response := do
  let body := Json.mkObj [("model", toJson server.model),
    ("messages", Json.arr #[Json.mkObj [("role", "user"), ("content", content)]]),
    ("temperature", toJson (0.6 : Float)), ("max_tokens", toJson server.maxTokens),
    ("seed", toJson seed), ("stream", toJson false), ("cache_prompt", toJson false)]
  let body := if server.letters then
      let grammar := if server.fixes then
          "root ::= " ++ String.intercalate " \",\" " (List.replicate n "[0-9] [0-9]?")
        else "root ::= " ++ String.intercalate " " (List.replicate n "[A-E]")
      body.setObjVal! "grammar" grammar
    else body
  let endpoint := s!"http://127.0.0.1:{server.port}/v1/chat/completions"
  let reply ← IO.Process.output {cmd := "curl", args := #["--disable","--noproxy","*",
    "--max-time",toString server.timeout,"--silent","--show-error","--fail",
    "-H","Content-Type: application/json","--data-binary","@-",endpoint]} body.compress
  if reply.exitCode != 0 then throw (IO.userError reply.stderr)
  IO.ofExcept (parseReply reply.stdout)

inductive Layout | solo | repeat | split | serial | share | chain deriving DecidableEq

def Layout.name : Layout → String
  | .solo => "solo"
  | .repeat => "five"
  | .split => "split"
  | .serial => "serial"
  | .share => "share"
  | .chain => "chain"

structure Row where
  slot : Nat
  response : Response
  choices : List String
  verified : List Bool
  finished : Nat
  deriving Inhabited, ToJson

/-- Re-check submitted numbers before passing evidence to another worker.
Only a worker's own proposal can supply an accepted value. Repeated
failures contribute a single observation per distinct number. -/
def feedback (pack : Nat) (prior : List Row) : String :=
  if prior.isEmpty then "" else
  let notes := (repairs pack).zipIdx.map fun (r,i) =>
    let tried := ((prior.map fun p => p.choices[i]!).filterMap String.toNat?).eraseDups
    let note := match tried.find? r.passes with
      | some good => s!"{good} passed every test."
      | none => if tried.isEmpty then "No usable answer yet." else
          String.intercalate " " (tried.map fun x =>
            s!"{x} failed." ++ ({ r with current := x } : Repair).diagnostic)
    s!"{i+1}. {note}"
  "\nTests of earlier proposals. Keep the passing numbers and repair the rest.\n" ++
    String.intercalate "\n" notes

/-- Only ticket-level choices can be combined. Mark unassigned jobs
as missing in the split run. Time through the comparison to the key. -/
def execute (server : Request) (pack : Nat) (batch : Packet)
    (start : Nat) (layout : Layout) (notes : String) (slot : Nat) : IO Row := do
  let items := List.range batch.key.length
  let subset := if layout == .split then [slot] else items
  let question := batch.render subset ++ notes
  let response ← ask server subset.length (1000 + pack*13 + slot) question
  let answers := batch.parse subset.length response.text
  let choices := items.map fun i =>
    if layout == .split then
      if i == slot then answers.headD batch.missing else batch.missing
    else answers[i]?.getD batch.missing
  let verified := items.map fun i => batch.accept i choices[i]!
  let stop ← IO.monoNanosNow
  return ⟨slot, response, choices, verified, stop-start⟩

def play (server : Request) (pack : Nat) (summary : Bool) (layout : Layout) : IO Unit := do
  let batch ← prepare pack summary server.fixes
  let key := batch.key
  let seats := if layout == .solo then 1 else 5
  let start ← IO.monoNanosNow
  let worker := execute server pack batch start layout
  let parallel := fun (slots : List Nat) (notes : String) => do
    let tasks ← slots.mapM fun i => IO.asTask (worker notes i) .dedicated
    let responses ← tasks.mapM fun task => IO.wait task
    responses.mapM fun resp => IO.ofExcept resp
  let rows ← match layout with
    | .serial => (List.range seats).mapM (worker "")
    | .chain => (List.range seats).foldlM (fun prior i => do
        let r ← worker (feedback pack prior) i
        return prior ++ [r]) []
    | .share => do
        let first ← worker "" 0
        let rest ← parallel (List.range seats).tail (feedback pack [first])
        pure (first :: rest)
    | _ => parallel (List.range seats) ""
  let elapsed := rows.foldl (fun t r => max t r.finished) 0
  let players := Finset.range rows.length
  let items := List.range key.length
  let ok := fun i j : Nat => rows[i]!.verified[j]!
  let time := fun i j : Nat => if ok i j then rows[i]!.finished else elapsed+1
  let count := fun (q : Nat) => (items.filter (VerifiedTeam.supporters players ok q)).length
  let allDone := VerifiedTeam.assembledAt players items.toFinset time elapsed 0
  let accepted := if allDone ≤ elapsed then some allDone else none
  let score := count 1
  let majority := if layout != .solo && layout != .split then some (count 3) else none
  let done ← IO.monoNanosNow
  let line := Json.mkObj [("model",server.model), ("pack",toJson pack), ("letters",toJson server.letters),
    ("fixes",toJson server.fixes), ("maxTokens",toJson server.maxTokens),
    ("summary",toJson summary), ("layout",layout.name), ("key",toJson key),
    ("verifiedItems",toJson score), ("majorityItems", toJson majority),
    ("coverageNs",toJson accepted), ("elapsedNs",toJson (done-start)),
    ("rows",toJson rows)]
  IO.println line.compress
  (← IO.getStdout).flush

def study (server : Request) (packs : Nat) (plan : String) (start : Nat) : IO Unit := do
  unless packs > 0 && server.port > 0 && server.port < 65536 && server.timeout > 0 do
    throw <| IO.userError "invalid number of packs, port or timeout"
  let arms ← match plan with
    | "all" => pure [Layout.solo, .repeat, .split]
    | "feedback" => do
      unless server.fixes do throw (IO.userError "feedback needs repairs or numbers")
      pure [Layout.solo, .repeat, .serial, .share, .chain]
    | "compare" => pure [Layout.solo, .repeat, .split, .serial]
    | "serial" => pure [Layout.serial]
    | "solo" => pure [Layout.solo]
    | "five" => pure [Layout.repeat]
    | "split" => pure [Layout.split]
    | _ => throw <| IO.userError "unknown layout"
  -- Warm-up uses no scored fixture.
  let _ ← ask server 1 1 (if server.fixes && server.letters then "Return 0." else "Return the letter A.")
  for p in [start:start+packs] do
    for hints in (if p%2 == 0 then [false,true] else [true,false]) do
      for layout in arms.rotateLeft ((p + (if hints then 1 else 0)) % arms.length) do
        play server p hints layout

/-- Exploratory control for boundary errors. Try a change by one in
either direction, then the input of the first failing test. -/
def Repair.localFix (r : Repair) : Bool :=
  let guesses := [r.current - 1, r.current + 1] ++ r.firstFailure.toList
  guesses.any fun x => x < 100 && r.passes x

/-- Rebuild the answer keys independently of the stored results. For
each job, count the submitted answers that survive each support threshold.
Missing replies have no vote. -/
def audit (file : String) : IO Unit := do
  let lines ← IO.FS.lines file
  unless lines.size > 1 && (lines[0]?.getD "").startsWith "model\tformat\t" do
    throw <| IO.userError "expected measurements.tsv"
  let mut seen : List ((Bool × Nat) × List String) := []
  let mut hits := 0
  let mut distinct := 0
  let mut majority := 0
  let mut simple := 0
  let mut edits := 0
  let mut supplemented := 0
  for i in [1:lines.size] do
    let fields := lines[i]!.splitOn "\t"
    let bad := IO.userError s!"bad measurement on line {i+1}"
    unless fields.length == 12 do throw bad
    let some p := fields[5]!.toNat? | throw bad
    let fixes := ["repairs", "numbers"].contains fields[1]!
    let size := if fixes then 2 else 1
    let key ← match seen.lookup (fixes,p) with
      | some stored => pure stored
      | none => do pure (← prepare p false fixes).key
    if !(seen.any (·.1 == (fixes,p))) then seen := ((fixes,p),key)::seen
    unless String.join key == fields[6]! do throw bad
    let votes := fields[7]!.splitOn ","
    unless votes.all (fun v => v.length == size*5) do throw bad
    let handy := if fixes then (repairs p).map Repair.localFix else []
    for j in [0:5] do
      let issued := votes.map fun v => ((v.drop (j*size)).take size).toString
      let answers := issued.filter (· != (if fixes then "--" else "-"))
      let report := fun a : Nat => answers[a]!
      let pool := VerifiedTeam.shortlist (Finset.range answers.length) report
      let allAnswers := pool 1
      unless allAnswers == answers.toFinset do throw bad
      distinct := distinct + allAnswers.card
      if key[j]! ∈ allAnswers then hits := hits + 1
      if key[j]! ∈ pool 3 then majority := majority + 1
      if fixes then
        edits := edits + 1
        if handy[j]! then simple := simple + 1
        if handy[j]! || key[j]! ∈ allAnswers then supplemented := supplemented + 1
  IO.println s!"{lines.size-1} batches, {seen.length} different packs, {distinct} distinct proposals"
  IO.println s!"Correct proposals on {hits} jobs, at least three correct on {majority} jobs."
  if edits > 0 then
    IO.println s!"Repairs including repeats: {simple}/{edits} local, {supplemented}/{edits} with proposals."

/-- A second test chosen on packs 0–19. The rule sees only a template
and the first failing input of the original program. -/
inductive Probe | prev | next | low | high deriving Inhabited, Repr

def Probe.atInput (rule : Probe) (f : Nat) : Nat :=
  match rule with
  | .prev => f - 1
  | .next => min 127 (f + 1)
  | .low => 0
  | .high => 127

def Repair.agrees (r : Repair) (n x : Nat) := r.eval x n == r.expected n

structure Sample where
  repair : Repair
  template : Nat
  failure : Nat
  replies : List Nat

/-- Only recorded constants go into the training set. The stored key
is checked for drift and never used to choose the next test. -/
def samples (file model : String) (start : Nat) : IO (Array Sample) := do
  let mut seen : Array Nat := #[]
  let mut jobs : Array Sample := #[]
  for line in (← IO.FS.lines file) do
    let row := line.splitOn "\t"
    unless row.take 5 == [model, "repairs", "2048", "off", "five"] do continue
    let some p := row[5]?.bind String.toNat? | throw (IO.userError "bad pack")
    unless row.length == 12 && start ≤ p && p < start+20 && !seen.contains p do
      throw (IO.userError s!"unexpected or duplicate pack {p}")
    seen := seen.push p
    let batch := repairs p
    let votes := row[7]!.splitOn ","
    unless String.join (batch.map fun r => digits r.solution) == row[6]! &&
        votes.length == 5 && votes.all (fun v => v == "----------" ||
          (v.length == 10 && v.toList.all Char.isDigit)) do
      throw (IO.userError s!"bad data in pack {p}")
    for (r, j) in batch.zipIdx do
      let some f := r.firstFailure | throw (IO.userError "no failing input")
      let xs := votes.filterMap fun v => ((v.drop (2*j)).take 2).toString.toNat?
      jobs := jobs.push ⟨r, (j + repairRotation p) % 5, f, xs⟩
  unless seen.size == 20 do throw (IO.userError s!"incomplete series for {model}")
  return jobs

/-- Number of input comparisons until the first passing proposal.
Do not charge simulated checks of unreached proposals. -/
def tryProbes (r : Repair) (ranked inputs : List Nat) : Option Nat × Nat := Id.run do
  let mut cost := 0
  for x in ranked do
    let firstMismatch := inputs.findIdx fun n => !r.agrees n x
    cost := cost + min inputs.length (firstMismatch + 1)
    if firstMismatch == inputs.length then return (some x, cost)
  return (none, cost)

/-- An incorrect proposal passing at two inputs rules out the second
input as a sufficient companion for the original failure. Return every
remaining option so that ambiguity is visible. -/
def learnProbes (jobs : Array Sample) : Array (List Probe) × Nat := Id.run do
  let choices : List Probe := [.prev, .next, .low, .high]
  let mut rules := Array.replicate 5 choices
  let mut cost := 0
  for ⟨r, k, f, xs⟩ in jobs do
    cost := cost + f + 1
    for x in xs.eraseDups do
      cost := cost + 1
      if r.agrees f x then
        let (passed, tests) := tryProbes r [x] (List.range 128)
        cost := cost + tests
        if passed.isNone then
          cost := cost + rules[k]!.length
          rules := rules.set! k (rules[k]!.filter fun a => !r.agrees (a.atInput f) x)
  return (rules, cost)

/-- Rank distinct proposals by count, retaining slot order within a tie.
Freeze the probes before checking transfer on the full candidate family. -/
def replayProbes (rules : Array Probe) (jobs : Array Sample) (start : Nat) : IO Unit := do
  let mut scores := Array.replicate 4 (0, 0, 0, 0)
  let mut discovery := 0
  let mut exposed := 0
  let mut falsePasses := 0
  for ⟨r, k, f, xs⟩ in jobs do
    let probe := rules[k]!.atInput f
    let paired := fun x => r.agrees f x && r.agrees probe x
    unless (List.range 100).all (fun x => paired x == r.passes x) do
      throw (IO.userError s!"failed transfer for {r.line}")
    let ranked := xs.eraseDups.mergeSort (fun a b => xs.count a >= xs.count b)
    discovery := discovery + f + 1
    let trace : List VerifiedTeam.Check :=
      ranked.map fun x => ⟨r.passes x, r.agrees f x⟩
    if trace.any (·.right) then
      let earlier := VerifiedTeam.Check.beforeFirst trace
      exposed := exposed + earlier.length
      falsePasses := falsePasses + earlier.countP (·.passed)
    let picks := (ranked.find? (fun x => xs.count x >= 3), 0) ::
      [[f], [f, probe], List.range 128].map (tryProbes r ranked)
    for ((choice, cost), i) in picks.zipIdx do
      let (yes, no, left, tests) := scores[i]!
      let total := tests + cost
      scores := scores.set! i (match choice with
        | none => (yes, no, left+1, total)
        | some x => if r.passes x then (yes+1, no, left, total) else (yes, no+1, left, total))
  IO.println s!"Packs {start}–{start+19}   correct   wrong   unanswered   input checks"
  for (label, y, n, u, work) in ["majority", "first failure", "two probes", "all inputs"].zip scores.toList do
    IO.println s!"{label}\t{y}\t{n}\t{u}\t{work}"
  IO.println s!"Finding the original failures separately took {discovery} checks."
  IO.println s!"Before the first good edit, {falsePasses} of {exposed} wrong edits passed the first test."

def compareProbes (first second : String) : IO Unit := do
  let (choices, trainingCost) := learnProbes (← samples first "qwen2.5-3b" 0)
  unless choices.all (fun xs => xs.length == 1) do
    throw (IO.userError s!"no unique rule per template: {repr choices}")
  let rules := choices.map List.head!
  IO.println s!"Second probes from 3B in template order {repr rules}"
  IO.println s!"Learning these rules including failure discovery took {trainingCost} input comparisons."
  let early ← samples first "qwen2.5-7b" 0
  IO.println s!"Options left using 7B alone {repr ((learnProbes early).1.map List.length)}"
  replayProbes rules early 0
  replayProbes rules (← samples second "qwen2.5-7b" 20) 20

end Trial

def main (args : List String) : IO Unit := do
  match args with
  | ["probes",first,second] => Trial.compareProbes first second
  | ["audit",file] => Trial.audit file
  | [what,p] =>
    unless what == "show" || what == "repairs" do throw (IO.userError "use show or repairs")
    let some n := p.toNat? | throw (IO.userError "expected pack number")
    Trial.cases n false (what == "repairs")
    Trial.cases n true (what == "repairs")
  | port :: model :: packs :: plan :: timeout :: format :: tokens :: extra =>
    let some start := (extra.headD "0").toNat? | throw (IO.userError "expected starting pack")
    unless extra.length ≤ 1 do throw (IO.userError "too many arguments")
    let some p := port.toNat? | throw (IO.userError "expected port")
    let some n := packs.toNat? | throw (IO.userError "expected number of packs")
    let some t := timeout.toNat? | throw (IO.userError "expected timeout")
    unless ["plain","letters","repairs","numbers"].contains format do
      throw (IO.userError "use plain, letters, repairs or numbers")
    let some cap := tokens.toNat? | throw (IO.userError "expected max tokens")
    unless cap > 0 do throw (IO.userError "max tokens must be positive")
    let constrained := format == "letters" || format == "numbers"
    let fixes := format == "repairs" || format == "numbers"
    Trial.study ⟨p,model,t,constrained,fixes,cap⟩ n plan start
  | _ => throw <| IO.userError "probes FIRST SECOND | audit FILE | (show|repairs) PACK | PORT MODEL PACKS all|compare|feedback|solo|five|split|serial TIMEOUT_SECONDS plain|letters|repairs|numbers MAX_TOKENS [START]"
