extends CharacterBody3D
## 小兵（Minion）：沿本路推进，遇敌停下打。
## 索敌契约：在 units 组 + get_team() + is_alive()；额外在 minions 组，塔会优先打小兵。
## 目标优先级：敌方小兵 > 敌方塔 > 玩家（设计稿的"被玩家打了转火"没做，见 DEVELOPMENT.md）。
## 没有目标就沿本路中线继续走，到敌方基地门口停下。死亡直接移除，不给金币/经验。

const Team = preload("res://scripts/components/team.gd")
const Health = preload("res://scripts/components/health.gd")
const DamageReceiver = preload("res://scripts/components/damage_receiver.gd")
const MinionStats = preload("res://scripts/actors/minion_stats.gd")
const HealthBar3D = preload("res://scripts/world/health_bar_3d.gd")

## 物理层：蓝兵在第 3 层（4），红兵在第 4 层（8）。
## 小兵不参与任何碰撞（mask = 0）：它们只沿本路直线走，绕塔寻路这版不做，
## 所以宁可让它从塔身穿过，也不要被自家塔卡在路口。
const LAYER_BLUE := 4
const LAYER_RED := 8
const BLUE_COLOR := Color(0.35, 0.62, 1.0)
const RED_COLOR := Color(0.95, 0.45, 0.35)
## 找目标的范围（设计稿：15m 内找敌方小兵；塔也在这个范围内被发现）。
const SIGHT_RANGE := 15.0
## 索敌刷新间隔（秒），不用每帧遍历全场景。
const SCAN_INTERVAL := 0.2

## 兵种数值，见 resources/minions/。
@export var stats: MinionStats
## 所属阵营，见 Team。
@export var team: int = Team.BLUE
## 本路的 X（30 / 60 / 90），由刷兵器写进来。
@export var lane_x := 60.0
## 走到这个 Z 就停（敌方基地平台边缘：小兵不进基地）。
@export var goal_z := 132.0

## 当前目标（没目标就是 null）。公开给测试与调试看。
var target: Node3D = null
## 只读缓存：当前目标的名字 / 阵营（F4 调试面板读）。
var target_name := ""
var target_team := -1

@onready var health: Health = $Health
@onready var damage_receiver: DamageReceiver = $DamageReceiver
@onready var mesh: MeshInstance3D = $MeshInstance3D
@onready var bar: HealthBar3D = $HealthBar

var _destroyed := false
var _scan_left := 0.0
var _next_attack := 0.0

func _ready() -> void:
	add_to_group("units")
	add_to_group("minions")
	collision_layer = LAYER_BLUE if team == Team.BLUE else LAYER_RED
	collision_mask = 0
	damage_receiver.team = team
	if stats != null:
		health.max_hp = stats.max_hp
		health.reset()
		_tint()
	health.died.connect(_on_died)
	health.changed.connect(_on_health_changed)
	bar.set_ratio(1.0)

func get_team() -> int:
	return team

func is_alive() -> bool:
	return not _destroyed and health.is_alive()

func _physics_process(delta: float) -> void:
	if not is_alive() or stats == null:
		return
	_scan_left -= delta
	if _scan_left <= 0.0:
		_scan_left = SCAN_INTERVAL
		target = _pick_target()
		_cache_target()

	if target != null:
		var distance := global_position.distance_to(target.global_position)
		if distance <= stats.attack_range:
			_stand_still()
			_attack_if_ready()
			return
		if distance <= SIGHT_RANGE:
			_walk_to(target.global_position, delta)
			return
	# 没目标（或目标跑远了）：继续沿本路推进
	_advance(delta)

## 挨打：塔 / 其他小兵 / 玩家的近战都走这里，交给自己的 DamageReceiver 判阵营与免伤。
func take_hit(amount: float, _from_position: Vector3 = Vector3.INF, source: Node = null) -> void:
	if not is_alive():
		return
	damage_receiver.take_damage(amount, source)

## 优先级：敌方小兵(0) > 敌方塔(1) > 玩家(2)；同级取最近。
func _pick_target() -> Node3D:
	var best: Node3D = null
	var best_rank := 99
	var best_distance := INF
	for group in ["units", "towers"]:
		for node in get_tree().get_nodes_in_group(group):
			if not is_instance_valid(node):
				continue
			var unit := node as Node3D
			if unit == null or unit == self:
				continue
			if not unit.has_method("is_alive") or not unit.is_alive():
				continue
			if not unit.has_method("get_team") or not Team.is_enemy(unit.get_team(), team):
				continue
			var distance := global_position.distance_to(unit.global_position)
			if distance > SIGHT_RANGE:
				continue
			var rank := 2
			if unit.is_in_group("towers"):
				rank = 1
			elif unit.is_in_group("minions"):
				rank = 0
			if rank < best_rank or (rank == best_rank and distance < best_distance):
				best = unit
				best_rank = rank
				best_distance = distance
	return best

## 目标没了/目标死了都清空，面板不会显示已经消失的单位。
func _cache_target() -> void:
	if target == null or not is_instance_valid(target) or not target.has_method("is_alive") or not target.is_alive():
		target = null
		target_name = ""
		target_team = -1
		return
	target_name = String(target.name)
	target_team = target.get_team() if target.has_method("get_team") else -1

func _attack_if_ready() -> void:
	if target == null or _now() < _next_attack:
		return
	_next_attack = _now() + stats.attack_interval
	var amount := stats.damage
	if target.is_in_group("towers"):
		# 塔有结构减伤：设计稿要求小兵对塔伤害 ×0.5
		amount *= stats.structure_damage_scale
	if target.has_method("take_hit"):
		target.take_hit(amount, global_position, self)

func _advance(delta: float) -> void:
	var left := goal_z - global_position.z
	velocity.x = 0.0
	velocity.y = 0.0
	velocity.z = 0.0 if absf(left) < 0.6 else signf(left) * stats.move_speed
	move_and_slide()
	# 被碰撞挤歪了就慢慢拉回本路中心线
	global_position.x = move_toward(global_position.x, lane_x, 6.0 * delta)

func _walk_to(point: Vector3, delta: float) -> void:
	var direction := point - global_position
	direction.y = 0.0
	if direction.length() < 0.05:
		_stand_still()
		return
	direction = direction.normalized()
	velocity.x = direction.x * stats.move_speed
	velocity.z = direction.z * stats.move_speed
	velocity.y = 0.0
	move_and_slide()
	global_position.x = move_toward(global_position.x, lane_x, 6.0 * delta)

func _stand_still() -> void:
	velocity = Vector3.ZERO
	move_and_slide()

## 血条跟着血量走（低血自动变红由血条组件自己处理）。
func _on_health_changed(current: float, maximum: float) -> void:
	bar.set_ratio(0.0 if maximum <= 0.0 else current / maximum)

func _on_died(_source: Node) -> void:
	_destroyed = true
	velocity = Vector3.ZERO
	Events.unit_died.emit(self, team)
	queue_free()

func _tint() -> void:
	var source := mesh.get_active_material(0) as StandardMaterial3D
	var material := source.duplicate() as StandardMaterial3D if source != null else StandardMaterial3D.new()
	material.albedo_color = BLUE_COLOR if team == Team.BLUE else RED_COLOR
	mesh.material_override = material
	if stats.body_height > 0.0:
		var scale_factor := stats.body_height / 1.6
		mesh.scale = Vector3(scale_factor, scale_factor, scale_factor)

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
