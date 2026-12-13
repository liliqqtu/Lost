extends SceneTree

## 按精灵清单验证 PNG 和 SpriteFrames 的引用、帧数及待机切片尺寸。

const SPRITE_DIR := "res://assets/graphics/map spirt/"
const FRAMES_DIR := "res://data/map_sprite_frames/"
const IDLE_REGIONS := [Rect2(0, 0, 16, 32), Rect2(0, 32, 16, 32), Rect2(0, 64, 16, 32)]
const WIDE_IDLE_REGIONS := [Rect2(0, 0, 32, 32), Rect2(0, 32, 32, 32), Rect2(0, 64, 32, 32)]

const SPRITES_MANIFEST: Array[Dictionary] = [
	{"job": "Archer-Base[F]", "stand": "Archer (F) {IS}-stand.png", "walk": "Archer (F) {IS}-walk.png"},
	{"job": "Archer-Base[M]", "stand": "Archer (M) {IS}-stand.png", "walk": "Archer (M) {IS}-walk.png"},
	{"job": "Assassin-Base[F]", "stand": "Assassin (F) Thief Head {Pushwall}-stand.png", "walk": "Assassin (F) Thief Head {Pushwall}-walk.png"},
	{"job": "Assassin-Base[M]", "stand": "Assassin (M) Legault {IS}-stand.png", "walk": "Assassin (M) Legault {IS}-walk.png"},
	{"job": "Bard-Base[M]", "stand": "Bard (M) Elffin {IS}-stand.png", "walk": "Bard (M) Elffin {IS}-walk.png"},
	{"job": "Berserker-Base[F]", "stand": "Berserker (F) Axe {Unknown}-stand.png", "walk": "Berserker (F) Axe {Unknown}-walk.png"},
	{"job": "Berserker-Base[M]", "stand": "Berserker (M) Axe {IS}-stand.png", "walk": "Berserker (M) Axe {IS}-walk.png"},
	{"job": "Bishop-Base[F]", "stand": "Bishop (F) Serra {IS}-stand.png", "walk": "Bishop (F) Serra {IS}-walk.png"},
	{"job": "Bishop-Base[M]", "stand": "Bishop (M) {IS}-stand.png", "walk": "Bishop (M) {IS}-walk.png"},
	{"job": "Brigand-Base[M]", "stand": "Brigand (M) Axe {IS}-stand.png", "walk": "Brigand (M) Axe {IS}-walk.png"},
	{"job": "Cavalier-Base[F]", "stand": "Cavalier (F) Lance {SALVAGED, Pikmin}-stand.png", "walk": "Cavalier (F) Lance {SALVAGED, Pikmin}-walk.png"},
	{"job": "Cavalier-Base[M]", "stand": "Cavalier (M) Lance {IS}-stand.png", "walk": "Cavalier (M) Lance {IS}-walk.png"},
	{"job": "Cleric-Base[F]", "stand": "Cleric (F) Generic {IS}-stand.png", "walk": "Cleric (F) Generic {IS}-walk.png"},
	{"job": "Dancer-Base[F]", "stand": "Dancer (F) Larum {IS}-stand.png", "walk": "Dancer (F) Larum {IS}-walk.png"},
	{"job": "Druid-Base[F]", "stand": "Druid (F) {IS}-stand.png", "walk": "Druid (F) {IS}-walk.png"},
	{"job": "Druid-Base[M]", "stand": "Druid (M) {IS}-stand.png", "walk": "Druid (M) {IS}-walk.png"},
	{"job": "Falcon_Knight-Base[F]", "stand": "Pegasi (F) T2 Lance {IS}-stand.png", "walk": "Pegasi (F) T2 Lance {IS}-walk.png"},
	{"job": "Fighter-Base[F]", "stand": "Fighter (F) Axe {Alusq}-stand.png", "walk": "Fighter (F) Axe {Alusq}-walk.png"},
	{"job": "Fighter-Base[M]", "stand": "Fighter (M) Axe {IS}-stand.png", "walk": "Fighter (M) Axe {IS}-walk.png"},
	{"job": "General-Base[F]", "stand": "General (F) Red Bean's Amelia {IS, Blood}-stand.png", "walk": "General (F) Red Bean's Amelia {IS, Blood}-walk.png"},
	{"job": "General-Base[M]", "stand": "General (U) Lance {IS}-stand.png", "walk": "General (U) Lance {IS}-walk.png"},
	{"job": "Great_Knight-Base[F]", "stand": "Great Knight (F) {IS, Blood}-stand.png", "walk": "Great Knight (F) {IS, Blood}-walk.png"},
	{"job": "Great_Knight-Base[M]", "stand": "Great Knight (M) Axe {IS}-stand.png", "walk": "Great Knight (M) Axe {IS}-walk.png"},
	{"job": "Hero-Base[F]", "stand": "Hero (F) {IS}-stand.png", "walk": "Hero (F) Sword {IS}-walk.png"},
	{"job": "Hero-Base[M]", "stand": "Hero (M) {IS}-stand.png", "walk": "Hero (M) Sword {IS}-walk.png"},
	{"job": "Knight-Base[F]", "stand": "Knight (F) Amelia {SALVAGED, blood}-stand.png", "walk": "Knight (F) Amelia {SALVAGED, blood}-walk.png"},
	{"job": "Knight-Base[M]", "stand": "Knight (U) Lance {IS}-stand.png", "walk": "Knight (U) Lance {IS}-walk.png"},
	{"job": "Mage-Base[F]", "stand": "Mage (F) {IS}-stand.png", "walk": "Mage (F) {IS}-walk.png"},
	{"job": "Mage-Base[M]", "stand": "Mage (M) {IS}-stand.png", "walk": "Mage (M) {IS}-walk.png"},
	{"job": "Mage_Knight-Base[F]", "stand": "Mage Knight (F) {IS}-stand.png", "walk": "Mage Knight (F) {IS}-walk.png"},
	{"job": "Mage_Knight-Base[M]", "stand": "Mage Knight (M) {IS}-stand.png", "walk": "Mage Knight (M) {IS}-walk.png"},
	{"job": "Manakete-Base[F]", "stand": "Manakete (F) Fae {IS}-stand.png", "walk": "Manakete (F) Fae {IS}-walk.png"},
	{"job": "Mercenary-Base[M]", "stand": "Mercenary (M) {IS}-stand.png", "walk": "Mercenary (M) {IS}-walk.png"},
	{"job": "Monk-Base[F]", "stand": "Monk (F) Serra {IS, darkjaden}-stand.png", "walk": "Monk (F) Serra {IS, darkjaden}-walk.png"},
	{"job": "Monk-Base[M]", "stand": "Monk (M) {IS}-stand.png", "walk": "Monk (M) {IS}-walk.png"},
	{"job": "Myrmidon-Base[F]", "stand": "Myrmidon (F) Ponytail Sword {IS}-stand.png", "walk": "Myrmidon (F) Ponytail Sword {IS}-walk.png"},
	{"job": "Myrmidon-Base[M]", "stand": "Myrmidon (M) Sword {IS}-stand.png", "walk": "Myrmidon (M) Sword {IS}-walk.png"},
	{"job": "Nomad-Base[F]", "stand": "Nomad (F) Rework {IS,MeatOfJustice, UltraFenix}-stand.png", "walk": "Nomad (F) Rework {IS,MeatOfJustice, UltraFenix}-walk.png"},
	{"job": "Nomad_Trooper-Base[F]", "stand": "Nomad Trooper (F) {IS}-stand.png", "walk": "Nomad Trooper (F) {IS}-walk.png"},
	{"job": "Paladin-Base[F]", "stand": "Paladin (F) Lance - Shield {L95, Leo_Link, UltraFenix}-stand.png", "walk": "Paladin (F) Lance - Shield {L95, Leo_Link, UltraFenix}-walk.png"},
	{"job": "Paladin-Base[M]", "stand": "Paladin (M) Lance {IS}-stand.png", "walk": "Paladin (M) Lance {IS}-walk.png"},
	{"job": "Pegasus_Knight-Base[F]", "stand": "Pegasi (F) T1 Lance {IS}-stand.png", "walk": "Pegasi (F) T1 Lance {IS}-walk.png"},
	{"job": "Pirate-Base[F]", "stand": "Pirate (F) Axe {flasuban, Mikey_Seregon}-stand.png", "walk": "Pirate (F) Axe {flasuban, Mikey_Seregon}-walk.png"},
	{"job": "Pirate-Base[M]", "stand": "Pirate (M) Axe {IS}-stand.png", "walk": "Pirate (M) Axe {IS}-walk.png"},
	{"job": "Priest-Base[M]", "stand": "Priest (M) Staff {IS}-stand.png", "walk": "Priest (M) Staff {IS}-walk.png"},
	{"job": "Ranger-Base[F]", "stand": "Ranger (F) Improved Bow {flasuban}-stand.png", "walk": "Ranger (F) Improved Bow {flasuban}-walk.png"},
	{"job": "Ranger-Base[M]", "stand": "Ranger (M) rework {IS, UltraFenix}-stand.png", "walk": "Ranger (M) Rework {IS, UltraFenix}-walk.png"},
	{"job": "Rogue-Base[F]", "stand": "Rogue (F) Long Pants {Yerek}-stand.png", "walk": "Rogue (F) Long Pants {Yerek}-walk.png"},
	{"job": "Rogue-Base[M]", "stand": "Rogue (M) {IS}-stand.png", "walk": "Rogue (M) {IS}-walk.png"},
	{"job": "Sage-Base[F]", "stand": "Sage (F) Vanilla {IS}-stand.png", "walk": "Sage (F) Vanilla {IS}-walk.png"},
	{"job": "Sage-Base[M]", "stand": "Sage (M) {IS}-stand.png", "walk": "Sage (M) {IS}-walk.png"},
	{"job": "Shaman-Base[F]", "stand": "Shaman (F) {IS}-stand.png", "walk": "Shaman (F) {IS}-walk.png"},
	{"job": "Shaman-Base[M]", "stand": "Shaman (M) {IS}-stand.png", "walk": "Shaman (M) {IS}-walk.png"},
	{"job": "Sniper-Base[F]", "stand": "Sniper (F) {IS}-stand.png", "walk": "Sniper (F) {IS}-walk.png"},
	{"job": "Sniper-Base[M]", "stand": "Sniper (M) {IS}-stand.png", "walk": "Sniper (M) {IS}-walk.png"},
	{"job": "Soldier-Base[F]", "stand": "Soldier (F) Echoes Lance {Feier, flasuban}-stand.png", "walk": "Soldier (F) Echoes Lance {Feier, flasuban}-walk.png"},
	{"job": "Soldier-Base[M]", "stand": "Soldier (M) Lance {IS}-stand.png", "walk": "Soldier (M) Lance {IS}-walk.png"},
	{"job": "Summoner-Base[M]", "stand": "Summoner (M) {IS}-stand.png", "walk": "Summoner (M) {IS}-walk.png"},
	{"job": "Swordmaster-Base[F]", "stand": "Swordmaster (F) {IS}-stand.png", "walk": "Swordmaster (F) {IS}-walk.png"},
	{"job": "Swordmaster-Base[M]", "stand": "Swordmaster (M) {IS}-stand.png", "walk": "Swordmaster (M) {IS}-walk.png"},
	{"job": "Thief-Base[F]", "stand": "Thief (F) {IS}-stand.png", "walk": "Thief (F) {IS}-walk.png"},
	{"job": "Thief-Base[M]", "stand": "Thief (M) {IS}-stand.png", "walk": "Thief (M) {IS}-walk.png"},
	{"job": "Troubadour-Base[F]", "stand": "Troubadour (F) Rework {IS, UltraFenix}-stand.png", "walk": "Troubadour (F) Rework {IS, UltraFenix}-walk.png"},
	{"job": "Valkyrie-Base[F]", "stand": "Valkyrie (F) {IS}-stand.png", "walk": "Valkyrie (F) {IS}-walk.png"},
	{"job": "Warrior-Base[F]", "stand": "Warrior (F) Axe {FEGirls}-stand.png", "walk": "Warrior (F) Axe {FEGirls}-walk.png"},
	{"job": "Warrior-Base[M]", "stand": "Warrior (M) Axe {IS}-stand.png", "walk": "Warrior (M) Axe {IS}-walk.png"},
	{"job": "Wyvern_Knight-Base[M]", "stand": "Wyvern Knight (U) Lance {IS}-stand.png", "walk": "Wyvern Knight (U) Lance {IS}-walk.png"},
	{"job": "Wyvern_Lord-Base[F]", "stand": "Wyvern Lord (U) Lance Female {IS}-stand.png", "walk": "Wyvern Lord (U) Lance {IS}-walk.png"},
	{"job": "Wyvern_Lord-Base[M]", "stand": "Wyvern Lord (U) Lance Male {IS}-stand.png", "walk": "Wyvern Lord (U) Lance {IS}-walk.png"},
	{"job": "Wyvern_Rider-Base[F]", "stand": "Wyvern Rider (F) Lance {flasuban}-stand.png", "walk": "Wyvern Rider (F) Lance {flasuban}-walk.png"},
	{"job": "Wyvern_Rider-Base[M]", "stand": "Wyvern Rider (U) Lance {IS}-stand.png", "walk": "Wyvern Rider (U) Lance {IS}-walk.png"},
]

func _init() -> void:
	print("--- Running Test: Map Sprites Import Verification ---")
	var failed_count := 0
	var verified_count := 0

	for entry in SPRITES_MANIFEST:
		var job: String = entry["job"]
		var stand_path: String = SPRITE_DIR + entry["stand"]
		var walk_path: String = SPRITE_DIR + entry["walk"]

		var stand_tex: Texture2D = load(stand_path) as Texture2D
		if stand_tex == null:
			push_error("FAILED: Could not load stand texture for %s: %s" % [job, stand_path])
			failed_count += 1
		elif stand_tex.get_size() != Vector2(16, 96):
			push_error("FAILED: Invalid dimensions for stand texture %s: %s" % [job, str(stand_tex.get_size())])
			failed_count += 1
		else:
			verified_count += 1

		var walk_tex: Texture2D = load(walk_path) as Texture2D
		if walk_tex == null:
			push_error("FAILED: Could not load walk texture for %s: %s" % [job, walk_path])
			failed_count += 1
		elif walk_tex.get_width() <= 0 or walk_tex.get_height() <= 0:
			push_error("FAILED: Invalid dimensions for walk texture %s: %s" % [job, str(walk_tex.get_size())])
			failed_count += 1
		else:
			verified_count += 1

	failed_count += _verify_idle_frames()
	print("Verification summary: %d textures verified, %d errors." % [verified_count, failed_count])
	if failed_count > 0:
		push_error("TEST FAILED with %d errors" % failed_count)
		quit(1)
	else:
		print("--- Test Passed: All map sprite resources verified. ---")
		quit(0)


## 按真实 SpriteFrames 引用核对待机图集、帧顺序和切片坐标。
func _verify_idle_frames() -> int:
	var failures := 0
	var checked := 0
	for filename in DirAccess.get_files_at(FRAMES_DIR):
		if not filename.ends_with(".tres"):
			continue
		checked += 1
		var sprite_frames := load(FRAMES_DIR + filename) as SpriteFrames
		if sprite_frames == null or not sprite_frames.has_animation(&"idle") or sprite_frames.get_frame_count(&"idle") == 0:
			push_error("Missing idle animation in %s" % filename)
			failures += 1
			continue
		for index in range(sprite_frames.get_frame_count(&"idle")):
			var texture := sprite_frames.get_frame_texture(&"idle", index) as AtlasTexture
			var valid_standard := texture != null and texture.atlas != null \
				and texture.atlas.get_size() == Vector2(16, 96) \
				and texture.region in IDLE_REGIONS and texture.get_size() == Vector2(16, 32)
			var valid_wide := texture != null and texture.atlas != null \
				and texture.atlas.get_size() == Vector2(32, 96) \
				and texture.region in WIDE_IDLE_REGIONS and texture.get_size() == Vector2(32, 32)
			if not valid_standard and not valid_wide:
				push_error("Invalid idle frame %d in %s" % [index, filename])
				failures += 1
	print("Idle frame dimensions and slices verified for %d SpriteFrames resources." % checked)
	return failures
