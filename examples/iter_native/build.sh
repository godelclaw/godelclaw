#!/usr/bin/env bash
set -eu
here=$(cd -- "$(dirname -- "$0")" && pwd)
cd -- "${1:?usage: build.sh CETTA_SOURCE}"
sha256sum --quiet -c native/tcalc/tcalc_core.export.c.identity
exec make -s -f "$here/native.mk" controller
