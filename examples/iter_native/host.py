"""Handle operations yielded by Session.module with the I/O functions of Iter."""

from contextlib import closing
import json
import os
from pathlib import Path
import subprocess
import sys
import time


HERE = Path(__file__).resolve().parent
ENGINE = HERE / "build" / "iter-effects"
WORDS = json.loads((HERE.parents[1] / "modes/iter/phrases.json").read_text(encoding="utf-8"))


def priced_part(part, cap):
    if not isinstance(part, dict) or part.get("type") != "image_url":
        return part
    image = part.get("image_url")
    url = image.get("url") if isinstance(image, dict) else image
    if not isinstance(url, str):
        return part
    comma = url.find(",")
    if comma < 0:
        return part
    header = url[:comma].lower()
    if not (header.startswith("data:image/") and header.endswith(";base64")):
        return part
    priced = url[:comma + 1 + cap]
    return {**part, "image_url": {**image, "url": priced} if isinstance(image, dict) else priced}


def charge(message, cap):
    if cap >= 0 and isinstance(message.get("content"), list):
        message = {**message, "content": [priced_part(p, cap) for p in message["content"]]}
    return len(json.dumps(message, ensure_ascii=False))


def clean_history(io):
    current_bucket = len(io.experience) // io.cleanup_interval
    if current_bucket > io.cleanup_bucket:
        for i, old_message in enumerate(io.experience):
            if i < len(io.experience) - io.RETURN_VALUE_PRESERVE_MESSAGES:
                if old_message.get("role") == "tool" and len(old_message.get("content", "")) > io.RETURN_VALUE_PRESERVE:
                    old_message["content"] = old_message.get("content", "")[:io.RETURN_VALUE_PRESERVE] + " [TRUNCATED]"
                for key in ("reasoning", "reasoning_details", "reasoning_content"):
                    old_message.pop(key, None)
            if i < len(io.experience) - io.IMAGE_PRESERVE_MESSAGES and old_message.get("role") == "user":
                content = old_message.get("content")
                if isinstance(content, list):
                    old_message["content"] = [
                        {"type": "text", "text": "[IMAGE TRUNCATED]"}
                        if isinstance(part, dict) and part.get("type") == "image_url" else part
                        for part in content
                    ]
        io.cleanup_bucket = current_bucket
    if len(io.experience) >= io.MAX_EXPERIENCE_SIZE:
        io.experience = io.experience[-io.RETAIN_EXPERIENCE_SIZE:]
        io.cleanup_bucket = len(io.experience) // io.cleanup_interval
    try:
        cap = int(os.getenv("ITER_IMAGE_PAYLOAD_CHARS", "-1"))
    except ValueError:
        cap = -1
    sizes = [charge(message, cap) for message in io.experience]
    total, drop = sum(sizes), 0
    while total > io.MAX_EXPERIENCE_CHARS and drop < len(io.experience) - 1:  # kick out oldest messages beyond the character budget
        total, drop = total - sizes[drop], drop + 1
    io.experience = io.experience[drop:]
    while io.experience and io.experience[0].get("role") == "tool":
        io.experience = io.experience[1:]


def fields(plan, end):
    """Walk a constructor list emitted by Transform."""
    while plan != end:
        if not isinstance(plan, list) or len(plan) != 3:
            raise ProtocolError(f"invalid {end} list")
        kind, key, plan = plan
        yield kind, key


def render(plan, values):
    rows = []
    for kind, key in fields(plan, "EndRows"):
        value = values[key]
        if kind == "Splice":
            rows.extend(value)
        elif kind in ("AsUser", "AsSystem"):
            if value:
                rows.append(dict(role=kind[2:].lower(), content=value))
        else:
            raise ProtocolError(f"unknown row {kind}")
    return rows


def begin(io, notes):
    stamp = "Step " + io.get_current_time() + ": "
    errors = "\n".join(dict.fromkeys(io.channel_errors))
    if errors:
        io.tui.error("CHANNEL !", errors)
        io.channel_errors.clear()
    if any(key == "NextTask" for _, key in fields(notes, "EndRows")):
        io.tui.status("Autonomous task selection")
    return render(notes, {"ChannelErrors": errors, **{
        key: stamp + WORDS[key] for key in ("NextTask", "Autonomous", "CurrentTask")
    }})


def advice(io, key, message):
    io.tui.retry({"Concise": "Output token limit reached without a tool call",
                  "NoCall": "No tool call returned; requesting one"}[key])
    return WORDS[key].format(repr(message.content))


class Request:
    """One capture per attempt. Model text, filenames and payloads stay here."""

    def __init__(self, io, base, hint=""):
        self.io = io
        self.inops, omitted, errors = io.load_tools()
        self.tools = io.native_tools(self.inops)
        self.descriptions, self.paths, skipped = io.load_transformation_descriptions()
        self.pending = iter(self.paths)
        self.errors = []
        # Read the same files as upstream load_memory. The module chooses
        # whether this attempt uses the contents or just the names.
        root = Path("memory")
        self.memory = [(p, p.read_text(encoding="utf-8", errors="replace").strip())
                       for p in sorted(root.rglob("*")) if p.is_file()
                       and not any(s.startswith("_") for s in p.relative_to(root).parts)]
        self.over = sum(len(text) for _, text in self.memory) - io.MAX_MEMORY_CHARS
        if errors:
            io.tui.error("TOOL !", errors)
        if omitted > 0:
            io.tui.warning("WARN", f"{omitted} tools excluded (MAX_TOOLS={io.MAX_TOOLS})")
        if skipped > 0:
            io.tui.warning("XFORM !", f"{skipped} transformations excluded (MAX_CONTEXT_TRANSFORMATIONS={io.MAX_CONTEXT_TRANSFORMATIONS})")
        if self.over > 0:
            io.tui.warning("MEMORY !", f"Capacity exceeded by {self.over} characters")
        self.notices = dict(Base=base, Hint=hint, ToolErrors=errors, SkillLimit="",
                            ToolLimit=WORDS["ToolLimit"].format(omitted) if omitted > 0 else "",
                            TransformLimit=WORDS["TransformLimit"].format(skipped) if skipped > 0 else "",
                            MemoryLimit=WORDS["MemoryLimit"].format(self.over))

    def observations(self):
        n = len(self.paths)
        edits = '("Plugin" ' * n + '("NoEdits")' + ')' * n
        return f"{bit(self.over > 0)} {edits}"

    def section(self, key):
        if key in ("Project", "Skills"):
            return ""  # GödelClaw extensions
        if key == "PromptFile":
            return WORDS[key].format(Path("prompt.txt").read_text(encoding="utf-8", errors="replace").strip())
        if key == "Channels":
            return WORDS[key].format(self.io.load_channel_names())
        if key == "Descriptions":
            return WORDS[key].format(self.descriptions)
        if key == "Contents":
            return "\n\n" + WORDS[key].format(-self.over) + "\n\n".join(f"{p}:\n{s}" for p, s in self.memory)
        if key == "Names":
            return "\n\n" + WORDS[key] + "\n".join(str(p) for p, _ in self.memory)
        raise ProtocolError(f"unknown section {key}")

    def assemble(self, sections, notes, before, after):
        header = "".join(self.section(key) for _, key in fields(sections, "EndSections"))
        self.messages = render(before, dict(Header=header, History=self.io.experience,
                                            Temporary=render(notes, self.notices)))
        self.after = after

    def transform(self):
        path = next(self.pending, None)
        if path is None:
            raise ProtocolError("controller requested an extra transformation")
        # A child process gets a copy. Nothing is installed until Disposition.
        try:
            result = self.io.invoke_dynamic(path, "transform", self.messages, self.tools)
            if not result["ok"]:
                raise RuntimeError(result["error"])
            messages, tools = result["result"]
            self.candidate = (messages, tools, "")
            return bit(True)
        except Exception as error:
            notice = f"[RUNTIME ERROR in {path}: {type(error).__name__}: {error}. Repair {path} if needed.]"
            self.candidate = (None, None, notice)
            return bit(False)

    def disposition(self, choice):
        messages, tools, error = self.candidate
        if choice == "Install" and not error:
            self.messages, self.tools = messages, tools
        elif choice == "Keep":
            if error:
                self.errors.append(error)
        else:
            raise ProtocolError(f"invalid disposition {choice}")
        self.candidate = None

    def finish(self):
        if next(self.pending, None) is not None:
            raise ProtocolError("controller skipped a transformation")
        errors = "\n".join(self.errors)
        if errors:
            self.io.tui.error("XFORM !", errors)
        return render(self.after, dict(Routing="", Edited=self.messages, EditErrors=errors))


def ask(io, request):
    request_messages = request.finish()
    request_tools = request.tools
    io.tui.llm_start()
    started = time.monotonic()
    response, used_model = io.utils.chat_completion(io.client, messages=request_messages, tools=request_tools)
    if used_model != io.utils.MODEL:
        io.tui.warning("BACKUP !", f"{io.utils.MODEL} refused; used LLM_BACKUP_MODEL {used_model}")
    io.tui.llm_complete(time.monotonic() - started, response)
    message = response.choices[0].message
    if message.content:
        message.content += WORDS["Undelivered"]
    if message.tool_calls:
        message.tool_calls = message.tool_calls[:io.MAX_TOOL_CALLS]
        kind = '("Calls")'
    elif response.choices[0].finish_reason == "length":
        kind = '("Length")'
    else:
        kind = '("Empty")'
    return kind, message, request.inops


def start_batch(io, message):
    row = message.model_dump(exclude_none=True)
    if not io.KEEP_REASONING_IN_EPISODE:
        for key in ("reasoning", "reasoning_details", "reasoning_content"):
            row.pop(key, None)
    io.experience.append(row)
    return iter(message.tool_calls)


def invoke(io, tool_call, INOPS):
    tool_name = tool_call.function.name
    failed = False
    try:
        tool_arguments = json.loads(tool_call.function.arguments)
    except json.JSONDecodeError as error:
        tool_arguments = tool_call.function.arguments
        ret = f"Invalid tool arguments from model: {error}"
        failed = True
    else:
        try:
            if tool_name not in INOPS:
                ret = f"Unknown tool: {tool_name!r}"
                failed = True
            elif not isinstance(tool_arguments, dict):
                ret = "Tool arguments must be a JSON object"
                failed = True
            else:
                result = io.invoke_dynamic(INOPS[tool_name][0], "run", **tool_arguments)
                failed = not result["ok"]
                ret = result["result"] if result["ok"] else f"Tool execution failed: {result['error']}"
        except Exception as error:
            ret = f"Tool execution failed: {type(error).__name__}: {error}"
            failed = True
    ret = str(ret)
    if len(ret) > io.MAX_TOOL_OUTPUT_CHARS:
        ret = ret[:io.MAX_TOOL_OUTPUT_CHARS] + " [TRUNCATED]"
    io.experience.append({"role": "tool", "tool_call_id": tool_call.id, "content": "Step " + io.get_current_time() + ": " + ret})
    io.tui.tool_call(tool_name, tool_arguments, ret, failed)


def bit(yes):
    return '("On")' if yes else '("Off")'


def retained(calls):
    # The controller folds all retained names, including rejected calls.
    flags = (bit(call.function.name == "nop") for call in calls)
    return "".join(f'("Retained" {flag} ' for flag in flags) + '("Done")' + ")" * len(calls)


def operations():
    # Keep one Transform process for the session. No model text crosses this pipe.
    with subprocess.Popen([ENGINE, HERE / "Session.module"],
                          stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                          text=True, start_new_session=True) as child:
        try:
            while line := child.stdout.readline():
                answer = yield json.loads(line)
                child.stdin.write(answer + "\n")
                child.stdin.flush()
            raise RuntimeError(f"controller stopped with status {child.wait()}")
        finally:
            child.stdin.close()


class ProtocolError(RuntimeError):
    pass


def drive(io, connect=operations):
    with closing(connect()) as port:
        action = next(port)
        while True:
            reply = ""
            try:
                match action:
                    case ["Prune"]:
                        clean_history(io)
                        history_checkpoint = len(io.experience)
                    case ["Sleep"]:
                        time.sleep(io.DEFAULT_DELAY)
                    case ["Read"]:
                        event_append, user_task = io.pending_event_append
                        if not user_task:
                            received, user_task = io.receive(io.experience, io.channel_errors)
                            event_append = event_append + received
                        if event_append:
                            io.tui.incoming("\n".join(io.message_text(event) for event in event_append))
                            timestamp = "Step " + io.get_current_time() + ": "
                            io.experience.extend(io.prefix_message(event, timestamp) for event in event_append)
                            io.save_experience(io.experience)
                            io.pending_event_append = ([], False)
                            io.save_loop_state()
                        signal_name = '("User")' if user_task else '("Notice")' if event_append else '("Quiet")'
                        phase = '("Auto")' if io.post_task_mode else '("Focus")'
                        reply = f"{signal_name} {bit(io.new_burst)} {phase}"
                    case ["Capture", phase, clock, notes]:
                        io.post_task_mode = phase == "Auto"
                        io.new_burst = False
                        if clock == "Reset":
                            io.autonomous_steps = 0
                        history_checkpoint = len(io.experience)
                        base = begin(io, notes)
                        request = Request(io, base)
                        reply = request.observations()
                    case ["Recapture", key]:
                        request = Request(io, base, advice(io, key, message))
                        reply = request.observations()
                    case ["AssemblePrompt", sections, notes, before, after]:
                        request.assemble(sections, notes, before, after)
                    case ["TransformNext"]:
                        reply = request.transform()
                    case ["Disposition", choice]:
                        request.disposition(choice)
                    case ["AskProvider"]:
                        reply, message, tools = ask(io, request)
                    case ["RunTools"]:
                        pending = start_batch(io, message)
                        steps = io.autonomous_steps + int(clock == "Advance")
                        reply = f"{retained(message.tool_calls)} {bit(steps >= io.MAX_FAST_STEPS)}"
                    case ["Invoke"]:
                        call = next(pending, None)
                        if call is None:
                            raise ProtocolError("controller requested an extra tool")
                        invoke(io, call, tools)
                    case ["Save", speed, fresh, reset]:
                        if next(pending, None) is not None:
                            raise ProtocolError("controller skipped a tool")
                        history_checkpoint = len(io.experience)
                        io.save_experience(io.experience)
                        io.autonomous_steps = 0 if reset == "On" else steps
                        io.new_burst = fresh == "On"
                        if speed == "Rest":
                            io.pending_event_append = io.slow_wait_for_input(io.experience, io.channel_errors)
                        io.save_loop_state()
                    case ["Rollback"]:
                        io.tui.failure(failure)
                        io.experience = io.experience[:history_checkpoint]
                        time.sleep(io.ERROR_RECOVERY_TIME)
                    case _:
                        raise ProtocolError(f"unrecognized controller request {action!r}")
            except ProtocolError:
                raise
            except Exception as error:
                if not action or action[0] in ("Prune", "Rollback"):
                    raise
                failure = f"{type(error).__name__}: {error}"
                reply = '("Failed")' if action[0] == "AskProvider" else "!"
            action = port.send(reply)


def run(directory, connect=operations):
    """Keep the upstream I/O and data identical when comparing controllers."""
    os.chdir(directory)
    if not Path("iter_io.py").is_file():
        raise SystemExit("use prepare.py to create the agent directory")
    sys.path.insert(0, str(Path.cwd()))
    import iter_io

    try:
        drive(iter_io, connect)
    except KeyboardInterrupt:
        # A stop can also arrive between a checkpoint and the next yield.
        iter_io.tui.stopped()


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("usage: host.py WORKING_DIRECTORY")
    if not ENGINE.is_file():
        raise SystemExit("build iter-effects with build.sh first")
    run(sys.argv[1])
