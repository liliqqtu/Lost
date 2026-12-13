extends "res://tests/test_case.gd"

## 丢弃规则模块的强引用后检查弱引用是否仍有效，捕捉关卡规则之间的循环持有。

const RULES := preload("res://scene/level/chapter_rules.gd")

func _ready() -> void:
	var failures := 0
	var level := Level.new()
	for chapter in [8, 10, 13, 16, 19, 22, 23, 24]:
		var references := _create_rule_references(level, chapter)
		if references.any(func(reference: WeakRef): return reference.get_ref() != null):
			push_error("Chapter %d rules outlived their owner" % chapter)
			failures += 1
	level.free()
	print("CHAPTER_RULE_LIFETIME: %d failures" % failures)
	quit(1 if failures else 0)

func _create_rule_references(level: Level, chapter: int) -> Array[WeakRef]:
	var rules := RULES.new(level, chapter)
	var implementation: RefCounted = rules.dike if chapter == 8 else rules.late
	return [weakref(rules), weakref(implementation)]
