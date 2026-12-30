# LuxuryWatch — Rainmeter analog watch pack

Five hand-drawn, fully vector wristwatches for Rainmeter 4.5, sharing one Lua
engine. Every bezel, dial, hand, index and reflection is generated as native
anti-aliased `Shape` geometry with linear and radial gradients — no bitmaps,
no plugins, no external fonts beyond what ships with Windows.

![variants](https://img.shields.io/badge/variants-5-blue) ![rainmeter](https://img.shields.io/badge/Rainmeter-4.5.x-informational)

## Preview

| Diver Classic | Octagonal Steel | Racing Chronograph | Fluted Dress | Open Heart Mechanical |
| :---: | :---: | :---: | :---: | :---: |
| ![Diver Classic](Images/preview1.png) | ![Octagonal Steel](Images/preview2.png) | ![Racing Chronograph](Images/preview3.png) | ![Fluted Dress](Images/preview4.png) | ![Open Heart Mechanical](Images/preview5.png) |


## Variants

| # | File | Watch | Highlights |
|---|------|-------|------------|
| 1 | `01_Diver_Classic.ini` | Diver Classic | Brushed steel case, dark ceramic 60-minute bezel, luminous round + triangle markers, Mercedes hour hand, cyclops date magnifier at 3, deep-blue sunburst dial, `ALEXANDRIA` dial text |
| 2 | `02_Octagonal_Steel.ini` | Octagonal Steel | Brushed octagonal bezel with 8 visible hex screws, dark tapisserie/waffle dial, luminous baton indices, sleek baton hands |
| 3 | `03_Racing_Chronograph.ini` | Racing Chronograph | Matte-black dial, outer tachymeter bezel scale (60–500), luminous sword hands, working running-seconds sub-dial, live **CPU** and **RAM** gauges styled as power reserves |
| 4 | `04_Fluted_Dress.ini` | Fluted Dress | Rose-gold case with 72 fine bezel flutes, dark espresso sunburst dial, slender faceted indices, dauphine hands, framed date window, serif dial text |
| 5 | `05_OpenHeart_Mechanical.ini` | Open Heart Mechanical | Gunmetal case, striped dark dial, exposed gold gear train under an aperture at 6, oscillating balance wheel, blued-steel hands |

All five show the real time with a mechanical-style sweeping second hand
(8 ticks per second), the current date, and the city name from `CityText`.

## Installation

1. Copy this whole folder to your Rainmeter skins folder:

   ```
   %USERPROFILE%\Documents\Rainmeter\Skins\LuxuryWatch
   ```

   (or run `!RefreshApp` from the Rainmeter tray menu afterwards if Rainmeter
   was already open).
2. Open Rainmeter Manager, expand **LuxuryWatch** and double-click any of the
   five `.ini` files. Only one variant needs to be active — use the menu to
   switch.
3. Drag the watch anywhere; its position is remembered by Rainmeter.

Requires **Rainmeter 4.5 or newer** (written and tested against 4.5.28,
64-bit, Windows 10). Rainmeter 5.0 also loads it, but the pack targets the
4.5 feature set.

## Switching variants

Right-click the watch and pick a variant in either place:

* **Variants → …** — Rainmeter's own submenu, because the config has several
  `.ini` files; or
* **Custom skin actions →** *Diver Classic*, *Octagonal Steel*,
  *Racing Chronograph*, *Fluted Dress*, *Open Heart Mechanical*.

Both use `SwitchVariant()` in `Resources\WatchBuilder.lua`, which remembers
the current window position before deactivating the old variant and
activating the new one.

## Customising

Open the variant's `.ini` file in a text editor and uncomment / edit the two
optional variables at the bottom:

```ini
[Variables]
@Include=Resources\Shared.inc
Variant=1
VariantName=Diver Classic
Scale=0.8            ; 0.3 – 4.0, default 1.0 (400 × 400 px at 1.0)
CityText=Cairo       ; shown on the dial, default Alexandria
```

Right-click → **Refresh skin** after saving. `Scale` resizes everything
(case, shadows, hands, text, sub-dials) proportionally. `CityText` is
upper-cased automatically and centred on the dial.

To change colours, metals or geometry, edit the variant builder in
`Resources\WatchBuilder.lua` (each is clearly marked with a
`VARIANT n` banner) and refresh.

### Context menu

Rainmeter's context menu is shown automatically for right-clicks. The five
custom entries come from `ContextTitle…` / `ContextAction…` lines in
`Resources\Shared.inc`.

## Files

```
LuxuryWatch/
├─ 01_Diver_Classic.ini          thin wrapper: Variant=1
├─ 02_Octagonal_Steel.ini        thin wrapper: Variant=2
├─ 03_Racing_Chronograph.ini     thin wrapper: Variant=3
├─ 04_Fluted_Dress.ini           thin wrapper: Variant=4
├─ 05_OpenHeart_Mechanical.ini   thin wrapper: Variant=5
├─ README.md
└─ Resources/
   ├─ Shared.inc                 shared [Rainmeter], measures, meter sockets
   └─ WatchBuilder.lua           all geometry, gradients, runtime (~1 970 lines)
```

The wrappers contain only `Variant`, `VariantName` and the `@Include`. All
shared code lives in `Resources\`.

## How it works

* **Skin tick = 125 ms** (`Update=125`). `[Rainmeter]` sets
  `DefaultUpdateDivider=-1`, so static layers (shadow, case, dial, details,
  crystal, text) are built once at load. Only the hands, sub-dial gauges, the
  balance wheel and the date/CPU/RAM measures carry `UpdateDivider=1`
  (CPU/RAM refresh every 0.5 s, the date every minute).
* **`Resources\WatchBuilder.lua`** is plain Lua 5.1. `Initialize()` reads
  `Variant`, `Scale` and `CityText`, asks the matching `build*` function to
  emit every static shape and then commits the geometry with `!SetOption`
  bangs. It uses only documented Rainmeter 4.5 script and bang APIs.
* **Vector engine.** A small builder turns simple primitives (`circle`,
  `rect`, `line`, `poly`, arcs, rounded paths) into Rainmeter
  `Ellipse`/`Rectangle`/`Line`/`Path` definitions. Gradients are registered
  as named meter options (`RG*`, `LG*`) before the shapes that reference
  them. All coordinates are authored in a 400 × 400 virtual canvas and scaled
  by `Scale`.
* **Hands.** Hour, minute and second hands are rotated in Lua five times per
  second by trig-transforming their base geometry into absolute `Path`
  coordinates, so they stay razor sharp at any angle. The second hand is
  driven by a small phase-locked loop on `os.time()`/`os.clock()` so the
  8 Hz ticks line up with the wall clock; `Update()` returns the sub-second
  fraction.
* **Complications.** Chronograph sub-dials use the `Measure=CPU` and
  `Measure=PhysicalMemory` (default max) measures smoothed over ticks; the
  left sub-dial is a live seconds hand. The Open Heart balance wheel
  oscillates ±128° at 2 Hz (4π per second) around the aperture at 6.
* **Meter order.** `MeterShadow → MeterCase → MeterDial → MeterDetails →
  text → hands/gauges → MeterCrystal`, back to front. Every dynamic meter is
  a `Shape` meter with an invisible slot-1 placeholder (`Shape=` in
  `Shared.inc`); the Lua engine keeps a transparent dummy in slot 1 and uses
  `Shape2…ShapeN`, avoiding a Rainmeter 4.5 quirk where a runtime
  `!SetOption … Shape1` is ignored on meters that already have `Shape=`.

## Verification

Checked against the installed Rainmeter 4.5.28.3936 (64-bit):

* `WatchBuilder.lua` parses as Lua 5.1 and all five builders run headlessly
  for `Scale` 1.0, 0.75 and 1.25 without errors.
* `Shared.inc` + wrappers pass a structural INI check (sections, duplicate
  keys, include resolution, every meter referenced by Lua exists, every
  context action points at an existing `.ini`).
* Each variant was activated and rendered in Rainmeter on this machine; the
  screenshots were inspected for layering, gradients, legibility and
  shadows. `SwitchVariant` was invoked through `!CommandMeasure` and moved
  the window correctly from variant 1 to 2 while preserving position.
* The 8 Hz sweep was confirmed by capturing frames 150 ms apart and
  differencing them (the second hand moves between frames).
* `Scale=0.8` and a custom `CityText=Cairo` were rendered and verified.

No pixels, bitmaps, add-ons or third-party plugins are required.

## Notes / limitations

* Rainmeter's context menu background follows the user's Rainmeter theme;
  the watch itself does not restyle the menu.
* Sub-dial CPU/RAM values are percentages of total CPU load and physical
  memory in use, sampled every 0.5 s.
* The date numeral uses `Measure=Time` with `Format=%#d` (day without a
  leading zero). Localisation of month/day names follows the Windows locale.
