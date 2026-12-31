"""Install the pinned Iter I/O and tools in a new working directory."""

import argparse
import hashlib
import json
from pathlib import Path
import subprocess


HERE = Path(__file__).resolve().parent
MANIFEST = json.loads((HERE.parents[1] / "modes/iter/upstream-manifest.json").read_text())
PIN = MANIFEST["commit"]
DIGESTS = {item["path"]: item["sha256"] for item in MANIFEST["files"]}


def source(repo, path):
    data = subprocess.check_output(["git", "-C", repo, "show", f"{PIN}:{path}"])
    if hashlib.sha256(data).hexdigest() != DIGESTS[path]:
        raise ValueError(f"{path} differs from the Iter manifest")
    return data


def startup(program):
    # The upstream terminal header is followed by the only top-level loop.
    prefix, loop, _ = program.partition(b"\nwhile True:\n")
    if not loop or not prefix.splitlines()[-1].startswith(b"tui.header("):
        raise ValueError("the Iter entry point has changed")
    return prefix + b"\n"


def install(repo, dest, *, fixture=False):
    files = {"utils.py", "tui.py", "LICENSE", "tools/nop.py"}
    if not fixture:
        files.update({"prompt.txt", "reprogramming.txt"})
        files.update(p for p in DIGESTS if p.startswith(("channels/", "tools/", "transformations/")))
    content = {p: source(repo, p) for p in sorted(files)}
    program = source(repo, "iter.py")
    content["iter_io.py"] = startup(program)
    if fixture:
        content["iter.py"] = program
    dest.mkdir()
    for path, data in content.items():
        target = dest / path
        target.parent.mkdir(exist_ok=True)
        target.write_bytes(data)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("upstream", type=Path, help=f"patham9/iter repository containing {PIN[:10]}")
    parser.add_argument("directory", type=Path, help="new directory for this agent")
    args = parser.parse_args()
    install(args.upstream, args.directory)
