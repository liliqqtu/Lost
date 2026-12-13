extends Node

## 统一测试完成接口。独立运行时退出引擎，套件运行时通过 completed 报告结果。

signal completed(code: int)

func quit(code: int = 0) -> void:
	if get_meta("suite", false):
		completed.emit(code)
	else:
		get_tree().quit(code)
