; Port of upstream Omega's channels/delivery_queue.py (88c84bee21): an ordered
; outbox whose head stays until it is delivered.
!(import! &self (library list))
!(import! &self py.metta)
!(import! &self pyclass.metta)

(= (delivery_queue.PendingMessages)
   (let* (($self (py.new! "PendingMessages")) ($_ (py.set! $self _items ())) ($_ (py.set! $self _flushing False))) $self))
(= (delivery_queue.put $self $message) (delivery_queue.extend $self ($message)))
(= (delivery_queue.extend $self $messages) (py.set! $self _items (list:append (py.attr $self _items) $messages)))
(= (delivery_queue.clear $self) (py.set! $self _items ()))
(= (delivery_queue.len $self) (size-atom (py.attr $self _items)))

; Deliver the messages in order while READY answers true (None is always ready);
; a failure keeps the head, a partial delivery what remains of it.  One flush at a
; time: one that finds another running does nothing.  A delivery that clears the
; queue and adds to it loses the first message it adds, as in Python.
(= (delivery_queue.flush $self $deliver $ready)
   (if (py.attr $self _flushing) None
     (let* (($_ (py.set! $self _flushing True))
            ($outcome (delivery_queue.drain $self $deliver $ready))
            ($_ (py.set! $self _flushing False)))
       $outcome)))
(= (delivery_queue.drain $self $deliver $ready)
   (if (if (== $ready None) True ($ready))
       (let $items (py.attr $self _items)
         (if (== $items ()) None
           (let* (($sent ($deliver (car-atom $items)))
                  ($_ (delivery_queue.delivered $self $sent (py.attr $self _items))))
             (if (py.raised? $sent) $sent (delivery_queue.drain $self $deliver $ready)))))
       None))
; What a delivery leaves: the rest, or a partial delivery's remainder first.
(= (delivery_queue.delivered $self $sent $items)
   (if (== $items ()) None
     (if (py.raised? $sent)
         (if (== (py.exc-class $sent) "PartialDeliveryError")
             (py.set! $self _items (cons-atom (delivery_queue.remaining $sent) (cdr-atom $items)))
             None)
         (py.set! $self _items (cdr-atom $items)))))
; PartialDeliveryError(remaining): an exception with its attribute.
(= (delivery_queue.partial $remaining)
   (Error (PyExc "PartialDeliveryError" "Partial delivery; retaining unsent text") (PyAttributes (remaining $remaining))))
(= (delivery_queue.remaining (Error (PyExc $class $message) (PyAttributes (remaining $text)))) $text)
