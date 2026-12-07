class_name UiColors
## Work-interface palette, taken from ascii.rest's dark theme: monochrome on near-black.
## Saturated colour is reserved for creatures and for the alarm register (see CONTEXT.md):
## the CRT glass leaves it alone and lights everything grey in the window's phosphor.

const BG := Color("#131518")
const PANEL := Color("#1d1f23")
const FG := Color("#c3c9d1")
const BRIGHT := Color("#eef1f5")
const DIM := Color("#6b717a")
## Alarm register only: critical states the player caused. Never for what the model hides.
const ALARM := Color("#e5484d")

## One phosphor per window (decided 2026-12-07, style of ardor.cloud/retro-computer): the
## CRT glass lights each window's grey interface in its own hue. A window sets `phosphor`.
const PHOSPHOR := {
	"amber": Color(1.0, 0.62, 0.25),
	"green": Color(0.35, 1.0, 0.5),
	"cyan": Color(0.35, 0.85, 1.0),
	"white": Color(0.85, 0.9, 1.0),
}
static var phosphor: Color = PHOSPHOR.amber
