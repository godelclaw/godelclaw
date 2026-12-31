# Iter with a native controller and a Python host

[Session.module](Session.module) imports [Iter.module#Context](../../modes/iter/Iter.module).
Its `drive` judgment follows the loop and the prompt rules until the next
operation. The [C client](controller.c) holds the continuation while
[Python](host.py) performs that operation.

```text
                  drive(StartCycle)
                         |
                    Prune, Sleep
                         |
                      Read    <----- user input
                         |
                    Capture   <----- memory overflow bit, plugin list
                         v
           AssemblePrompt, TransformNext, Disposition
                         v
                  AskProvider -----> length limit
                         |                |
                         |       Recapture Concise, assemble again
                         |                |
                         +<---------- tool calls
                         v
               RunTools, Invoke, Save
```

The executable links CeTTa's native GSLT reader and Transform session
library. At runtime it reads the two module files directly. The build
uses CeTTa's grammar sources, including MeTTa files. The regular
`./run.sh --mode iter` launcher still uses a MeTTa host.

The [Relay example](../iter_relay/README.md) uses the same operations,
provider fixture and Python I/O host. It can also replay derivations
and test the returned continuation against an induction proof.

## Run the controller

Start in this directory. Set `CETTA_SRC` to a checkout of
[CeTTa](https://github.com/godelclaw/CeTTa) at the revision in
[`CETTA_REF`](../../CETTA_REF). On Linux the build uses Bash, GNU Make,
a C compiler, Python 3 and GNU binutils.

```sh
./build.sh "$CETTA_SRC"
./build/iter-effects Session.module < observations.in | diff -u operations.out -
```

This checks 37 operations without a model. Each output line is a JSON
array containing an operation and its fields. `AssemblePrompt` carries
the system sections, temporary rows and the message order on either side
of the transformation pass. Each blank input line
acknowledges an operation with no result. A line containing `!` reports
a host failure. A retained call named `nop` ends the current task even
when dispatch rejects its arguments. The pace limit alone leaves the
task open. Change the overflow bit after `Capture` in
[observations.in](observations.in) to see `Contents` change to `Names`
and `MemoryLimit` appear in the next plan.

To see exactly what CeTTa executes, ask for the first operation through
the command line. This requires a built `cetta` executable.

```sh
./build/iter-effects Session.module --emit > build/first.tcalc
printf '%s\n' '(query drive ("StartCycle"))' >> build/first.tcalc
"$CETTA_SRC/cetta" --lang tcalc build/first.tcalc
```

The answer is `Prune` with continuation `Delay ReadInput`. The output
identifies the `Begin`, `CleanUp` and `Step` rules behind that answer.
The C program sends further queries through the library in the same
process. Set `ITER_TRACE=1` to see them on standard error.

## Compare with Python Iter

Set `ITER_SRC` to a local [patham9/iter](https://github.com/patham9/iter/tree/d207c43eed3b41888cb9ad48d1bb057b2f2a9a4c)
checkout containing the commit in GödelClaw's
[upstream manifest](../../modes/iter/upstream-manifest.json). Python runs
need Python 3.10 or later and the OpenAI client.

```sh
python3 -B compare.py "$ITER_SRC"
```

The [comparison](compare.py) runs upstream and the native controller
against the same scripted streaming provider on loopback. It compares
nine requests and three saved checkpoints, including experience and
pending input, ignoring timestamps. The job fills the memory allowance
exactly and then exceeds it. It adds a tool and three
context transformations, one of which fails. It also exercises backup
model selection, a rejected `nop` and restart after a provider failure.
This tests the interaction protocol. It gives no estimate of model
performance on independent tasks.

## Run with a model

Use a new directory in a disposable environment. Iter's Python and shell
tools run with the permissions of the account that starts them. Choose
an endpoint and model you have available.

```sh
python3 -B prepare.py "$ITER_SRC" build/job
BASE_URL=http://127.0.0.1:8080/v1 LLM_MODEL=my-model INIT_WAIT=0 \
  python3 -B host.py build/job
```

[Preparation](prepare.py) verifies the upstream files against the
manifest. It keeps Iter's startup code and functions before the outer
loop as `iter_io.py`. The host reads files, manages history, runs plugins,
renders text from [phrases.json](../../modes/iter/phrases.json), and handles
provider transport, fallback and persistence. It sends observations such
as `Length`, an overflow bit or a retained call flag to the controller.
The module chooses the prompt layout and whether to install each edit.
The optional [inline image allowance](../../modes/README.md#iter-settings-and-local-models)
applies here too.
The initial files include Iter's [license](../../modes/iter/upstream/LICENSE).
Stop with Ctrl+C. To resume, run the host again with the same directory.
