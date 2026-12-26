extends RefCounted

## Shared authored ID rule for generated resource paths, map placements,
## event flags and independent checkpoints. Keep in parity with the v1 JSON
## Schemas and Python ID_RE; Windows device names are reserved everywhere.
static func valid(value: Variant) -> bool:
	if not value is String or RegEx.create_from_string("^[a-z][a-z0-9_]{0,63}(?![\\s\\S])").search(value) == null:
		return false
	if value in ["con", "prn", "aux", "nul"]:
		return false
	return not (value.length() == 4 and (value.begins_with("com") or value.begins_with("lpt")) and value.right(1) in ["1","2","3","4","5","6","7","8","9"])
