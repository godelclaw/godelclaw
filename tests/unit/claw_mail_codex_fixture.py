"""Stands in for Codex and its shared app server: one conversation, in one of TEST_STATES
for each connection.  Writes what it is told to the file `seen`."""
import json
import os
import socket
import struct
import sys
import time


def saw(text):
    with open("seen", "a") as f:
        f.write(text + "\n")


saw("codex " + " ".join(f"[{word}]" for word in sys.argv[1:]))
if "CODEX_HOME" not in os.environ:
    sys.exit(5)
folder = os.path.join(os.environ["CODEX_HOME"], "app-server-control")
os.makedirs(folder)
server = socket.socket(socket.AF_UNIX)
server.bind(os.path.join(folder, "app-server-control.sock"))
server.listen()
server.settimeout(20)
for state in os.environ["TEST_STATES"].split():
    client, _ = server.accept()
    client.settimeout(20)
    stream = client.makefile("rb")

    def send(message):
        data = json.dumps(message).encode()
        client.sendall(struct.pack("!BBH", 0x81, 126, len(data)) + data)

    while stream.readline().strip():
        pass
    client.sendall(b"HTTP/1.1 101 Switching Protocols\r\n\r\n")
    while head := stream.read(2):
        size = head[1] & 127
        if size == 126:
            (size,) = struct.unpack("!H", stream.read(2))
        assert stream.read(4) == b"\0\0\0\0"
        message = json.loads(stream.read(size))
        params = message.get("params") or {}
        if message["method"] == "thread/inject_items":
            text = params["items"][0]["content"][0]["text"]
            saw("letter: " + " / ".join(text.splitlines()[-3:]))
        if message["method"] == "turn/start":
            if state == "refuse":
                saw("turn refused")
                send({"id": message["id"], "error": {"message": "start refused"}})
                continue
            saw(f"turn with input {params['input']}")
        if "id" in message:
            status = "idle" if state == "refuse" else state
            send({"id": message["id"], "result": {"thread": {"status": {"type": status}}}})
        if message["method"] == "thread/read" and state == "active":
            time.sleep(0.5)
            saw("its turn ends")
            send({"method": "thread/status/changed",
                  "params": {"threadId": params["threadId"], "status": {"type": "idle"}}})
