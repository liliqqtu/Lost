extends "res://tests/test_case.gd"

## 遍历音频索引，核对每个记录都能加载为非空的 Godot 音频流。

func _ready() -> void:
	print("--- Running Test: FE8 Audio Assets Verification ---")
	var json_text := FileAccess.get_file_as_string("res://assets/audio/audio_index.json")
	var parsed: Variant = JSON.parse_string(json_text)
	if not (parsed is Array):
		push_error("FAILED: audio_index.json is not a valid JSON Array")
		quit(1)
		return

	var entries: Array = parsed
	var verified := 0
	var failed := 0
	for entry in entries:
		if not (entry is Dictionary):
			failed += 1
			continue
		var path: String = entry.get("path", "")
		var stream := load(path) as AudioStream
		if stream == null or stream.get_length() <= 0.0:
			push_error("FAILED: Invalid or empty AudioStream at %s" % path)
			failed += 1
		else:
			verified += 1

	print("Summary: %d audio streams verified, %d failed." % [verified, failed])
	if failed > 0:
		quit(1)
	else:
		print("--- Test Passed: All %d audio streams verified! ---" % verified)
		quit(0)
