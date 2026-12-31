extends CharacterBody3D
## 小兵（Minion）：沿本路直线推进到敌方基地门口。
## 索敌契约：在 units 组 + get_team() + is_alive()；额外在 minions 组，塔会优先打小兵。
## 只管走路：遇见谁、打谁在下一步加。

const Team = preload("res://scripts/components/team.gd")
const Health = preload("res://scripts/components/health.gd")
const DamageReceiver = preload("res://scripts/components/damage_receiver.gd")
const MinionStats = preload("res://scripts/actors/minion_stats.gd")

## 物理层：蓝兵在第 3 层（4），红兵在第 4 层（8）。只和世界（第 1 层）碰撞，
## 这样小兵之间不会互相卡死，也不会把玩家顶开。
const LAYER_BLUE := 4
const LAYER_RED := 8

const BLUE_COLOR := Color(0.35, 0.62, 1.0)
const RED_COLOR := Color(0.95, 0.45, 0.35)

## 兵种数值，见 resources/minions/。
@export var stats: MinionStats
## 所属阵营，见 Team。
@export var team: int = Team.BLUE
## 本路的 X（30 / 60 / 90），由刷兵器写进来。
@export var lane_x := 60.0
## 走到这个 Z 就停（敌方基地平台边缘：小兵不进基地）。
@export var goal_z := 132.0

@onready var health: Health = $Health
@onready var damage_receiver: DamageReceiver = $DamageReceiver
@onready var mesh: MeshInstance3D = $MeshInstance3D

var _destroyed := false

func _ready() -> void:
	add_to_group("units")
	add_to_group("minions")
	collision_layer = LAYER_BLUE if team == Team.BLUE else LAYER_RED
	collision_mask = 1
	damage_receiver.team = team
	if stats != null:
		health.max_hp = stats.max_hp
		health.reset()
		_tint()
	health.died.connect(_on_died)

func get_team() -> int:
	return team

func is_alive() -> bool:
	return not _destroyed and health.is_alive()

func _physics_process(delta: float) -> void:
	if not is_alive() or stats == null:
		return
	var left := goal_z - global_position.z
	velocity.x = 0.0
	velocity.y = -1.0
	velocity.z = 0.0 if absf(left) < 0.6 else signf(left) * stats.move_speed
	move_and_slide()
	# 被碰撞挤歪了就慢慢拉回本路中心线
	global_position.x = move_toward(global_position.x, lane_x, 6.0 * delta)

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
