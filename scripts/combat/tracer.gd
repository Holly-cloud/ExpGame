class_name TracerField
extends Node3D
## 弹道线可视化：监听 Events.tracer_requested，用一根很细的方条画 0.05 秒的线。
## 零资产依赖（不加载任何模型/材质文件），命中目标时偏红，打空偏白。

## 线条存在时长（秒）。太长会糊屏，0.05 左右刚好能看见一闪。
@export var lifetime := 0.05
## 线条粗细（米）。细一点才像弹道，太粗会像激光炮。
@export var thickness := 0.01
@export var hit_color := Color(1.0, 0.55, 0.35)
@export var miss_color := Color(0.85, 0.9, 1.0)

var _mesh_instance: MeshInstance3D
var _material: StandardMaterial3D
var _hide_at := 0.0

func _ready() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(1.0, 1.0, 1.0)

	_material = StandardMaterial3D.new()
	_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_material.albedo_color = miss_color

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.mesh = box
	_mesh_instance.material_override = _material
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mesh_instance.visible = false
	add_child(_mesh_instance)

	Events.tracer_requested.connect(_on_tracer_requested)

func _process(_delta: float) -> void:
	if _mesh_instance.visible and _now() >= _hide_at:
		_mesh_instance.visible = false

func _on_tracer_requested(from: Vector3, to: Vector3, hit: bool) -> void:
	var delta := to - from
	var length := delta.length()
	if length < 0.01:
		return

	# 方条的长轴是 Z：让 -Z 指向飞行方向，再把 Z 缩放成线段长度
	var dir := delta / length
	var up := Vector3.UP if absf(dir.dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
	_mesh_instance.global_transform = Transform3D(Basis.looking_at(dir, up), (from + to) * 0.5)
	_mesh_instance.scale = Vector3(thickness, thickness, length)

	_material.albedo_color = hit_color if hit else miss_color
	_mesh_instance.visible = true
	_hide_at = _now() + lifetime

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
