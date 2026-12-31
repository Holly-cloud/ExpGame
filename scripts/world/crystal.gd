extends StaticBody3D
## 基地水晶：6000 血，默认无敌；自己阵营某一路的双塔全毁后才解锁（可被打）。
## 被摧毁 → 走 GameState 的胜负判定。

const Team = preload("res://scripts/components/team.gd")
const Health = preload("res://scripts/components/health.gd")
const DamageReceiver = preload("res://scripts/components/damage_receiver.gd")
const HealthBar3D = preload("res://scripts/world/health_bar_3d.gd")

const BLUE_COLOR := Color(0.35, 0.65, 1.0)
const RED_COLOR := Color(1.0, 0.42, 0.38)

## 所属阵营，见 Team。
@export var team: int = Team.BLUE

@onready var health: Health = $Health
@onready var damage_receiver: DamageReceiver = $DamageReceiver
@onready var bar: HealthBar3D = $HealthBar
@onready var core: MeshInstance3D = $Core

var _destroyed := false
var _protected := true

func _ready() -> void:
	add_to_group("crystals")
	damage_receiver.team = team
	health.changed.connect(_on_health_changed)
	health.died.connect(_on_died)
	bar.set_ratio(1.0)
	_tint(BLUE_COLOR if team == Team.BLUE else RED_COLOR)
	GameState.register_crystal(self)
	set_protected(not GameState.is_crystal_unlocked(team))

func is_alive() -> bool:
	return not _destroyed and health.is_alive()

func get_team() -> int:
	return team

func is_protected() -> bool:
	return _protected

## 无敌开关：解锁前打上去不掉血，只会给 HUD 一个提示。
func set_protected(value: bool) -> void:
	if _protected == value:
		health.invulnerable = value
		return
	_protected = value
	health.invulnerable = value
	var base := BLUE_COLOR if team == Team.BLUE else RED_COLOR
	_tint(base.darkened(0.45) if value else base)
	if not value:
		Events.crystal_unlocked.emit(team)

func _on_health_changed(current: float, maximum: float) -> void:
	bar.set_ratio(0.0 if maximum <= 0.0 else current / maximum)

func _on_died(_source: Node) -> void:
	_destroyed = true
	bar.visible = false
	damage_receiver.set_deferred("collision_layer", 0)
	core.visible = false
	Events.unit_died.emit(self, team)
	GameState.notify_crystal_destroyed(self)

func _tint(color: Color) -> void:
	var source := core.material_override as StandardMaterial3D
	var material := source.duplicate() as StandardMaterial3D if source != null else StandardMaterial3D.new()
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 0.6
	core.material_override = material
