extends "res://scene/ui/talk.gd"
## 复用原对话场景和打字输入，仅适配商店右上角区域。

func _ready() -> void:
	super._ready()
	dialogue.custom_minimum_size = Vector2(160, 48)
	dialogue.custom_maximum_size = Vector2(160, 48)
	text_label.custom_maximum_size = Vector2(144, 28)
	UI.type_label(text_label)
	UI.line_height(text_label, 12)
	text_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP

func _position_dialogue(_side: String) -> void:
	dialogue.position = Vector2(72, 2)

func show_prompt(text: String) -> void:
	open([{"text": text, "paginate": false}])
	_complete_line()
	_active = false
	arrow.hide()
