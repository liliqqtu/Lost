class_name AudioCatalog
extends RefCounted

## 集中管理音乐、环境声和音效的键名与资源路径。调用方通过键名播放，同一入口也接受资源路径。

const BGM_TITLE := &"bgm_title"
const BGM_CHAPTER_OPENING := &"bgm_chapter_opening"
const BGM_PREPARATIONS := &"bgm_preparations"
const BGM_ARMORY := &"bgm_armory"
const BGM_SHOP := &"bgm_shop"
const BGM_PLAYER_PHASE := &"bgm_player_phase"
const BGM_ENEMY_PHASE := &"bgm_enemy_phase"
const BGM_ALLY_PHASE := &"bgm_ally_phase"
const BGM_VICTORY := &"bgm_victory"
const BGM_DEFEAT := &"bgm_defeat"
const BGM_PROMOTION := &"bgm_promotion"
const BGM_ATTACK := &"bgm_attack"
const ENV_WIND := &"env_wind"
const ENV_RIVER := &"env_river"
const SE_PHASE_BANNER := &"se_phase_banner"
const SE_VILLAGE_RAID := &"se_village_raid"
const SE_WALL_HIT := &"se_wall_hit"
const SE_WALL_BREAK := &"se_wall_break"
const SE_DOOR_OPEN := &"se_door_open"
const SE_MAP_WARP := &"se_map_warp"
const SE_CRIT := &"se_crit"
const UI_TITLE_START := &"ui_title_start"
const UI_SAVE_MOVE := &"ui_save_move"
const UI_SAVE_WRITE := &"ui_save_write"
const UI_SAVE_INVALID := &"ui_save_invalid"
const UI_MAP_MOVE := &"ui_map_move"
const UI_MOVE := &"ui_move"
const UI_CONFIRM := &"ui_confirm"
const UI_CANCEL := &"ui_cancel"
const UI_INVALID := &"ui_invalid"
const UI_INFO_OPEN := &"ui_info_open"
const UI_INFO_CLOSE := &"ui_info_close"
const UI_GOLD := &"ui_gold"
const UI_TALK_TICK := &"ui_talk_tick"
const UI_ITEM_GET := &"ui_item_get"

const BGM_DEFENSE := &"bgm_defense"
const BGM_BOSS := &"bgm_boss"
const BGM_HEALING := &"bgm_healing"
const BGM_CURING := &"bgm_curing"
const SE_LEVEL_UP := &"se_level_up"
const SE_WEAPON_BREAK := &"se_weapon_break"
const SE_HP_RECOVERY := &"se_hp_recovery"
const SE_STAT_UP := &"se_stat_up"
const SE_STAFF_HEAL := &"se_staff_heal"
const SE_STAFF_MEND := &"se_staff_mend"
const SE_STAFF_RECOVER := &"se_staff_recover"
const SE_STAFF_RESERVE := &"se_staff_reserve"
const SE_EXP_TICK := &"se_exp_tick"
const SE_HIT := &"se_hit"
const SE_HEAVY_HIT := &"se_heavy_hit"
const SE_DEFEAT_ENEMY := &"se_defeat_enemy"
const SE_DEFEAT_ALLY := &"se_defeat_ally"
const SE_MISS := &"se_miss"
const SE_DANCE := &"se_dance"
const SE_SKILL := &"se_skill"
const SE_MAP_HEAL := &"se_map_heal"
const SE_TORCH := &"se_torch"
const SE_PURE_WATER := &"se_pure_water"
const SE_STATUS_RECOVER := &"se_status_recover"

const PATHS := {
	BGM_DEFENSE: "res://assets/audio/bgm/023_defense.ogg",
	BGM_BOSS: "res://assets/audio/bgm/025_powerful_foe.ogg",
	BGM_HEALING: "res://assets/audio/bgm/030_healing.ogg",
	BGM_CURING: "res://assets/audio/bgm/031_curing.ogg",
	SE_LEVEL_UP: "res://assets/audio/se/ui/091_levelup.wav",
	SE_WEAPON_BREAK: "res://assets/audio/se/ui/092_weapon_broke.wav",
	SE_HP_RECOVERY: "res://assets/audio/se/ui/117_hp_replenishment.wav",
	SE_STAT_UP: "res://assets/audio/se/ui/118_stat_increase.wav",
	SE_MAP_HEAL: "res://assets/audio/se/map/271_live_staff_on_map.wav",
	SE_TORCH: "res://assets/audio/se/map/179_torch.wav",
	SE_PURE_WATER: "res://assets/audio/se/map/182_pure_water.wav",
	SE_STATUS_RECOVER: "res://assets/audio/se/map/170_recovery_from_a_status_effect.wav",
	SE_STAFF_HEAL: "res://assets/audio/se/map/137_live_staff.wav",
	SE_STAFF_MEND: "res://assets/audio/se/map/138_relive_staff.wav",
	SE_STAFF_RECOVER: "res://assets/audio/se/map/139_recover_staff.wav",
	SE_STAFF_RESERVE: "res://assets/audio/se/map/140_reserve_staff.wav",
	SE_EXP_TICK: "res://assets/audio/se/combat/204_tap.wav",
	SE_HIT: "res://assets/audio/se/map/210_hit_map.wav",
	SE_HEAVY_HIT: "res://assets/audio/se/map/212_hit_3_map.wav",
	SE_DEFEAT_ENEMY: "res://assets/audio/se/map/213_kill_map.wav",
	SE_DEFEAT_ALLY: "res://assets/audio/se/map/214_death_map.wav",
	SE_MISS: "res://assets/audio/se/combat/215_miss_realtime.wav",
	SE_DANCE: "res://assets/audio/se/combat/239_dance_play_effect.wav",
	SE_SKILL: "res://assets/audio/se/combat/977_activate_skill_animation.wav",
	BGM_TITLE: "res://assets/audio/bgm/067_title_theme.ogg",
	BGM_CHAPTER_OPENING: "res://assets/audio/bgm/790_chapter_opening.ogg",
	BGM_PREPARATIONS: "res://assets/audio/bgm/049_combat_preparation.ogg",
	BGM_ARMORY: "res://assets/audio/bgm/051_armories.ogg",
	BGM_SHOP: "res://assets/audio/bgm/050_shops.ogg",
	BGM_PLAYER_PHASE: "res://assets/audio/bgm/009_determination.ogg",
	BGM_ENEMY_PHASE: "res://assets/audio/bgm/015_shadows_approach.ogg",
	BGM_ALLY_PHASE: "res://assets/audio/bgm/008_follow_me.ogg",
	BGM_VICTORY: "res://assets/audio/bgm/046_victory.ogg",
	BGM_DEFEAT: "res://assets/audio/bgm/059_game_over.ogg",
	BGM_PROMOTION: "res://assets/audio/bgm/032_to_a_higher_place.ogg",
	BGM_ATTACK: "res://assets/audio/bgm/022_attack.ogg",
	ENV_WIND: "res://assets/audio/env/071_windy_day.ogg",
	ENV_RIVER: "res://assets/audio/env/083_river.ogg",
	SE_PHASE_BANNER: "res://assets/audio/se/ui/115_phase_message_sound.wav",
	SE_VILLAGE_RAID: "res://assets/audio/se/map/171_village_destroyed.wav",
	SE_WALL_HIT: "res://assets/audio/se/map/176_attacking_wall_snag.wav",
	SE_WALL_BREAK: "res://assets/audio/se/map/175_destroyed_wall_snag.wav",
	SE_DOOR_OPEN: "res://assets/audio/se/map/177_unlocking_door.wav",
	SE_MAP_WARP: "res://assets/audio/se/map/180_warping.wav",
	SE_CRIT: "res://assets/audio/se/combat/216_critical_hit.wav",
	UI_TITLE_START: "res://assets/audio/se/ui/109_savemenu_pressed_start_title.wav",
	UI_SAVE_MOVE: "res://assets/audio/se/ui/110_savemenu_move_cursor.wav",
	UI_SAVE_WRITE: "res://assets/audio/se/ui/096_savemenu_wrote.wav",
	UI_SAVE_INVALID: "res://assets/audio/se/ui/114_savemenu_can_not_be_selected.wav",
	UI_MAP_MOVE: "res://assets/audio/se/ui/101_map_cursor_moved.wav",
	UI_MOVE: "res://assets/audio/se/ui/102_menu_move_cursor.wav",
	UI_CONFIRM: "res://assets/audio/se/ui/106_menu_option_selected_a_pressed.wav",
	UI_CANCEL: "res://assets/audio/se/ui/107_going_back_in_the_menu_b_pressed.wav",
	UI_INVALID: "res://assets/audio/se/ui/108_invalid_option_selected.wav",
	UI_INFO_OPEN: "res://assets/audio/se/ui/112_r_description_open.wav",
	UI_INFO_CLOSE: "res://assets/audio/se/ui/113_r_description_close.wav",
	UI_GOLD: "res://assets/audio/se/ui/185_gold_changing.wav",
	UI_TALK_TICK: "res://assets/audio/se/combat/741_text_advancing_text_displayed_on_brown_scroll_ta.wav",
	UI_ITEM_GET: "res://assets/audio/se/ui/090_show_dialog_get_item.wav",
}

static func path_for(key_or_path: StringName) -> String:
	var path := String(key_or_path)
	return path if path.begins_with("res://") else PATHS.get(key_or_path, "")
