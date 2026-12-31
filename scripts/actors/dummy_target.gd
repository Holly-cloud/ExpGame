extends StaticBody3D
## 灰盒靶子：站着不动挨打，用来验证"准星指哪打哪"。
## 受击闪白 + 击毁后 2 秒自动复位，方便连续测试。

const Health = preload("res://scripts/components/health.gd")
const DamageReceiver = preload("res://scripts/components/damage_receiver.gd")

## damage_receiver 所在的物理层（第 5 层 = 值 16），死亡时摘掉，复位时放回。
const DAMAGE_RECEIVER_LAYER := 16

## 被击毁后多久复位（秒）。
@export var respawn_delay := 2.0
## 受击闪白时长（秒）。太短会看不见，0.12 左右刚好能感知到一下。
@export var flash_time := 0.12

@onready var health: Health = $Health
@onready var damage_receiver: DamageReceiver = $DamageReceiver
@onready var mesh: MeshInstance3D = $MeshInstance3D

var _material: StandardMaterial3D
var _base_color := Color.WHITE
var _flash_token := 0

func _ready() -> void:
	# HUD 靠这个组识别"训练靶"，不需要认识脚本类型
	add_to_group("dummies")
	# 复制一份材质，避免改颜色时把其它靶子一起改了
	var source := mesh.get_active_material(0) as StandardMaterial3D
	if source != null:
		_material = source.duplicate()
		mesh.material_override = _material
		_base_color = _material.albedo_color

	health.changed.connect(_on_health_changed)
	health.died.connect(_on_died)

func _on_health_changed(_current: float, _maximum: float) -> void:
	_flash()

func _on_died(_source: Node) -> void:
	Events.unit_died.emit(self, damage_receiver.team)
	_set_active(false)
	await get_tree().create_timer(respawn_delay).timeout
	health.reset()
	_set_active(true)

## 受击闪白：用递增 token 保证连续命中时不会被旧的定时器提前还原。
func _flash() -> void:
	if _material == null:
		return
	_flash_token += 1
	var token := _flash_token
	_material.albedo_color = Color.WHITE
	await get_tree().create_timer(flash_time).timeout
	if token == _flash_token:
		_material.albedo_color = _base_color

## 死亡 = 隐藏模型 + 从射线检测层摘掉（不删节点，2 秒后再放回来）。
func _set_active(active: bool) -> void:
	mesh.visible = active
	damage_receiver.set_deferred("collision_layer", DAMAGE_RECEIVER_LAYER if active else 0)
