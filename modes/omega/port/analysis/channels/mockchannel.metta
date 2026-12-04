; Port status of channels/mockchannel.py (modes/omega/port/src/mockchannel.metta), whose client of
; Autotests/mock/rpc.py is modes/omega/port/src/mockrpc.metta.

(OmegaPoint "channels/mockchannel.py" "send_message" requests-both-ways
  "The test and the agent ask each other over one connection, each request with its own number, so a message that arrives while an answer is awaited is handled at once."
  (Test "tests/unit/omega_port_mock.metta" a-request-inside-a-request))

(PortStatus "channels/mockchannel.py" "getLastMessage" (Ported "mockchannel.getLastMessage"))
(PortStatus "channels/mockchannel.py" "start_mock" (Ported "mockchannel.start_mock"))
(PortStatus "channels/mockchannel.py" "stop_mock" (Ported "mockchannel.stop_mock"))
(PortStatus "channels/mockchannel.py" "send_message" (Ported "mockchannel.send_message"))
(PortStatus "channels/mockchannel.py" "MockChannel.__init__" (Dropped "it only calls the class above it"))
(PortStatus "channels/mockchannel.py" "MockChannel.start" (Ported "mockchannel.MockChannel.start"))
(PortStatus "channels/mockchannel.py" "MockChannel.stop" (Ported "mockchannel.MockChannel.stop"))
(PortStatus "channels/mockchannel.py" "MockChannel.receive" (Ported "mockchannel.MockChannel.receive"))
(PortStatus "channels/mockchannel.py" "MockChannel.send" (Ported "mockchannel.MockChannel.send"))
(PortStatus "channels/mockchannel.py" "loadOmegaPlugin" (Ported "mockchannel.loadOmegaPlugin"))
