; ============================================================================
;  LuxuryWatch :: Resources\Shared.inc
; ----------------------------------------------------------------------------
;  Shared definition for all five LuxuryWatch variants.
;  Geometry, gradients, hands and text styling are generated at load time by
;  Resources\WatchBuilder.lua; every Shape/String meter below is a blank
;  "socket" that the script fills in. Only the dynamic meters refresh on each
;  8 Hz tick (UpdateDivider=1); everything else is static (DefaultUpdateDivider=-1).
;
;  Target runtime: Rainmeter 4.5.x  (written for 4.5.28)
;  Docs: https://docs-v4.rainmeter.net/manual/meters/shape/
;        https://docs-v4.rainmeter.net/manual/lua-scripting/
;        https://docs-v4.rainmeter.net/manual/bangs/
; ============================================================================

[Rainmeter]
; 125 ms = 8 ticks per second: the "mechanical" sweep of the second hand.
Update=125
; Static layers update once; only the dynamic meters below opt back in.
DefaultUpdateDivider=-1
AccurateText=1
DynamicWindowSize=1
;
; Custom skin actions (right-click -> Custom skin actions, or "Variants"):
; each entry calls MeasureWatch:SwitchVariant(), which keeps the window position.
ContextTitle=Diver Classic
ContextAction=[!CommandMeasure MeasureWatch "SwitchVariant('01_Diver_Classic.ini')"]
ContextTitle2=Octagonal Steel
ContextAction2=[!CommandMeasure MeasureWatch "SwitchVariant('02_Octagonal_Steel.ini')"]
ContextTitle3=Racing Chronograph
ContextAction3=[!CommandMeasure MeasureWatch "SwitchVariant('03_Racing_Chronograph.ini')"]
ContextTitle4=Fluted Dress
ContextAction4=[!CommandMeasure MeasureWatch "SwitchVariant('04_Fluted_Dress.ini')"]
ContextTitle5=Open Heart Mechanical
ContextAction5=[!CommandMeasure MeasureWatch "SwitchVariant('05_OpenHeart_Mechanical.ini')"]

; ============================================================================
;  Variables (defaults; the root .ini overrides Variant / VariantName and may
;  override Scale, CityText, DateFormat or MonthFormat in its own [Variables])
; ============================================================================

[Variables]
Variant=1
VariantName=Diver Classic
Scale=1.0
CityText=Alexandria

; ============================================================================
;  Measures
; ============================================================================

[MeasureWatch]
Measure=Script
ScriptFile=Resources\WatchBuilder.lua
; Scripts are not affected by DefaultUpdateDivider, UpdateDivider=1 is explicit.
UpdateDivider=1

[MeasureDate]
Measure=Time
; %#d = day of month without a leading zero
Format=%#d
UpdateDivider=60

[MeasureMonth]
Measure=Time
Format=%b
UpdateDivider=60

[MeasureCPU]
Measure=CPU
; 4 ticks x 125 ms = 0.5 s
UpdateDivider=4

[MeasureRAM]
Measure=PhysicalMemory
UpdateDivider=4

; ============================================================================
;  Static shape layers (filled in by WatchBuilder.lua on load)
; ============================================================================

[MeterShadow]
Meter=Shape
X=0
Y=0
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

[MeterCase]
Meter=Shape
X=0
Y=0
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

[MeterDial]
Meter=Shape
X=0
Y=0
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

[MeterDetails]
Meter=Shape
X=0
Y=0
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

; ============================================================================
;  String meters (position, font, colour and text are set by the script)
; ============================================================================

; Live date numeral: must refresh whenever MeasureDate does.
[MeterDate]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1
MeasureName=MeasureDate
UpdateDivider=1

; Optional month label (kept hidden in the current variants).
[MeterDateMonth]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1
MeasureName=MeasureMonth
UpdateDivider=1

[MeterBrand]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterModel]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

; Bottom dial text = #CityText# (default ALEXANDRIA).
[MeterCity]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterSubLabel1]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterSubLabel2]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterSubLabel3]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterSubVal2]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterSubVal3]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

; Tachymeter numerals on the chronograph bezel (60 ... 500).
[MeterBezelText1]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText2]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText3]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText4]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText5]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText6]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText7]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText8]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText9]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText10]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText11]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText12]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText13]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText14]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText15]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText16]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText17]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText18]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText19]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText20]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText21]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText22]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText23]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

[MeterBezelText24]
Meter=String
X=0
Y=0
StringAlign=CenterCenter
FontFace=Segoe UI
FontSize=10
FontColor=255,255,255,255
AntiAlias=1
Hidden=1

; ============================================================================
;  Dynamic layers (UpdateDivider=1)
; ============================================================================

; Chronograph: running-seconds sub-dial hand (left sub-dial).
[MeterGaugeSEC]
Meter=Shape
X=0
Y=0
UpdateDivider=1
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

; Chronograph: CPU power-reserve gauge (right sub-dial). Shape1 = arc, Shape2 = needle.
[MeterGaugeCPU]
Meter=Shape
X=0
Y=0
UpdateDivider=1
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

; Chronograph: RAM power-reserve gauge (bottom sub-dial).
[MeterGaugeMEM]
Meter=Shape
X=0
Y=0
UpdateDivider=1
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

; Open Heart: oscillating balance wheel at 6 o'clock.
[MeterBalance]
Meter=Shape
X=0
Y=0
UpdateDivider=1
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

; Hands: rotated by baking trig-transformed geometry into their Path options.
; Hour hand
[MeterHandHour]
Meter=Shape
X=0
Y=0
UpdateDivider=1
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

; Minute hand
[MeterHandMinute]
Meter=Shape
X=0
Y=0
UpdateDivider=1
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

; Sweeping second hand (moves every 125 ms tick)
[MeterHandSecond]
Meter=Shape
X=0
Y=0
UpdateDivider=1
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

; Crystal sits above the hands: glass gradient, reflections, cyclops lens.
[MeterCrystal]
Meter=Shape
X=0
Y=0
Shape=Rectangle 0,0,1,1 | Fill Color 0,0,0,0 | StrokeWidth 0

