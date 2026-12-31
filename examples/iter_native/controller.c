/* The client sees a JSON array of labels and fields. Transform owns the continuation.
 * A line of closed terms supplies its arguments. A blank line acknowledges
 * an operation with no result. A ! reports interruption of a host operation. */
#define _POSIX_C_SOURCE 200809L
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "cesta.h"
#include "gslt/gslt.h"
#include "tcalc/tcalc_cli.h"

typedef struct {
    CettaGslt *module;
    TcalcSession *session;
} Engine;

static _Noreturn void fail(const char *reason) {
    fprintf(stderr, "iter-effects: %s\n", reason);
    exit(2);
}

static bool form(const CeAtom *x, const char *name, size_t arguments) {
    return x && x->kind == CE_ATOM_LIST && x->len == arguments + 1 &&
           ce_is(x->items[0]->text, name);
}

static char *term(CeArena *a, const CeAtom *x) {
    char *bytes = NULL;
    size_t n = 0;
    FILE *f = open_memstream(&bytes, &n);
    if (!f) fail("opening a term stream");
    ce_atom_write(x, f);
    if (fclose(f) || !n) fail("writing a term");
    char *result = ce_format(a, "%s", bytes);
    free(bytes);
    return result;
}

static Engine open_module(const char *file, bool emit) {
    CettaGslt *g = cetta_gslt_open(file, "", (CettaGsltReading){0}, stderr);
    if (!g) fail("reading the module");
    const char *program = cetta_gslt_program(g);
    if (emit) {
        if (puts(program) < 0) fail("writing the compiled program");
        cetta_gslt_close(g);
        exit(0);
    }
    int status;
    TcalcSession *s = tcalc_session_open(program, strlen(program), "budget=100000",
                                         stdout, stderr, &status);
    if (!s || status) fail("preparing Transform");
    return (Engine){g, s};
}

static void close_module(Engine engine) {
    tcalc_session_close(engine.session);
    cetta_gslt_close(engine.module);
}

static CeAtom *query(TcalcSession *s, CeArena *a, const char *relation, const char *input) {
    char *command = ce_format(a, "(query %s %s)", relation, input);
    char *bytes = NULL;
    size_t n = 0;
    FILE *f = open_memstream(&bytes, &n);
    if (!f) fail("opening an answer stream");
    int status = tcalc_session_command(s, command, strlen(command), f, stderr);
    if (fclose(f) || status) fail("Transform declined the query");
    if (getenv("ITER_TRACE")) fprintf(stderr, "%s\n%s", command, bytes);
    CeAtom *answer = NULL;
    bool complete = false;
    /* A quoted result may span several physical lines. */
    CeError err = {0};
    CeAtom *rows;
    if (strlen(bytes) != n ||
        !ce_atom_read(a, ce_cstr(a, ce_format(a, "(%s)", bytes)), &rows, &err))
        fail("malformed answer stream");
    for (size_t i = 0; i < rows->len; ++i) {
        CeAtom *row = rows->items[i];
        if (complete) fail("unexpected text after query");
        if (row->kind == CE_ATOM_LIST && row->len && ce_is(row->items[0]->text, "evidence")) continue;
        if (!answer && form(row, "answer", 3) && ce_is(row->items[1]->text, relation) &&
            form(row->items[2], "arguments", 1)) answer = row->items[2]->items[1];
        else if (form(row, "queried", 2) && ce_is(row->items[1]->text, relation) &&
                 ce_is(row->items[2]->text, "answered")) complete = true;
        else fail("ambiguous, refused or incomplete query");
    }
    free(bytes);
    if (!complete || !answer) fail("missing answer");
    return answer;
}

static void write_label(const CeAtom *x) {
    if (!x || x->kind != CE_ATOM_LIST || !x->len || x->items[0]->kind != CE_ATOM_TEXT)
        fail("expected an operation");
    CeText name = x->items[0]->text;
    if (!name.len) fail("empty operation name");
    for (size_t i = 0; i < name.len; ++i) {
        unsigned char c = name.data[i];
        if (!(('a' <= c && c <= 'z') || ('A' <= c && c <= 'Z')))
            fail("unexpected operation name");
    }
    /* Labels were checked above. They never require JSON escapes. */
    putchar('"');
    if (fwrite(name.data, 1, name.len, stdout) != name.len) fail("writing the request");
    putchar('"');
}

static void write_fields(const CeAtom *x, size_t end) {
    putchar('[');
    write_label(x);
    for (size_t i = 1; i < end; ++i) {
        const CeAtom *field = x->items[i];
        putchar(',');
        if (field->len == 1) write_label(field);
        else write_fields(field, field->len);
    }
    putchar(']');
}

int main(int argc, char **argv) {
    bool emit = argc == 3 && !strcmp(argv[2], "--emit");
    if (argc != 2 && !emit) fail("usage: iter-effects Session.module [--emit]");
    Engine engine = open_module(argv[1], emit);
    char *state = strdup("(\"StartCycle\")");
    char *line = NULL;
    size_t size = 0;
    for (;;) {
        if (!state) fail("allocating the next request");
        CeArena arena = {0};
        CeAtom *op = query(engine.session, &arena, "drive", state);
        free(state);
        if (op->len < 2) fail("missing continuation");
        write_fields(op, op->len - 1);
        if (putchar('\n') == EOF || fflush(stdout) || ferror(stdout)) fail("writing the request");
        ssize_t n = getline(&line, &size, stdin);
        if (n < 0) {
            ce_arena_free(&arena);
            if (ferror(stdin)) fail("reading the reply");
            break;
        }
        if (n < 1 || line[n - 1] != '\n' || memchr(line, 0, (size_t)n))
            fail("incomplete reply");
        line[n - 1] = 0;
        const char *k = term(&arena, op->items[op->len - 1]);
        const char *reply = !strcmp(line, "!") ? "(\"FailureStep\")" :
            *line ? ce_format(&arena, "(@apply %s %s)", k, line) : k;
        state = strdup(reply);
        ce_arena_free(&arena);
    }
    free(line);
    close_module(engine);
    return 0;
}
