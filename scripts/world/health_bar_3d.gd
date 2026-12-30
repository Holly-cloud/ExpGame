class_name HealthBar3D
extends Node3D
## 世界空间血条：两块永远面向相机的方块（底板 + 血量），用于塔和水晶。
## 零资产：方块用 BoxMesh 现造，材质用无光照 + billboard，不依赖任何贴图。

## 血条宽度（米）。塔 3m 够显眼，水晶可以再大一点。
@export var width := 3.0
@export var height := 0.22
@export var fill_color := Color(0.35, 0.85, 0.45)
@export var background_color := Color(0.06, 0.07, 0.09, 0.85)

var _fill: MeshInstance3D
var _fill_width := 1.0
var _ratio := 1.0

func _ready() -> void:
	_add_bar(width, height, background_color, 0.0)
	_fill = _add_bar(width, height, fill_color, 0.02)
	_setup_material(_fill, fill_color)
	_fill_width = width
	set_ratio(_ratio)

## 0~1。低于 30% 自动变红。
func set_ratio(ratio: float) -> void:
	_ratio = clampf(ratio, 0.0, 1.0)
	if _fill == null:
		return
	# 从左端往右缩：X 按比例压扁，再把中心往左挪半个缺口
	_fill.scale = Vector3(maxf(_ratio, 0.001), 1.0, 1.0)
	_fill.position.x = -_fill_width * (1.0 - _ratio) * 0.5
	_setup_material(_fill, Color(0.92, 0.3, 0.25) if _ratio <= 0.3 else fill_color)

## 当前血量比例（0~1）。
func ratio() -> float:
	return _ratio

func _add_bar(bar_width: float, bar_height: float, color: Color, z_offset: float) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3(bar_width, bar_height, 0.06)
	var mesh := MeshInstance3D.new()
	mesh.mesh = box
	mesh.position = Vector3(0.0, 0.0, z_offset)
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_setup_material(mesh, color)
	add_child(mesh)
	return mesh

func _setup_material(mesh: MeshInstance3D, color: Color) -> void:
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	material.albedo_color = color
	mesh.material_override = material
