extends SceneTree

## 纯室内大厅战斗背景打包入口：调用共享打包器生成正式 indoor/terrain.res。
const PACKER := preload("res://tests/valley/pack.gd")


## 执行 indoor 模板打包并返回状态码。
func _initialize() -> void:
	quit(PACKER.pack_template("indoor"))
