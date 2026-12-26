module

public import Mettapedia.Protocols.Nostr.Paging
import all Mathlib.Data.List.Sort

/-!
# An exclusive identifier cursor at an inclusive second

Fix one visible snapshot after recipient, kind and optional lower time bound
have been applied. Events are pairs of timestamp and ID. IDs stand for ranks
in the relay's ascending fixed-width hexadecimal order. The order of the
timestamp is descending. The relay takes a positive number of rows from the
front of each remaining suffix. The client sends the last pair back to the
same snapshot. No bound on how many events share a second is required.

This models history enumeration on a cooperating peer. It does not model
live messages interleaved with the read, network loss or the fallback on a
time-only peer.
-/

@[expose] public section
set_option autoImplicit false

namespace Mettapedia.Protocols.Nostr.Cursor
open Mettapedia.Protocols.Nostr.Paging

def before (a b : Ev) : Prop :=
  b.1 < a.1 ∨ (b.1 = a.1 ∧ a.2 < b.2)

instance : DecidableRel before := fun a b => by unfold before; infer_instance

def remaining (store : List Ev) : Option Ev → List Ev
  | none => store
  | some last => store.filter (fun e => decide (before last e))

def readPages (store : List Ev) (cap : Nat) : Nat → Option Ev → List Ev
  | 0, _ => []
  | n+1, cursor =>
    let rows := (remaining store cursor).take cap
    match rows.getLast? with
    | none => []
    | some last => rows ++ readPages store cap n (some last)

theorem exact_suffix {left right : List Ev} {x : Ev}
    (ordered : (left ++ x :: right).Pairwise before) :
    remaining (left ++ x :: right) (some x) = right := by
  obtain ⟨_, hx, hpre⟩ := List.pairwise_append.mp ordered
  have pre : left.filter (fun e => decide (before x e)) = [] := by
    apply List.filter_eq_nil_iff.mpr
    intro e he
    have h := hpre e he x (by simp)
    rw [decide_eq_true_eq]
    unfold before at *
    omega
  have post : right.filter (fun e => decide (before x e)) = right :=
    List.filter_eq_self.mpr fun e he =>
      decide_eq_true ((List.pairwise_cons.mp hx).1 e he)
  simp [remaining, pre, post, show ¬before x x by simp [before]]

theorem read_suffix (store : List Ev) (ordered : store.Pairwise before)
    (cap : Nat) (positive : 0 < cap) (fuel : Nat)
    (prefixRows todo : List Ev) (cursor : Option Ev)
    (parts : store = prefixRows ++ todo) (visible : remaining store cursor = todo)
    (enough : todo.length ≤ fuel) :
    readPages store cap fuel cursor = todo := by
  induction fuel generalizing prefixRows todo cursor with
  | zero =>
    have : todo = [] := List.eq_nil_of_length_eq_zero (by omega)
    simp [readPages, this]
  | succ n ih =>
    rw [readPages, visible]
    cases h : (todo.take cap).getLast? with
    | none =>
      have short := List.getLast?_eq_none_iff.mp h
      have size := congrArg List.length short
      rw [List.length_take, List.length_nil] at size
      have : todo = [] := List.eq_nil_of_length_eq_zero (by omega)
      simp [this]
    | some last =>
      obtain ⟨first, consumed⟩ := List.getLast?_eq_some_iff.mp h
      have more : store = (prefixRows ++ first) ++ last :: todo.drop cap := by
        calc
          store = prefixRows ++ (todo.take cap ++ todo.drop cap) := by
            rw [List.take_append_drop, parts]
          _ = _ := by simp [consumed, List.append_assoc]
      have suffix : remaining store (some last) = todo.drop cap := by
        rw [more] at ordered ⊢
        exact exact_suffix ordered
      have split : store = (prefixRows ++ first ++ [last]) ++ todo.drop cap := by
        simp [more, List.append_assoc]
      have small : (todo.drop cap).length ≤ n := by rw [List.length_drop]; omega
      exact (congrArg (fun tail => todo.take cap ++ tail)
        (ih _ _ _ split suffix small)).trans (List.take_append_drop cap todo)

/-- Every distinct visible event is returned exactly once, in relay order,
including a bucket of more than a page of events at one second. -/
theorem read_all (visible : List Ev) (unique : visible.Nodup)
    (cap : Nat) (positive : 0 < cap) :
    let ordered := visible.insertionSort NewerFirst
    readPages ordered cap visible.length none = ordered := by
  let sorted := visible.insertionSort NewerFirst
  have pair : sorted.Pairwise NewerFirst := List.pairwise_insertionSort _ _
  have nd : sorted.Nodup := (List.perm_insertionSort NewerFirst visible).nodup_iff.mpr unique
  have strict : sorted.Pairwise before := by
    apply (pair.and (List.nodup_iff_pairwise_ne.mp nd)).imp
    rintro ⟨t,i⟩ ⟨u,j⟩ ⟨order, different⟩
    simp [before, NewerFirst] at *
    omega
  exact read_suffix sorted strict cap positive visible.length [] sorted none rfl rfl
    (by simp [sorted])

end Mettapedia.Protocols.Nostr.Cursor
