extends StaticBody3D
## 防御塔：静止不动，索敌（优先小兵、其次玩家）→ 30m 内每 1.2 秒打 150 伤害。
## 被摧毁后停止攻击、保留残骸、不复活。
## 摧毁判定交给通用 Health 组件，水晶解锁由 GameState 按「该路双塔全毁」计算。

const Team = preload("res://scripts/components/team.gd")
const Health = preload("res://scripts/components/health.gd")
const DamageReceiver = preload("res://scripts/components/damage_receiver.gd")
const TargetPicker = preload("res://scripts/components/target_picker.gd")
const HealthBar3D = preload("res://scripts/world/health_bar_3d.gd")

const DAMAGE_RECEIVER_LAYER := 16
## 阵营色：整座塔（基座 / 塔身 / 塔顶 / 地面底座）都染成这一色，塔顶和底座还带自发光，
## 远远一看就知道是哪边的塔。
const BLUE_COLOR := Color(0.24, 0.5, 1.0)
const RED_COLOR := Color(1.0, 0.28, 0.22)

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
@onready var damage_receiver: DamageReceiver = $DamageReceiver
@onready var selector: TargetPicker = $TargetPicker
@onready var bar: HealthBar3D = $HealthBar
@onready var base_part: MeshInstance3D = $Base
@onready var shaft: MeshInstance3D = $Shaft
@onready var top: MeshInstance3D = $Top
@onready var pad: MeshInstance3D = $Pad

## 只读缓存：当前锁定的目标名字 / 阵营（F4 调试面板读，不改索敌逻辑）。
var target_name := ""
var target_team := -1

var _destroyed := false
var _next_shot := 0.0

func _ready() -> void:
	add_to_group("towers")
	damage_receiver.team = team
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

## 挨打入口（小兵 / 玩家通用，签名和玩家、小兵一致）：交给自己的 DamageReceiver 判阵营。
func take_hit(amount: float, _from_position: Vector3 = Vector3.INF, source: Node = null) -> void:
	if not is_alive():
		return
	damage_receiver.take_damage(amount, source)

func _physics_process(_delta: float) -> void:
	if not is_alive():
		return
	var target := selector.find_target(_muzzle(), team)
	_cache_target(target)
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

## 记下当前目标给调试面板看；目标没了就清空，避免显示已经死掉的单位。
func _cache_target(target: Node3D) -> void:
	if target == null or not is_instance_valid(target):
		target_name = ""
		target_team = -1
		return
	target_name = String(target.name)
	target_team = target.get_team() if target.has_method("get_team") else -1

func _on_health_changed(current: float, maximum: float) -> void:
	bar.set_ratio(0.0 if maximum <= 0.0 else current / maximum)

func _on_died(_source: Node) -> void:
	_destroyed = true
	target_name = ""
	target_team = -1
	bar.visible = false
	damage_receiver.set_deferred("collision_layer", 0)
	# 残骸：变暗一点，仍然挡路
	_tint(Color(0.22, 0.22, 0.24))
	Events.unit_died.emit(self, team)
	GameState.notify_tower_destroyed(self)

## 塔顶炮口的全局坐标（射线起点 / 弹道线起点）。
func _muzzle() -> Vector3:
	return global_position + Vector3(0.0, 4.2, 0.0)

func _tint(color: Color) -> void:
	_paint(base_part, color.darkened(0.3))
	_paint(shaft, color)
	_paint(top, color, true)
	_paint(pad, color, true)

## 给一块网格上色。glow = 自发光，塔顶和地面底座用它，远处也能看出阵营。
func _paint(mesh_instance: MeshInstance3D, color: Color, glow := false) -> void:
	var source := mesh_instance.material_override as StandardMaterial3D
	var material := source.duplicate() as StandardMaterial3D if source != null else StandardMaterial3D.new()
	material.albedo_color = color
	if glow:
		material.emission_enabled = true
		material.emission = color
		material.emission_energy_multiplier = 0.6
	mesh_instance.material_override = material

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
