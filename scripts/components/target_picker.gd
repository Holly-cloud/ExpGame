extends Node3D
## 索敌组件：塔现在用它，将来小兵可以直接复用（换参数即可）。
## 单位接口约定：在 "units" 组里，提供 get_team() -> int 与 is_alive() -> bool；
## 额外在 "minions" 组里的单位会被优先选中（MOBA 惯例：塔优先清兵）。
## 决策降频到 5 Hz（refresh_interval），不在每帧遍历。

const Team = preload("res://scripts/components/team.gd")

## 索敌半径（米）。
@export var aggro_range := 30.0
## 候选列表刷新间隔（秒）。0.2 = 每秒 5 次。
@export var refresh_interval := 0.2
## 视线检测层：只查 world(1)，墙会挡住视线。
@export_flags_3d_physics var sight_mask := 1

var _candidates: Array[Node] = []
var _cooldown := 0.0

func _process(delta: float) -> void:
	_cooldown -= delta
	if _cooldown > 0.0:
		return
	_cooldown = refresh_interval
	_candidates = get_tree().get_nodes_in_group("units")

## 从 from 点找一个可打的目标：优先小兵，其次玩家；超范围或没视线就不要。
func find_target(from: Vector3, my_team: int) -> Node3D:
	var best: Node3D = null
	var best_priority := 99
	for node in _candidates:
		# 小兵会自杀（死亡即移除），组里的节点可能已经失效，先判有效再转换
		if not is_instance_valid(node):
			continue
		var unit := node as Node3D
		if unit == null or not unit.has_method("is_alive"):
			continue
		if not unit.is_alive() or not Team.is_enemy(unit.get_team(), my_team):
			continue
		if from.distance_to(unit.global_position) > aggro_range:
			continue
		if not _has_sight(from, unit.global_position + Vector3(0.0, 0.6, 0.0)):
			continue
		var priority := 0 if unit.is_in_group("minions") else 1
		if priority < best_priority:
			best = unit
			best_priority = priority
	return best

## 从 from 到 to 打一条射线，途中被世界挡住 = 没视线（不隔墙打人）。
func _has_sight(from: Vector3, to: Vector3) -> bool:
	var query := PhysicsRayQueryParameters3D.create(from, to, sight_mask)
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	return hit.is_empty()
