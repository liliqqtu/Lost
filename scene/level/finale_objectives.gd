extends RefCounted

## 集中声明终章前段的地图控制点、行动名称和目标检查所需的进度标记。

const ACTIONS := {
	7: [{ "cell": Vector2i(19, 3), "command": "调查", "flag": "ledger", "section": "水册夹页" }],
	8: [
		{ "cell": Vector2i(4, 9), "command": "断流", "flag": "west", "section": "西闸" },
		{ "cell": Vector2i(21, 8), "command": "断流", "flag": "east", "section": "东闸" },
		{ "cell": Vector2i(12, 19), "command": "接应", "flag": "first_boat", "section": "第一船伤员" },
	],
	9: [
		{ "cell": Vector2i(4, 11), "command": "封铃", "flag": "lower_seal", "section": "封住下层" },
		{ "cell": Vector2i(18, 4), "command": "封铃", "flag": "upper_seal", "section": "封住上层" },
	],
}
const SANCTUARY_GATE_CELL := Vector2i(11, 4)
const BELL_PICKUP_CELL := Vector2i(11, 1)
const OBJECTIVES := {
	7: ["击退维铎，在东北账房（19,3）调查水册。忒可以与西侧闸房的莉汀交谈，邀请她加入。"],
	8: ["在西闸（4,9）与东闸（21,8）断流，在下游梯脚（12,19）接应伤员。", "全队从（11,20）或（13,20）登船，忒最后离开。灰侯占据的堤段须从两侧绕行。"],
	9: ["在下层（4,11）和上层（18,4）封铃，开启北厅后卸械赫珀。", "到内厅铃架（11,1）取铃。两处机关各自阻止对应裂口的后续增援。"],
}

static func action_at(chapter: int, cell: Vector2i, progress: Dictionary) -> Dictionary:
	if chapter == 9 and cell == BELL_PICKUP_CELL and progress.get("herpo_captured", false) and not progress.get("bell_claimed", false):
		return {"cell": cell, "command": "取铃", "flag": "bell_claimed", "section": "取第三枚铃"}
	for action in ACTIONS.get(chapter, []):
		if action.cell == cell and not progress.get(action.flag, false):
			return action
	return {}

static func controls_complete(chapter: int, progress: Dictionary) -> bool:
	for action in ACTIONS.get(chapter, []):
		if not progress.get(action.flag, false):
			return false
	return true
