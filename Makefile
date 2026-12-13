# Sky Catch for the Atari 8-bit: ca65/ld65 (cc65) -> .xex and a bootable
# .atr disk, run in the atari800 emulator.
#
#   make        build build/skycatch.xex and build/skycatch.atr
#   make run    run the .xex in the emulator
#   make boot   boot the .atr in the emulator, as a real Atari would
#   make dist   copy the built files to dist/
#
# Joystick keys in the emulator: numeric keypad 4/6 + right Ctrl (port 1)
# or A/D + left Ctrl (port 2). The game reads both ports.
EMU      ?= atari800
EMUFLAGS ?= -xl -xl-rev altirra -basic-rev altirra -nobasic -ntsc \
            -kbdjoy0 -kbdjoy1
PYTHON   ?= python3
# png2gr8.py needs Pillow; uv fetches it for the one run. If Pillow is
# already installed, use: make PILLOW_PYTHON=python3
PILLOW_PYTHON ?= uv run --quiet --with pillow python3

all: build/skycatch.xex build/skycatch.atr

# The logo: PNG -> 160x192 four-colour Atari bitmap (and a preview PNG).
# --badge=0.31: what lies within 0.31 of the picture's width from its
# centre (the lettering and tools) is kept apart from the gear around it,
# so the game can colour the two separately.
build/logo.gr15: src/logo.png tools/png2gr8.py
	@mkdir -p build
	$(PILLOW_PYTHON) tools/png2gr8.py --badge=0.31 $< $@ build/logo-preview.png

build/skycatch.xex: src/skycatch.s src/atari.cfg build/logo.gr15
	@mkdir -p build
	cl65 -t atari -C src/atari.cfg --bin-include-dir build \
	    -l build/skycatch.lst -o $@ $<
	@rm -f src/skycatch.o

# Bootable disk: boot loader + the .xex.
build/xexboot.bin: src/xexboot.s
	@mkdir -p build
	cl65 -t none --start-addr 0x0700 -o $@ $<
	@rm -f src/xexboot.o

build/skycatch.atr: build/skycatch.xex build/xexboot.bin tools/xex2atr.py
	$(PYTHON) tools/xex2atr.py build/xexboot.bin $< $@

run: build/skycatch.xex
	$(EMU) $(EMUFLAGS) -run $<

boot: build/skycatch.atr
	$(EMU) $(EMUFLAGS) $<

dist: all
	@mkdir -p dist
	cp build/skycatch.xex build/skycatch.atr dist/

clean:
	rm -rf build

.PHONY: all run boot dist clean
