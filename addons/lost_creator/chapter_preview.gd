extends Node

## Creator-only boot scene. Seed one empty, disposable campaign slot, then
## let the normal Continue path own verification, chapter rules and retries.
const CAMPAIGN := preload("res://scene/content/content_campaign.tscn")
const MEDIA := preload("res://addons/lost_media/campaign.tscn")
const STORE := preload("res://scripts/content/content_campaign_store.gd")
const SNAPSHOT := preload("res://scripts/content/content_campaign_snapshot.gd")

var controller
var automated_test := false


func _ready() -> void:
	var slot := OS.get_environment("LOST_CREATOR_SLOT")
	var pack := OS.get_environment("LOST_CREATOR_PACK")
	var chapter := OS.get_environment("LOST_CREATOR_CHAPTER")
	if not slot.begins_with("p8_") or not STORE.valid_id(slot) or not STORE.valid_id(pack) or not STORE.valid_id(chapter) or not OS.get_cmdline_user_args().is_empty():
		_fail("请从战役工坊选择章节试玩。")
		return
	var scene := CAMPAIGN if OS.get_environment("LOST_MEDIA_ARCHIVE").is_empty() else MEDIA
	controller = scene.instantiate()
	controller.pack_id = pack
	controller.storage_root = STORE.TEST_ROOT + slot
	controller.automated_test = automated_test
	get_window().title = "临时试玩 · " + chapter + " · 关闭游戏后进度清除"
	add_child(controller)
	while controller.state == "loading":
		await get_tree().process_frame
	if controller.state != "title" or chapter not in controller.chapter_ids:
		_fail("编译后的战役中找不到所选章节。")
		return
	var store = controller.store
	var index: int = controller.SLOT
	if not store.observe_slot(index) or store.observed_occupied:
		_fail("临时存档位置不可用或已有进度。")
		return
	var initial := SNAPSHOT.new_game({
		"pack_id": pack, "campaign_identity": controller.campaign_identity,
		"chapter_id": chapter, "schema_version": 1,
	})
	if initial.is_empty() or not store.replace_slot(index, initial):
		_fail("创建临时章节失败。" + str(store.last_error))
		return
	if not await controller.continue_game():
		_fail("无法读取临时章节。" + str(controller.last_error))


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(2)
