module

public import Mettapedia.Protocols.Nostr.Paging

/-!
# Incremental relay refresh without losing delayed mail

`Paging` proves completeness of the backward `until` walk. This module adds the
smallest model of an incremental refresh: every page in one run has the same
optional `since` cutoff, while `none` means a full backward read.

The examples show why a ten-minute cutoff is not enough, why a day-scale
overlap admits the delayed event, and why periodic full refresh remains the
recovery boundary for still older sender clocks. A failed local write leaves
the read cursor unchanged; a later success advances it and survives restart.
-/

@[expose] public section

set_option autoImplicit false

namespace Mettapedia.Protocols.Nostr.Incremental

open Mettapedia.Protocols.Nostr.Paging

/-- Events admitted by an optional sender-time cutoff. `none` means full read. -/
def sinceWindow (store : List Ev) (cutoff : Option Nat) : List Ev :=
  store.filter fun e => cutoff.all (e.1 ≥ ·)

/-- One page of the same bounded run. `until` remains the backward-page bound. -/
def incrementalPage (cap : Nat) (store : List Ev) (cutoff : Option Nat) (u : Option Nat) : List Ev :=
  page cap (sinceWindow store cutoff) u

/-- Full refresh is the original unbounded page walk. -/
theorem full_page_eq (cap : Nat) (store : List Ev) (u : Option Nat) :
    incrementalPage cap store none u = page cap store u := by
  simp [incrementalPage, sinceWindow]

/-- Every page in a bounded run preserves its cutoff, not only the first page. -/
theorem incrementalPage_preserves_cutoff {cap : Nat} {store : List Ev}
    {cutoff u : Option Nat} {e : Ev} (h : e ∈ incrementalPage cap store cutoff u) :
    cutoff.all (e.1 ≥ ·) = true := by
  have hw : e ∈ window (sinceWindow store cutoff) u := mem_page h
  have hs : e ∈ sinceWindow store cutoff := (List.mem_filter.mp hw).1
  exact (List.mem_filter.mp hs).2

/-- The concrete delayed event used by the native tests: newer mail at second
99999 and a delayed sender timestamp 1200 seconds older. -/
def delayedStore : List Ev := [(99999, 1), (99999, 2), (99999, 3), (98799, 4)]

/-- A ten-minute cutoff misses the twenty-minute-old delayed event. -/
theorem short_cutoff_misses_delayed :
    (98799, 4) ∉ sinceWindow delayedStore (some 99399) := by decide

/-- A day-scale overlap admits the same event. -/
theorem day_overlap_admits_delayed :
    (98799, 4) ∈ sinceWindow delayedStore (some 13599) := by decide

/-- The existing complete backward walk also reaches that delayed event. -/
theorem full_refresh_recovers_delayed :
    ∀ e ∈ delayedStore, e ∈ walk 3 delayedStore (maxTime delayedStore + 2) none [] := by
  apply walk_complete (by decide) (by decide) ?_
  intro t
  by_cases h1 : 99999 = t <;> by_cases h2 : 98799 = t <;>
    simp [atSecond, delayedStore, h1, h2] <;> omega

/-- A read cursor: sender-time position and the IDs already delivered. -/
structure Cursor where
  position : Nat
  delivered : List Nat
  deriving DecidableEq

/-- A local delivery attempt updates state only after it succeeds. -/
def recordDelivery (c : Cursor) (e : Ev) (success : Bool) : Cursor :=
  if success then { position := max c.position e.1, delivered := e.2 :: c.delivered } else c

/-- A failed write holds the cursor, including its delivered set. -/
theorem failed_write_preserves_cursor (c : Cursor) (e : Ev) :
    recordDelivery c e false = c := by simp [recordDelivery]

/-- A later success advances the cursor and records exactly one new ID. -/
theorem successful_write_advances (c : Cursor) (e : Ev) :
    (recordDelivery c e true).position = max c.position e.1 ∧
    (recordDelivery c e true).delivered = e.2 :: c.delivered := by
  simp [recordDelivery]

/-- Restarting from the durable cursor does not itself deliver or skip mail. -/
theorem restart_preserves_cursor (c : Cursor) : id c = c := rfl

/-- After a failed write and restart, the same later success has the same effect. -/
theorem failed_then_restart_success (c : Cursor) (e : Ev) :
    recordDelivery (recordDelivery c e false) e true = recordDelivery c e true := by
  simp [recordDelivery]

/-- A refresh policy: the saved full-read time is monotonic milliseconds, while
sender-time overlap and positions are seconds. This models the scheduling
predicate only; the native tests must demonstrate that a live link acts on it. -/
structure RefreshPolicy where
  overlapSeconds : Nat
  fullEveryMs : Nat
  lastFullMs : Option Nat

/-- Startup and elapsed intervals require a full backward read. -/
def fullDue (p : RefreshPolicy) (nowMs : Nat) : Bool :=
  p.lastFullMs.all (fun timestamp => nowMs ≥ timestamp + p.fullEveryMs)

/-- The cutoff used by an incremental run; full refresh has no cutoff. -/
def refreshCutoff (p : RefreshPolicy) (nowMs position : Nat) : Option Nat :=
  if fullDue p nowMs then none else some (max 0 (position - p.overlapSeconds))

/-- No previous full read means the first read is full. -/
theorem initial_full_due (p : RefreshPolicy) (nowMs : Nat) :
    fullDue { p with lastFullMs := none } nowMs = true := by
  simp [fullDue]

/-- An expired full-read interval selects no cutoff. -/
theorem due_selects_full (p : RefreshPolicy) (nowMs position : Nat)
    (h : fullDue p nowMs = true) : refreshCutoff p nowMs position = none := by
  simp [refreshCutoff, h]

/-- While the interval is fresh, the same position/overlap bounds the run. -/
theorem fresh_selects_overlap (p : RefreshPolicy) (nowMs position : Nat)
    (h : fullDue p nowMs = false) :
    refreshCutoff p nowMs position = some (max 0 (position - p.overlapSeconds)) := by
  simp [refreshCutoff, h]

/-- Completion of a walk is distinct from exhaustion or an abnormal page. -/
inductive WalkResult where
  | complete
  | incomplete
deriving DecidableEq

/-- Only actual completion marks a full read; abnormality leaves it due. -/
def markFull (previous : Option Nat) (result : WalkResult) (nowMs : Nat) : Option Nat :=
  if result == .complete then some nowMs else previous

/-- An abnormal walk cannot create a full-read timestamp. -/
theorem incomplete_preserves_previous (previous : Option Nat) (nowMs : Nat) :
    markFull previous .incomplete nowMs = previous := by
  simp [markFull]

/-- Completion records exactly the completion time. -/
theorem complete_records_now (previous : Option Nat) (nowMs : Nat) :
    markFull previous .complete nowMs = some nowMs := by
  simp [markFull]

end Mettapedia.Protocols.Nostr.Incremental
