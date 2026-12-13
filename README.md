# Sky Catch

A catch game for the Atari 8-bit computers (400/800/XL/XE), written in 6502
assembly.

Apples, stars and gems fall from the night sky. Slide the basket along the
grass and catch them. Leave the bombs alone.

![Title screen](screenshots/title.png)

| | | |
|---|---|---|
| ![The boot logo](screenshots/logo.png) | ![An apple falling](screenshots/play.png) | ![A star falling](screenshots/star.png) |

## How to play

- **Apple** 1 point, **star** 2 points, **gem** 5 points.
- Miss an apple, star or gem and you lose a heart.
- **Bombs:** let them fall. A bomb in the basket flashes the sky and costs a
  heart.
- Every five catches is a new level, up to level 9: gravity gets stronger
  and the music speeds up.
- You have three hearts. The best score is kept until the Atari is switched
  off.

### How things fall

- Everything accelerates as it falls, up to a top speed.
- **Apples** drop straight. **Stars** are light: they fall slowly and sway
  from side to side. **Gems** start fast. **Bombs** appear close to the
  basket, so you have to get out of the way.
- A new item appears a fair distance from the basket: far enough that you
  must move, near enough that you can get there.
- The kinds are dealt from a shuffled bag of eight (four apples, two stars,
  a gem and a bomb), so the mix stays even and bombs never come twice in a
  row. From level 5 the bag holds two bombs, which can come together only
  as the last two items of a bag.

### Controls

A joystick in either port: left and right move the basket, fire starts a game.

In the `atari800` emulator, with the flags the Makefile uses:

| | Port 1 | Port 2 |
|---|---|---|
| Left / right | numeric keypad 4 / 6 | A / D |
| Fire | right Ctrl | left Ctrl |

## Play it

Ready-built files are in `dist/`:

- `dist/skycatch.xex` — the program. Load it in an emulator, or from any DOS
  or SIO device that runs `.xex` files.
- `dist/skycatch.atr` — a bootable single-density disk image that starts the
  game at power-on.

With the [atari800](https://atari800.github.io/) emulator:

```
atari800 -xl -nobasic -kbdjoy0 -kbdjoy1 -run dist/skycatch.xex
```

## Status

| | |
|---|---|
| Runs in `atari800` 7.2.1 (NTSC, XL, built-in Altirra OS), from the `.xex` and from the `.atr` | Tested |
| Scoring, hearts, high score, restart | Tested |
| Music and sound effects | Written from the standard pitch table; still to be tuned by ear |
| Real Atari hardware | **Not tested** |
| PAL machines | **Not tested.** The game runs once per frame, so it will play about 17% slower |

## Build it

You need:

- [cc65](https://cc65.github.io/) (`cl65`, `ca65`, `ld65`)
- Python 3
- [Pillow](https://python-pillow.org/), for converting the logo. The Makefile
  gets it through [uv](https://docs.astral.sh/uv/); if Pillow is already
  installed, run `make PILLOW_PYTHON=python3` instead.
- `atari800`, to run it

```
make          # build/skycatch.xex and build/skycatch.atr
make run      # run the .xex in the emulator
make boot     # boot the .atr in the emulator
make dist     # copy the built files to dist/
```

## Files

| File | What it is |
|---|---|
| `src/skycatch.s` | The game: about 1,000 lines, half of it data (music, sprites, scenery) |
| `src/atari.cfg` | Linker layout: where code, sprites, characters, picture and screen live in memory |
| `src/logo.png` | The Mario the Maker logo shown before the title |
| `src/xexboot.s` | Boot loader for the disk image: reads the `.xex` sector by sector and runs it |
| `tools/png2gr8.py` | Converts a PNG to a full-screen Atari picture: 320×192 one-bit, or 160×192 in four colours |
| `tools/xex2atr.py` | Writes the boot loader and the `.xex` into a bootable `.atr` |

## How it works

- **Logo.** The game opens on the logo for about four seconds, or until
  fire. It is a four-colour picture (ANTIC mode E, 160×192): black, one
  colour for the gear, and white (with grey to smooth the edges) for the
  lettering and tools in the middle. The gear's colour changes six times
  a second; the middle stays white.
- **Scenery.** The playfield is 20 rows of four-colour character graphics
  (ANTIC mode 4). The OS character set is copied to RAM and nine characters
  are redrawn as stars, a moon, grass and soil. The stars twinkle by swapping
  two character shapes every half second.
- **Sky.** A display list interrupt at the end of every row sets the
  background colour for the next one, which gives the sky its gradient. A
  bomb overrides those colours for a few frames to flash the screen.
- **Sprites.** The falling item is two players on top of each other, a body
  and a detail layer, so it has two colours. The basket is two double-width
  players side by side.
- **Catching.** The video chip's own collision register says when the item
  touches the basket.
- **Game loop.** Everything runs once per frame in the vertical blank
  interrupt: music, sound effects, joystick, movement, collisions, drawing.
- **Disk.** The `.atr` has no DOS. Two boot sectors hold a small loader, and
  the `.xex` follows unchanged.

## The music

The tune is original; it is not based on any existing song. It is built from
two standard ingredients.

**The chord progression.** The tune loops over four chords in C major:
C, A minor, F, G. It is one of the most common progressions in pop music
(often called the "50s progression"), so it sounds familiar and cheerful
without being anyone's melody. It runs twice, for an eight-bar loop.

**How the notes were chosen.**

- **Melody, first four bars:** the notes of each chord in turn,
  bottom-middle-top-middle. For C that is E, G, C, G; for A minor it is
  E, A, C, A. This arpeggio pattern is a staple of 8-bit game music because
  it suggests harmony with a single voice.
- **Melody, last four bars:** a more tune-like phrase over the same chords,
  with some longer notes. It ends on a held G, which pulls the ear back to C
  at the loop point.
- **Bass:** each chord's root and its fifth, alternating (C–G, A–E, F–C,
  G–D), two notes per beat.

**How notes become Atari sound.** The POKEY sound chip takes a divider
number, not a note name: a smaller number gives a higher pitch. The values
come from Atari's standard note table.

| Note | C3 | E3 | F3 | G3 | A3 | C4 | D4 | E4 | F4 | G4 | A4 | B4 | C5 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Divider | 243 | 193 | 182 | 162 | 144 | 121 | 108 | 96 | 91 | 81 | 72 | 64 | 60 |

The melody stays in the middle octave (C4 to C5) because the chip's tuning
drifts noticeably on higher notes.

**The feel.** Each note starts a little louder and fades slightly, so it
sounds plucked, not like a flat beep. The tempo starts at 12 frames per step
and tightens to 7 as the score climbs.

**In the code.** Each voice is a list of (pitch, length) pairs in
`src/skycatch.s`:

```asm
melody: .byte E4,2, G4,2, C5,2, G4,2            ; C
        .byte E4,2, A4,2, C5,2, A4,2            ; A minor
        .byte F4,2, A4,2, C5,2, A4,2            ; F
        .byte D4,2, G4,2, B4,2, D4,1, G4,1      ; G
        .byte C5,3, G4,1, E4,2, G4,2            ; C
        .byte A4,3, E4,1, C4,2, E4,2            ; A minor
        .byte F4,2, A4,2, G4,2, F4,2            ; F
        .byte E4,2, D4,2, G4,4                  ; G
```

The melody plays on sound channel 2 and the bass on channel 3. Channel 1 is
kept for sound effects, which are single tones that slide in pitch: a quick
rise for a catch, a fall for a miss, noise for a bomb.

## Credits

By Mario Cruz (Mario the Maker).

## License

The code, music and game graphics are under the [MIT license](LICENSE).

The Mario the Maker logo is **not** covered by that license. This means
`src/logo.png` and the logo as it appears in the built files in `dist/`. It
is © Mario Cruz, all rights reserved. If you publish your own version of the
game, replace `src/logo.png` with your own picture and rebuild.
