class_name UiColors
## Work-interface palette, taken from ascii.rest's dark theme: monochrome on near-black.
## Saturated colour is reserved for creatures and for the alarm register (see CONTEXT.md).

const BG := Color("#131518")
const PANEL := Color("#1d1f23")
const FG := Color("#c3c9d1")
const BRIGHT := Color("#eef1f5")
const DIM := Color("#6b717a")
## Alarm register only: critical states the player caused. Never for what the model hides.
const ALARM := Color("#e5484d")

## Colour with meaning (decided 2026-12-06: the monochrome desktop read as a tool, not a
## game). Each kind of thing has its own pastel, so colour says what something is.
## Red stays reserved for the alarm register.
const GOAL := Color("#e8c170")  # what the world asks for: gold
const GOOD := Color("#8fd19e")
## Data sources, one hue each; the profile a mix gives is drawn in their blend.
const SOURCE := {
	"web": Color("#7aa2f7"),
	"code": Color("#9ece6a"),
	"papers": Color("#e0af68"),
	"books": Color("#f78c6c"),
	"chats": Color("#bb9af7"),
	"synthetic": Color("#7dcfff"),
}
