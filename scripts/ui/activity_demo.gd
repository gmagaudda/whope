extends AsciiGrid
## Every activity indicator at once, for tuning the icons. Open scenes/activity.tscn.

const ROWS := [
	["brainstorming", "Brainstorming"],
	["browsing", "Browsing"],
	["calling_tool", "Calling a tool"],
	["compacting", "Compacting"],
	["tokenizing", "Tokenizing corpus"],
	["training", "Training"],
	["evaluating", "Evaluating"],
	["downloading", "Downloading weights"],
	["saving", "Saving checkpoint"],
	["failed", "Run diverged"],
]

var _time := 0.0


func _process(delta: float) -> void:
	_time += delta
	clear()
	box(0, 0, cols, rows, "single", "activity", UiColors.DIM)
	for i in ROWS.size():
		# Two columns of five.
		Activity.draw(self, 3 + (i / 5) * 37, 2 + (i % 5) * 2, ROWS[i][0], ROWS[i][1], _time)
