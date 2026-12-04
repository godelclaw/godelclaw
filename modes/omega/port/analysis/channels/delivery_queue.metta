; Port status of channels/delivery_queue.py (modes/omega/port/src/delivery_queue.metta).

(OmegaPoint "channels/delivery_queue.py" "PendingMessages.flush" ordered-delivery
  "Messages are delivered in order while the queue is ready; a failure keeps its message at the head and raises, a partial delivery leaves the unsent remainder there.  A flush that finds another running does nothing, and a delivery may put or clear messages."
  (Test "tests/unit/omega_port_small.metta" queue-scripts-match-upstream))
(PortStatus "channels/delivery_queue.py" "PartialDeliveryError.__init__" (Ported "delivery_queue.partial"))
(PortStatus "channels/delivery_queue.py" "PendingMessages.__init__" (Ported "delivery_queue.PendingMessages"))
(PortStatus "channels/delivery_queue.py" "PendingMessages.put" (Ported "delivery_queue.put"))
(PortStatus "channels/delivery_queue.py" "PendingMessages.extend" (Ported "delivery_queue.extend"))
(PortStatus "channels/delivery_queue.py" "PendingMessages.flush" (Ported "delivery_queue.flush"))
(PortStatus "channels/delivery_queue.py" "PendingMessages.clear" (Ported "delivery_queue.clear"))
(PortStatus "channels/delivery_queue.py" "PendingMessages.__len__" (Ported "delivery_queue.len"))
