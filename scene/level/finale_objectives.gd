extends RefCounted

const ACTIONS := {
	7: [{ "cell": Vector2i(19, 3), "command": "调查", "flag": "ledger", "section": "水册" }],
	8: [
		{ "cell": Vector2i(3, 10), "command": "断流", "flag": "west", "section": "西闸" },
		{ "cell": Vector2i(20, 8), "command": "断流", "flag": "east", "section": "东闸" },
	],
	9: [
		{ "cell": Vector2i(4, 11), "command": "封铃", "flag": "lower_seal", "section": "封住下层" },
		{ "cell": Vector2i(18, 4), "command": "封铃", "flag": "upper_seal", "section": "封住上层" },
	],
}
const SANCTUARY_GATE_CELL := Vector2i(11, 4)
const TURN_TWO_SECTIONS := {8: "潮声", 9: "石缝"}
const OBJECTIVES := {
	7: ["击退维铎，在东北账房（19,3）调查水册。忒可以与西侧闸房的莉汀交谈，邀请她加入。"],
	8: ["击败灰侯，并在西闸（3,10）与东闸（20,8）执行断流。", "关闭一道闸门后，该侧后续增援停止。已经登堤的敌军仍会行动。"],
	9: ["在下层（4,11）和上层（18,4）封铃，开启终门后击败赫珀。", "两处机关可以按任意顺序操作。"],
}

static func action_at(chapter: int, cell: Vector2i, progress: Dictionary) -> Dictionary:
	for action in ACTIONS.get(chapter, []):
		if action.cell == cell and not progress.get(action.flag, false):
			return action
	return {}

static func controls_complete(chapter: int, progress: Dictionary) -> bool:
	for action in ACTIONS.get(chapter, []):
		if not progress.get(action.flag, false):
			return false
	return true

static func stops_wave(chapter: int, options: Dictionary, progress: Dictionary) -> bool:
	var sluice: String = options.get("sluice", "")
	return chapter == 8 and not sluice.is_empty() and progress.get(sluice, false)
