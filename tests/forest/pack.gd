extends SceneTree

## 森林战斗背景打包入口：委托共享打包脚本将 forest/terrain.bin 打包为正式 .res 资源。
const PACKER := preload("res://tests/valley/pack.gd")


## 打包 forest 模板并按结果返回退出码。
func _initialize() -> void:
	quit(PACKER.pack_template("forest"))
