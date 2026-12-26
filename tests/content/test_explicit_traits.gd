extends "res://tests/test_case.gd"

## P2 compatibility regression: authored resources have explicit traits,
## while legacy ClassData retains its existing name/path inference.
var failures := 0


func _ready() -> void:
	_run.call_deferred()


func check(condition: bool, description: String) -> void:
	if condition:
		print("PASS: ", description)
	else:
		failures += 1
		push_error("EXPLICIT TRAITS: " + description)


func _run() -> void:
	var legacy := load("res://data/class_data/wyvern_rider.tres") as ClassData
	check(legacy != null, "legacy Wyvern Rider resource loads")
	if legacy == null:
		quit(1)
		return
	check(not legacy.explicit_traits_only and legacy.has_trait(&"flier") and legacy.has_trait(&"dragon"), "legacy flier/dragon name and path fallback unchanged")
	check(not legacy.has_trait(&"cavalry"), "legacy flying mount is not inferred cavalry")

	var authored := ClassData.new()
	authored.explicit_traits_only = true
	authored.job_name = "龙骑士"
	authored.take_over_path("res://tests/.runtime_saves/content_build/wyvern/classes/ground_knight.tres")
	check(not authored.has_trait(&"flier") and not authored.has_trait(&"dragon") and not authored.has_trait(&"armor"), "explicit-only class ignores legacy name/path keywords")
	authored.class_traits.append(&"flier")
	check(authored.has_trait(&"flier") and not authored.has_trait(&"dragon"), "explicit flier alone does not infer dragon")
	authored.class_traits.clear()
	authored.mount_type = ClassData.MountType.MOUNTED_MALE
	check(not authored.has_trait(&"cavalry"), "authored mounted rescue type does not infer cavalry")
	var unit := Unit.new()
	unit.class_data = authored
	unit.con = 8
	check(unit.get_aid() == 17, "existing mounted-male rescue Aid formula remains independent of trait inference")
	authored.class_traits.append(&"cavalry")
	check(authored.has_trait(&"cavalry") and not authored.has_trait(&"flier"), "explicit cavalry is honored")
	check(unit.get_aid() == 17, "explicit cavalry does not change rescue Aid")
	unit.free()
	if failures == 0:
		print("EXPLICIT TRAITS ALL PASSED")
	else:
		print("EXPLICIT TRAITS FAILED: ", failures)
	quit(0 if failures == 0 else 1)
