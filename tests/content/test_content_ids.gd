extends Node

## Portable authored IDs must use one native policy across preview, events,
## and persistence, including IDs that never become filenames.
const BASE := preload("res://scripts/content/content_level_base.gd")
const EVENTS := preload("res://scripts/content/content_event_level.gd")
const STORE := preload("res://scripts/content/content_campaign_store.gd")
var checks := 0
var failures := 0

func _ready() -> void:
	var base := BASE.new()
	var events := EVENTS.new()
	var invalid := ["con", "prn", "aux", "nul", "Upper", "a\n", "a b", "a".repeat(65), "", null, 1]
	for number in range(1, 10):
		invalid.append("com" + str(number))
		invalid.append("lpt" + str(number))
	var valid := ["a", "a".repeat(64), "aux_", "conrad", "com0", "com10", "lpt10", "narrator"]
	for value in invalid + valid:
		var expected: bool = value in valid
		_check(base._valid_preview_id(value) == expected, "preview ID " + str(value))
		_check(events._valid_id(value) == expected, "event ID " + str(value))
		_check(STORE.valid_id(value) == expected, "save ID " + str(value))
	base.free()
	events.free()
	print("CONTENT PORTABLE IDS: ", checks, " checks, ", failures, " failures")
	get_tree().quit(0 if failures == 0 else 1)

func _check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("CONTENT ID CHECK FAILED: " + label)
