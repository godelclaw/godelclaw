# Run inside the CeTTa sources. Only the reader and Transform are linked.
here := $(dir $(abspath $(firstword $(MAKEFILE_LIST))))
out := $(here)build
.DEFAULT_GOAL := controller

CESTA_SOURCE := cesta
CHECKED_SRC := src/checked.c
CFLAGS ?= -O2 -std=gnu11
override GSLT_MODULE_DIR := $(out)/reader
override TCALC_REF_BUILD_DIR := $(out)/pinned
override TCALC_X86_OBJ := $(out)/ordinary.o
TCALC_TEST_DIR := $(out)/transform
TCALC_TEST_CFLAGS := -O2 -std=c11 -pthread -Wall -Wextra -D_POSIX_C_SOURCE=200809L -ffunction-sections -fdata-sections

include native/gslt/build.mk
include native/tcalc/build.mk

.PHONY: controller
controller: $(out)/iter-effects
$(out)/iter-effects: $(here)controller.c $(GSLT_MODULE_LIB) $(call tcalc_whole,plain) $(here)native.mk
	$(CC) -std=c11 -O2 -Wall -Wextra -Wpedantic -pthread -Inative -I$(CESTA_SOURCE)/src \
	    $(filter %.c %.a %.o,$^) -Wl,--gc-sections -lm -o $@
