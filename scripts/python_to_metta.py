#!/usr/bin/env python3
"""Compile a selected, typed Python 3.12 string function to ordinary PeTTa.

Arguments are exact built-in strings containing Unicode scalars. The result
annotation is str, bool, or str | None. The last uses (Some text) or None.
The selected declaration must end with an explicit return. Its conditionals
can return early or reassign a single already-bound local of the same type.
Only the selected declaration runs as generated code. The source module is
parsed and scope-checked without importing or executing it. The contract
assumes standard built-ins and positional calls on the declared types.
"""

import argparse
import ast
import hashlib
import json
import os
import re
import subprocess
import symtable
import sys
from pathlib import Path
from tempfile import NamedTemporaryFile
from textwrap import indent
from typing import NamedTuple


class Refusal(Exception):
    def __init__(self, node, reason):
        super().__init__(f"{node.lineno}:{node.col_offset + 1}: {reason}")


class Value(NamedTuple):
    kind: str
    code: str


def scalar_literal(node):
    text = node.value
    if any(0xD800 <= ord(char) <= 0xDFFF for char in text):
        raise Refusal(node, "string literal contains a surrogate")
    if text.isprintable() or not text:
        return '"' + text.replace("\\", "\\\\").replace('"', '\\"') + '"'
    points = " ".join(str(ord(char)) for char in text)
    return f"(str:from-codepoints ({points}))"


def conditional(test, yes, no):
    return f"(if {test}\n{indent(yes, '  ')}\n{indent(no, '  ')})"


class Lowerer:
    def __init__(self, module_scope, function_scope):
        self.module_scope = module_scope
        self.function_scope = function_scope
        self.next_binding = 0

    def fresh(self):
        name = f"$v{self.next_binding}"
        self.next_binding += 1
        return name

    def builtin(self, node, *, in_body=False):
        name = node.id
        module = self.module_scope
        if name in module.get_identifiers():
            binding = module.lookup(name)
            if binding.is_assigned() or binding.is_imported() or binding.is_namespace():
                raise Refusal(node, f"built-in {name} is shadowed in the module")
        function = self.function_scope
        if in_body and not function.lookup(name).is_global():
            raise Refusal(node, f"built-in {name} is shadowed in the function")

    def truth(self, node, locals_, *, negate=False):
        value = self.expression(node, locals_)
        if value.kind == "bool":
            return f"(not {value.code})" if negate else value.code
        if value.kind == "str":
            operator = "==" if negate else "!="
            return f'({operator} {value.code} "")'
        raise Refusal(node, "condition must be a string or boolean")

    def string(self, node, locals_):
        value = self.expression(node, locals_)
        if value.kind != "str":
            raise Refusal(node, "expected a string expression")
        return value.code

    def slice_offset(self, node):
        match node:
            case ast.Constant(value=value) if type(value) is int and 0 <= value < 2**63:
                return value
            case ast.Call(func=ast.Name(id="len") as name, args=[ast.Constant(value=str()) as text], keywords=[]):
                self.builtin(name, in_body=True)
                scalar_literal(text)
                return len(text.value)
            case _:
                raise Refusal(node, "suffix offset must be a native nonnegative integer or len of a string literal")

    def expression(self, node, locals_):
        match node:
            case ast.Constant(value=str()):
                return Value("str", scalar_literal(node))
            case ast.Constant(value=bool() as boolean):
                return Value("bool", "True" if boolean else "False")
            case ast.Constant(value=None):
                return Value("none", "None")
            case ast.Name(id=name):
                if name not in locals_:
                    raise Refusal(node, f"unresolved local {name}")
                return locals_[name]
            case ast.UnaryOp(op=ast.Not(), operand=operand):
                return Value("bool", self.truth(operand, locals_, negate=True))
            case ast.Call(func=ast.Attribute(value=receiver, attr="strip"), args=[], keywords=[]):
                return Value("str", f"(str:strip-python {self.string(receiver, locals_)})")
            case ast.Call(func=ast.Attribute(value=receiver, attr="startswith"), args=[prefix], keywords=[]):
                text = self.string(receiver, locals_)
                start = self.string(prefix, locals_)
                return Value("bool", f"(str:starts-with {text} {start})")
            case ast.Subscript(value=receiver, slice=ast.Slice(lower=lower, upper=None, step=None)) if lower is not None:
                offset = self.slice_offset(lower)
                text = self.string(receiver, locals_)
                if isinstance(receiver, ast.Name):
                    return Value("str", f"(str:char-slice {text} {offset} (str:char-length {text}))")
                bound = self.fresh()
                sliced = f"(str:char-slice {bound} {offset} (str:char-length {bound}))"
                return Value("str", f"(let {bound} {text} {sliced})")
            case ast.JoinedStr(values=parts):
                strings = []
                for part in parts:
                    match part:
                        case ast.Constant(value=str()):
                            strings.append(scalar_literal(part))
                        case ast.FormattedValue(value=value, conversion=-1, format_spec=None):
                            strings.append(self.string(value, locals_))
                        case _:
                            raise Refusal(part, "interpolation requires a string without conversion or format specifier")
                if not strings:
                    return Value("str", '""')
                result = strings.pop()
                for text in reversed(strings):
                    result = f"(str:concat {text} {result})"
                return Value("str", result)
            case _:
                raise Refusal(node, f"unsupported expression {type(node).__name__}")

    def return_value(self, statement, locals_, result_kind):
        value = self.expression(statement.value, locals_) if statement.value is not None else Value("none", "None")
        if value.kind == result_kind or (result_kind == "optional" and value.kind == "none"):
            return value.code
        if result_kind == "optional" and value.kind == "str":
            return f"(Some {value.code})"
        raise Refusal(statement, "return value does not match the annotation")

    def body(self, statements, locals_, result_kind):
        steps = []
        for index, statement in enumerate(statements):
            match statement:
                case ast.Return():
                    if index + 1 != len(statements):
                        raise Refusal(statements[index + 1], "statement follows an unconditional return")
                    result = self.return_value(statement, locals_, result_kind)
                case ast.Assign(targets=[ast.Name(id=name)], value=value):
                    rhs = self.expression(value, locals_)
                    var = self.fresh()
                    steps.append(("let", var, rhs.code))
                    locals_[name] = Value(rhs.kind, var)
                case ast.If(test=test, body=[ast.Return() as branch], orelse=[]):
                    steps.append(("if", self.truth(test, locals_), self.return_value(branch, locals_, result_kind)))
                case ast.If(test=test, body=[ast.Assign(targets=[ast.Name(id=name)], value=value)], orelse=[]):
                    condition = self.truth(test, locals_)
                    rhs = self.expression(value, locals_)
                    old = locals_.get(name)
                    if old is None or old.kind != rhs.kind:
                        raise Refusal(statement, "conditional assignment must rebind a local of the same type")
                    var = self.fresh()
                    steps.append(("let", var, f"(if {condition} {rhs.code} {old.code})"))
                    locals_[name] = Value(rhs.kind, var)
                case _:
                    raise Refusal(statement, f"unsupported statement {type(statement).__name__}")
        if not isinstance(statements[-1], ast.Return):
            raise Refusal(statements[-1], "function must end with an explicit return")
        for form, left, right in reversed(steps):
            if form == "let":
                result = f"(let {left} {right}\n{indent(result, '  ')})"
            else:
                result = conditional(left, right, result)
        return result


def return_kind(annotation, lowerer):
    match annotation:
        case ast.Name(id="str" | "bool" as kind):
            lowerer.builtin(annotation)
            return kind
        case ast.BinOp(left=ast.Name(id="str") as text, op=ast.BitOr(), right=ast.Constant(value=None)):
            lowerer.builtin(text)
            return "optional"
        case _:
            raise Refusal(annotation, "result annotation must be str, bool, or str | None")


def translate(source, filename, entry, namespace):
    compile(source, filename, "exec", dont_inherit=True)
    tree = ast.parse(source, filename, feature_version=(3, 12))
    scope = symtable.symtable(source, filename, "exec")
    candidates = [node for node in tree.body if isinstance(node, ast.FunctionDef) and node.name == entry]
    if len(candidates) != 1:
        raise ValueError(f"expected one top-level function named {entry}")
    node = candidates[0]
    if node.decorator_list or getattr(node, "type_params", ()):
        raise Refusal(node, "decorators and type parameters are unsupported")
    for imported in ast.walk(tree):
        if isinstance(imported, ast.ImportFrom) and any(alias.name == "*" for alias in imported.names):
            raise Refusal(imported, "wildcard import prevents resolution of built-in names")
    args = node.args
    if args.defaults or args.kwonlyargs or args.vararg or args.kwarg:
        raise Refusal(node, "parameters must be positional, with no defaults")
    if node.returns is None:
        raise Refusal(node, "missing return annotation")
    function_scope = next(child for child in scope.get_children()
                          if child.get_name() == entry and child.get_lineno() == node.lineno)
    lowerer = Lowerer(scope, function_scope)
    kind = return_kind(node.returns, lowerer)
    variables = {}
    for arg in (*args.posonlyargs, *args.args):
        if not isinstance(arg.annotation, ast.Name) or arg.annotation.id != "str":
            raise Refusal(arg, "parameter annotation must be str")
        lowerer.builtin(arg.annotation)
        variables[arg.arg] = Value("str", lowerer.fresh())
    params = [value.code for value in variables.values()]
    body = lowerer.body(node.body, variables, kind)
    head = f"{namespace}:{entry}"
    for number, name in reversed(list(enumerate(params, 1))):
        valid = f"(if (== (get-type {name}) String) (== (str:utf8-error {name}) StrUtf8WellFormedV1) False)"
        body = conditional(valid, body, f"(Error {head} (ExpectedUnicodeScalarString {number}))")
    invocation = " ".join((head, *params))
    return (f"; Generated by python_to_metta.py from SHA-256 {hashlib.sha256(source).hexdigest()}\n"
            f"; Source lines {node.lineno}-{node.end_lineno}\n"
            "!(import! &self (library str))\n\n"
            f"(= ({invocation})\n{indent(body, '  ')})\n")


def write_module(path, module):
    with NamedTemporaryFile(dir=path.parent, delete=False) as dest:
        pending = Path(dest.name)
        try:
            dest.write(module.encode("utf-8"))
            dest.close()
            os.replace(pending, path)
        finally:
            pending.unlink(missing_ok=True)


def ast_data(node):
    if node is None:
        return "(py:None)"
    if type(node) is bool:
        return "(py:True)" if node else "(py:False)"
    if isinstance(node, str):
        return json.dumps(node, ensure_ascii=False)
    if isinstance(node, (int, float)):
        return repr(node)
    if isinstance(node, list):
        result = "(LNil)"
        for item in reversed(node):
            result = f"(LCons {ast_data(item)} {result})"
        return result
    if isinstance(node, ast.AST):
        fields = [ast_data(value) for _, value in ast.iter_fields(node)]
        if isinstance(node, (ast.Import, ast.ImportFrom)):
            fields.append("0")
        if hasattr(node, "lineno"):
            fields.extend(str(getattr(node, name)) for name in
                          ("lineno", "col_offset", "end_lineno", "end_col_offset"))
        return "(" + " ".join((f"py:{type(node).__name__}", *fields)) + ")"
    raise ValueError(f"unsupported AST constant of type {type(node).__name__}")

def function_scopes(table):
    rows = []
    if table.get_type() == "function":
        symbols = table.get_symbols()
        locals_ = " ".join(ast_data(item.get_name()) for item in symbols if item.is_local())
        nonlocals = " ".join(ast_data(item.get_name()) for item in symbols
                             if item.is_declared_global() or item.is_free() or item.is_nonlocal())
        rows.append(f"(PythonFunctionScopeV1 {ast_data(table.get_name())} {table.get_lineno()} ({locals_}) ({nonlocals}))")
    for child in table.get_children():
        rows.extend(function_scopes(child))
    return rows


CONTRACT_KINDS = frozenset({"String", "Bool", "Number", "None", "List", "Value", "IntegerOption"})


def function_contracts(specification):
    rows = []
    contracts = specification.get("contracts", {})
    if not isinstance(contracts, dict):
        raise ValueError("contracts must be an object")
    for module, functions in contracts.items():
        if module not in specification["modules"] or not isinstance(functions, dict):
            raise ValueError(f"unknown or invalid contract module {module!r}")
        for name, signature in functions.items():
            if not isinstance(signature, dict) or set(signature) != {"args", "returns"}:
                raise ValueError(f"invalid signature for {module}.{name}")
            arguments, result = signature["args"], signature["returns"]
            if (not isinstance(arguments, list)
                    or not all(isinstance(item, str) and item in CONTRACT_KINDS for item in arguments)
                    or not isinstance(result, str) or result not in CONTRACT_KINDS):
                raise ValueError(f"invalid contract for {module}.{name}")
            kinds = " ".join(arguments)
            rows.append(f"(FunctionContractV1 {ast_data(module)} {ast_data(name)} ({kinds}) {result})")
    return "(" + "\n".join(rows) + ")"


def translate_modules(manifest, cetta, output):
    specification = json.loads(manifest.read_bytes())
    if not isinstance(specification, dict) or not isinstance(specification.get("modules"), dict):
        raise ValueError("a module manifest requires a modules object")
    files = specification["modules"]
    if not files:
        raise ValueError("a module manifest must name at least one source")
    if "entry" in specification and (not isinstance(specification["entry"], str) or specification["entry"] not in files):
        raise ValueError("program entry must name a module in the manifest")
    destination = output.resolve()
    if destination == manifest.resolve():
        raise ValueError("output must differ from the manifest")
    sources = []
    for name, file_name in files.items():
        if not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*(?:[.:][A-Za-z_][A-Za-z_0-9]*)*", name):
            raise ValueError(f"invalid module name {name!r}")
        if not isinstance(file_name, str):
            raise ValueError(f"module {name} must name a source file")
        path = manifest.parent / file_name
        if destination == path.resolve():
            raise ValueError("output must differ from every source")
        data = path.read_bytes()
        compile(data, str(path), "exec", dont_inherit=True)
        scopes = " ".join(function_scopes(symtable.symtable(data, str(path), "exec")))
        tree = ast.parse(data, str(path), feature_version=(3, 12))
        sources.append(f"(PythonSourceV2 {json.dumps(name)} {ast_data(tree)} ({scopes}))")
    compiler = Path(__file__).with_name("python_to_metta_cetta.metta")
    with NamedTemporaryFile(mode="w", encoding="utf-8") as source:
        document = "(" + "\n".join(sources) + ")"
        contracts = function_contracts(specification)
        if "entry" in specification:
            document = f'(PythonProgramV2 {json.dumps(specification["entry"])} {document} {contracts})'
        else:
            document = f"(PythonLibraryV2 {document} {contracts})"
        source.write(document + "\n")
        source.flush()
        run = subprocess.run([cetta, "--no-results", "--lang", "petta", "--profile", "extended",
                              "--import-mode", "ancestor-walk", compiler, "ast", source.name],
                             text=True, capture_output=True)
    if run.returncode or not run.stdout.startswith("!(import! &self (library str))\n"):
        raise ValueError(run.stderr.strip() or f"compiler process exited {run.returncode}")
    return run.stdout


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", nargs="?", type=Path)
    parser.add_argument("--entry")
    parser.add_argument("--namespace")
    parser.add_argument("--manifest", type=Path)
    parser.add_argument("--cetta", type=Path)
    parser.add_argument("--out", required=True, type=Path)
    args = parser.parse_args()
    if args.manifest is not None:
        if args.cetta is None or any((args.source, args.entry, args.namespace)):
            parser.error("--manifest requires --cetta and uses the module names in the manifest")
        args.source = args.manifest
        try:
            module = translate_modules(args.manifest, args.cetta, args.out)
            write_module(args.out, module)
        except SyntaxError as error:
            print(f"{error.filename}:{error.lineno or 1}:{error.offset or 1}: {error.msg}", file=sys.stderr)
            return 1
        except (OSError, ValueError, RecursionError) as error:
            print(error, file=sys.stderr)
            return 1
        return 0
    if not all((args.source, args.entry, args.namespace)):
        parser.error("single-function translation requires SOURCE, --entry and --namespace")
    if not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9]*", args.entry):
        parser.error("--entry must be an ASCII Python identifier")
    if not re.fullmatch(r"[A-Za-z_][A-Za-z_0-9-]*(?::[A-Za-z_][A-Za-z_0-9-]*)*", args.namespace):
        parser.error("--namespace must contain ASCII MeTTa name components")
    try:
        if args.out.resolve() == args.source.resolve():
            raise ValueError("output must differ from the source")
        module = translate(args.source.read_bytes(), str(args.source), args.entry, args.namespace)
        write_module(args.out, module)
    except Refusal as error:
        print(f"{args.source}:{error}", file=sys.stderr)
        return 1
    except SyntaxError as error:
        print(f"{args.source}:{error.lineno or 1}:{error.offset or 1}: {error.msg}", file=sys.stderr)
        return 1
    except (OSError, ValueError, RecursionError) as error:
        print(f"{args.source}:1:1: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
