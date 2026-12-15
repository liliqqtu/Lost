extends SceneTree

## 城堡外庭战斗背景打包入口：调用共享打包器生成正式 fort/terrain.res。
const PACKER := preload("res://tests/valley/pack.gd")


## 执行 fort 模板打包并返回状态码。
func _initialize() -> void:
	quit(PACKER.pack_template("fort"))
