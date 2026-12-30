class_name Tower
extends StaticBody3D
## 防御塔：静止不动，索敌（优先小兵、其次玩家）→ 30m 内每 1.2 秒打 150 伤害。
## 被摧毁后停止攻击、保留残骸、不复活。
## 摧毁判定交给通用 Health 组件，水晶解锁由 GameState 按「该路双塔全毁」计算。

const HITBOX_LAYER := 16
const BLUE_COLOR := Color(0.32, 0.56, 0.95)
const RED_COLOR := Color(0.86, 0.33, 0.30)

## 所属阵营，见 Team。
@export var team: int = Team.RED
## 所在路：0 上 / 1 中 / 2 下。只用于水晶解锁判定。
@export var lane := 1
## 每发伤害。
@export var attack_damage := 150.0
## 两发间隔（秒）。
@export var attack_interval := 1.2
## 射程（米），同时决定索敌半径。
@export var attack_range := 30.0

@onready var health: Health = $Health
@onready var hitbox: Hitbox = $Hitbox
@onready var selector: TargetSelector = $TargetSelector
@onready var bar: HealthBar3D = $HealthBar
@onready var shaft: MeshInstance3D = $Shaft
@onready var top: MeshInstance3D = $Top

var _destroyed := false
var _next_shot := 0.0

func _ready() -> void:
	add_to_group("towers")
	hitbox.team = team
	selector.aggro_range = attack_range
	_tint(BLUE_COLOR if team == Team.BLUE else RED_COLOR)
	health.changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	bar.set_ratio(1.0)
	GameState.register_tower(self)

func is_alive() -> bool:
	return not _destroyed and health.is_alive()

func get_team() -> int:
	return team

func _physics_process(_delta: float) -> void:
	if not is_alive():
		return
	var target := selector.find_target(_muzzle(), team)
	if target == null or _now() < _next_shot:
		return
	_next_shot = _now() + attack_interval
	_shoot(target)

## 开火：画一条弹道线（复用玩家的 tracer），并把伤害交给目标自己的 take_hit。
func _shoot(target: Node3D) -> void:
	var from := _muzzle()
	var to := target.global_position + Vector3(0.0, 0.8, 0.0)
	Events.tracer_requested.emit(from, to, true)
	if target.has_method("take_hit"):
		target.take_hit(attack_damage, global_position)

func _on_health_changed(current: float, maximum: float) -> void:
	bar.set_ratio(0.0 if maximum <= 0.0 else current / maximum)

func _on_died(_source: Node) -> void:
	_destroyed = true
	bar.visible = false
	hitbox.set_deferred("collision_layer", 0)
	# 残骸：变暗一点，仍然挡路
	_tint(Color(0.22, 0.22, 0.24))
	Events.unit_died.emit(self, team)
	GameState.notify_tower_destroyed(self)

## 塔顶炮口的全局坐标（射线起点 / 弹道线起点）。
func _muzzle() -> Vector3:
	return global_position + Vector3(0.0, 4.2, 0.0)

func _tint(color: Color) -> void:
	for node in [shaft, top]:
		var source := node.material_override as StandardMaterial3D
		var material := source.duplicate() as StandardMaterial3D if source != null else StandardMaterial3D.new()
		material.albedo_color = color
		node.material_override = material

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
