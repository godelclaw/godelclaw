; What the workflow plug-in does with a workflow's file, where a file is imported into a space
; once and a function belongs to its space: its atoms as they are now, with its functions
; callable here until it is unloaded.
(= (workflow.load $path)
   (let* (($fresh (new-space)) ($_ (import! $fresh $path)) ($_ (collapse (let $atom (get-atoms $fresh) (add-atom &workflow_skills $atom)))))
     (size-atom (collapse (match &workflow_skills (= $head $body) (add-atom &self (= $head $body)))))))
(= (workflow.unload) (size-atom (collapse (match &workflow_skills (= $head $body) (remove-atom &self (= $head $body))))))
