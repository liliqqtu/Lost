extends SceneTree

## 半露天神殿战斗背景打包入口：调用共享打包器生成正式 temple/terrain.res。
const PACKER := preload("res://tests/valley/pack.gd")


## 执行 temple 模板打包并返回状态码。
func _initialize() -> void:
	quit(PACKER.pack_template("temple"))
