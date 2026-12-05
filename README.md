# BLACK TRIANGLE WAVE

*A first-person spire-field shooter for the Amstrad CPC 464.*

<p align="center">
<img src="docs/loader.gif" width="80%" alt="The loading screen: dusk over the spire field, a black triangle with three white lights, and LambdaMikel's wire-frame head materialising in the sky">
</p>

<p align="center">
<a href="https://youtu.be/c4VcIp1LzeU"><img src="https://img.youtube.com/vi/c4VcIp1LzeU/hqdefault.jpg" width="40%" alt="Video: Black Triangle Wave on the Amstrad CPC"></a>
<br><b>Video:</b> <a href="https://youtu.be/c4VcIp1LzeU">Black Triangle Wave on the Amstrad CPC</a> (YouTube)
</p>

An original game in the genre of the early-80s first-person "pylon field"
shooters: you skim over an endless plain of spires, hunt hovering drones,
dodge their bolts by moving and by hiding behind spires, shake off homing
rockets, then fly through the sector gate into a tunnel to the next world.
Now and then a huge black triangle drifts silently over the field.
It does not reproduce any existing game's name, graphics, sound or levels.

The sister game is
[**BLACK TRIANGLE INVASION**](https://github.com/lambdamikel/cpc-black-triangle-invasion),
a first-person vector tunnel shooter where you finally get to shoot the
black triangles.

© 2026 Claude & LambdaMikel. Written in Z80 assembly by Claude (Anthropic),
in Claude Code, with LambdaMikel. The loading screen's wire-frame head is
the MCPC's head from LambdaMikel's
[*The Wrath of the MCPC*](https://github.com/lambdamikel/the-wrath-of-the-mcpc).

## Download and play

| file | what |
|---|---|
| **[triangle.dsk](https://github.com/lambdamikel/cpc-black-triangle-wave/releases/download/v1.1/triangle.dsk)** | the game disc (release 1.1): loader with the cover picture, and the game. The latest build is [dsk/triangle.dsk](dsk/triangle.dsk) |

Put it in drive A of a CPC 464 with a disc drive (DDI-1), a 664 or a 6128,
or any CPC emulator, or a Gotek, and type

    RUN"TRIANGLE

`RUN"TRIANGLE` starts the loader (TRIANGLE.BIN): it fades in the cover
picture (TRIANGLE.SCR), lets the MCPC's head materialise in its sky and
loads the game (TRIANGLE.GAM). `RUN"TRIANGLE.GAM` starts the game without
the picture.

Runs on a plain CPC 464 64K (and 664/6128). Classic CRTC types 0/1/2 only;
no Plus features, no RAM expansion needed. There is no tape version.

In MAME:

    mame cpc464 -exp ddi1 -flop triangle.dsk -autoboot_delay 3 -autoboot_command 'run"triangle\n'

## Screenshots

| | |
|---|---|
| <img src="docs/title.png" alt="Title screen"><br>The title screen: a triangle passes while you pick the level | <img src="docs/triangle.png" alt="A black triangle over the spire field"><br>A black triangle drifts over the spire field |
| <img src="docs/bolt.png" alt="A bolt coming at the player"><br>A drone's bolt coming at you: keep moving | <img src="docs/rocket.png" alt="A homing rocket"><br>A rocket homing in, nose first |
| <img src="docs/gate.png" alt="The sector gate"><br>Targets down: GATE OPEN, fly between the posts | <img src="docs/banner.png" alt="Entering the tunnel"><br>Into the tunnel, on to the next sector |
| <img src="docs/tunnel.png" alt="A mine in the tunnel"><br>The tunnel: strafe past the mines or shoot them | <img src="docs/sector2.png" alt="Sector 2"><br>Sector 2: new colours, a denser field |

All taken in MAME (CPC 464 with DDI-1, or 6128), every scanline doubled.

## Controls

Joystick, or cursor keys + SPACE/COPY, or Q A O P + SPACE.
Up/down: thrust and reverse. Left/right: turn (in the tunnel: strafe).
Fire: shoot (two shots in the air at a time). ESC: back to the title.
On the title screen, left/right picks the level:

| | BEGINNER | NORMAL | HARD |
|---|---|---|---|
| ships | 3 | 3 | 2 |
| shield per ship | 30 | 12 | 5 |
| a rocket takes | 8 | 6 | 6 (a ship) |
| rocket speed (you: 36 ahead, 16 back) | 42 | 46 | 50 |
| rocket turn per step | 8 | 10 | 12 |

The level also sets the tunnel: how fast you fly through it, how many mines
drift across, how fast they drift sideways and what a touch costs.

## Game

* Each sector has a target count. Drones come one at a time (two from
  sector 3), circle you and fire bolts at where you are now: keep moving.
* Rockets home in on you, nose first, with an alarm. They are faster than
  you, turn hard and fly past spires. You cannot outrun them: turn to face
  the one on the radar,
  back away and shoot it (500). One is launched behind you when you go too
  long without a kill (32 s in sector 1, 3 s less each sector, at least
  14 s), and one when the gate opens. Drones sometimes fire a rocket
  instead of a bolt (1 in 16 in sector 1, then 3 in 16); from sector 4 two
  can be in the air at once.
* When the targets are down, two gate posts rise 5 cells ahead (the panel
  shows GATE OPEN). Fly between the posts.
* The tunnel: the screen flashes white and you are in a 32-cell tunnel of
  its own colours, with the ground bands rolling past at speed. You fly
  forward at a fixed speed and can only strafe, while horns blare and
  drones moan. Mines drift across the lane:
  each one you touch costs 1000 of the 5000 bonus; shot, it is worth 100.
  The radar shows them ahead.
* Then the next sector fades in: new colours (four schemes, repeating),
  a denser field, more targets. A "SECTOR nn" banner shows for 3 seconds
  when a sector starts.
* Every 15 to 35 seconds a big black triangle glides slowly and silently
  across the sky in front of you, high above the field: three white lights
  at the corners and a pulsing red one in the middle. It is harmless and
  only scenery; the first one comes 8 seconds into a game.
* Each ship has a shield (the panel shows it, red below 10). A bolt takes
  1 off it, a rocket more (see the table), with a short orange flash; only
  a hit the shield cannot take costs a ship (red flash), and the next
  ship's shield is full. Every new sector refills it.
* Scores: drone 250 × sector, rocket 500, mine 100, plus the
  tunnel bonus.

## How it works (short)

* Screen: 64-byte lines (CRTC R1=32), 3D view in mode 0 (128×136), the
  instruments in mode 1 below. The mode and palette switches run from the
  Gate Array interrupts at line ~138 and ~294. Double buffered at #8000 and
  #C000 by flipping R12 during VSYNC.
* Spires are vertical bars, so each byte column shows at most one span
  (top, bottom, style). Each page remembers its 64 spans; only the lines
  that changed are redrawn, using unrolled fill code with a patched RET.
* Map scan only visits the cells inside the view wedge (per-heading tables),
  projection is table driven (normalised depth index), a per-column depth
  key does occlusion for both spires and sprites.
* Sprites are pre-scaled masked bitmaps chosen by distance. Columns behind
  nearer spires are left out, and the lines they touch are marked dirty so
  that the column renderer repaints them two frames later.
* The game logic runs at 50 Hz ticks, catching up when frames take longer.
  The next frame's projection is computed while the last one waits for its
  flip. That gives 20-35 fps depending on how much changes on screen.
* Map rows and the ROM font live in the 448-byte unused holes of the
  screen pages.
* Palette effects are free on the CPC: the tunnel's rolling ground is
  three inks cycled every 3 ticks, and the white fade-ins come from a table
  that raises each colour's R, G and B by one or two of the CPC's three
  levels.
* The triangle is a real 3D object: its three corners are transformed and
  projected each frame, and the columns between its edges are filled black
  in two passes. The first steps along the edges and writes this frame's
  line range per column; the second compares that with what the page shows
  and only draws the lines that differ, clipped against the spires (it
  sits behind them). Its per-page state lives in the screen holes.
* The loader uses the firmware: it restarts the disc ROM (RUN" of a
  binary leaves it off), loads the picture straight into the screen with
  all inks black, fades it in one RGB channel at a time (blue, then red,
  then green), switches the lights on, and lets the firmware flash the red
  ink. Then the MCPC's wire-frame head materialises in the sky, one
  segment and its mirror image per frame, as in *Wrath*: its own Bresenham
  plots only over the sky's inks, so the head stays behind the triangle and
  the spires. Its eyes come on in the flashing red, and the game loads.
* AY: effects driver with per-channel sweeps and priorities, an engine hum,
  and a three-voice title tune, all from the VSYNC interrupt. In the tunnel
  the idle channels drone, two low tones a semitone apart wavering against
  each other, and the hum channel sounds a horn: blasts a tritone apart
  that sink in pitch, the tone buzzing against the hardware envelope, which
  runs a little out of tune with it.

## Building

Needs [RASM](https://github.com/EdouardBERGE/rasm),
[iDSK](https://github.com/cpcsdk/idsk) and Python 3 with numpy and Pillow;
the test tools also need MAME with the `cpc464`, `cpc6128` and `cpc_ddi1`
ROM sets, and `xvfb-run`. Say where they are in the environment or in
`tools/config.local.sh` (not in git), for example

    RASM=$HOME/cpc/rasm/rasm
    IDSK=$HOME/cpc/idsk/iDSK
    CPC_ROMS=$HOME/cpc/mame-roms

and run

    tools/build.sh                 # -> dsk/triangle.dsk

`src/tables.asm` and `src/cover.inc` are generated by the build (they are
in git too, so the game assembles with RASM alone). The source files still
carry the game's first name, SPIREFIELD.

## Tools

| | |
|---|---|
| `tools/mktables.py` | generates `src/tables.asm` (projection, sprites, unrolled fills, music) |
| `tools/mkcover.py` | draws the cover picture: `build/cover.scr` (screen memory), `src/cover.inc` (palette, fade and the head's segments for the loader), `build/cover.png` (preview with the finished head), `build/cover-done.scr` (that screen as bytes) |
| `tools/mcpchead.txt` | the MCPC's head as polylines (from *The Wrath of the MCPC*) |
| `tools/build.sh` | tables, cover, RASM (game and loader), AMSDOS headers, disk image |
| `tools/run.sh dir [cpc464]` | headless MAME run: `S_KEYS="from-to:key,..."` (CPC key numbers), `S_EVERY` snapshots, `S_POKE="frame:SYMBOL+off=value"`, prints fps; `S_DUMP="addr,len,file,frame,..."` RAM dumps. The tools type `RUN"TRIANGLE.GAM` (no loader, so frame numbers stay the same); `S_RUN='RUN"TRIANGLE'` runs the loader |
| `tools/prof.sh out` | time per render stage (MAME read taps); takes `S_KEYS`, `S_POKE`, `S_FROM`, `S_FRAMES` |
| `tools/count.sh out SYM...` | calls per rendered frame; same options |
| `tools/sprview.py out.png` | preview of all sprite bitmaps |

fps with scripted keys is a noisy measure: keys are read once per rendered
frame, so any change in timing changes the path you fly and with it the
scene. Compare `prof.sh` stage times, or a scene where you stand still.

## Licence

GPL-3.0, see [LICENSE](LICENSE).
