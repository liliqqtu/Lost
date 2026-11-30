class_name ActionMapAudio extends MapAction

## 地图事件音频，键可用 bgm、env、se，值接受语义键或资源路径。
@export var cue: Dictionary[StringName, StringName] = {}


func execute(ctx) -> void:
	ctx.level_audio.apply_cue(cue)
