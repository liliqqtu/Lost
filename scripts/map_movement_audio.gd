extends RefCounted

## 按职业的移动类型选用步行、骑马、重甲或飞行音效，并依当前步序轮播。

const FOOT := [
	&"res://assets/audio/se/map/150_footsteps_1.wav",
	&"res://assets/audio/se/map/151_footsteps_2.wav",
	&"res://assets/audio/se/map/152_footsteps_3.wav",
	&"res://assets/audio/se/map/153_footsteps_4.wav",
	&"res://assets/audio/se/map/154_footsteps_5.wav",
]
const HORSE := [
	&"res://assets/audio/se/map/155_horse_trot.wav",
	&"res://assets/audio/se/map/156_horse_trot_2.wav",
	&"res://assets/audio/se/map/157_horse_trot_3.wav",
	&"res://assets/audio/se/map/158_horse_trot_4.wav",
	&"res://assets/audio/se/map/159_horse_trot_5.wav",
]
const ARMOR := [
	&"res://assets/audio/se/map/160_armour_walk.wav",
	&"res://assets/audio/se/map/161_armour_walk_2.wav",
	&"res://assets/audio/se/map/162_armour_walk_3.wav",
	&"res://assets/audio/se/map/163_armour_walk_4.wav",
	&"res://assets/audio/se/map/164_armour_walk_5.wav",
	&"res://assets/audio/se/map/165_armour_walk_6.wav",
]
const FLIER := [
	&"res://assets/audio/se/map/166_pegasus_flying.wav",
	&"res://assets/audio/se/map/167_pegasus_flying_2.wav",
]


static func play_step(job: ClassData, step: int) -> void:
	var sounds := sounds_for(job)
	AudioManager.play_se(sounds[step % sounds.size()], 0.02, 0.14, -8.0)


static func sounds_for(job: ClassData) -> Array:
	if job != null:
		if job.has_trait(&"flier"):
			return FLIER
		if job.has_trait(&"armor"):
			return ARMOR
		if job.has_trait(&"cavalry"):
			return HORSE
	return FOOT
