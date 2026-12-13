extends RefCounted

## 保存「存锋」在一场交战内的触发状态。主动剑击命中后，承受下一次满足条件的反击时消耗保护。

const DAMAGE_REDUCTION := 3
const SKILL_ID := &"keep_edge"

var _initiator: Unit
var _skill: Skill
var _armed := false
var _spent := false


func _init(initiator: Unit) -> void:
	_initiator = initiator
	if _initiator == null:
		return
	for skill in _initiator.get_all_active_skills():
		if skill != null and skill.skill_id == SKILL_ID:
			_skill = skill
			break


func record_hit(attacker: Unit, weapon: Weapon) -> void:
	if _skill != null and not _spent and attacker == _initiator \
			and weapon != null and weapon.weapon_type == Weapon.WeaponType.SWORD:
		_armed = true


func consume_counter_guard(attacker: Unit, defender: Unit) -> Skill:
	if not _armed or _spent or attacker == _initiator or defender != _initiator:
		return null
	_armed = false
	_spent = true
	return _skill
