extends Node3D
## 灰盒地图：用一张数据表拼出三条走廊 + 三道横廊 + 两个基地，全部是长方体。
## 改地图 = 改下面的数字（区间中心 + 尺寸），不用在编辑器里一个个拖。
## 地图尺度取自《MVP 玩法设计稿》3.1 节：120m(宽 X) × 150m(长 Z)。

const MAP_SIZE := Vector2(120.0, 150.0)
## 三条走廊的中心 X。走廊净宽 = LANE_WIDTH。
const LANE_X := [30.0, 60.0, 90.0]
const LANE_WIDTH := 12.0
const WALL_HEIGHT := 3.0

## 三路互通的横向走廊（全宽可走），用 Z 区间 [起, 止] 表示。
const CROSS_ZONES := [Vector2(20.0, 32.0), Vector2(69.0, 81.0), Vector2(118.0, 130.0)]
## 中路距离刻度：从己方水晶（Z=10）往北每 10 米画一条亮线，方便目测"这一枪多少米"。
const RANGE_MARK_DISTANCES := [10.0, 20.0, 30.0, 40.0, 50.0, 60.0]
const RANGE_MARK_ORIGIN_Z := 10.0
## 被墙挡住的 Z 区间：基地与横廊之外的部分。
const BLOCKED_Z := [Vector2(15.0, 20.0), Vector2(32.0, 69.0), Vector2(81.0, 118.0), Vector2(130.0, 135.0)]
## 被墙挡住的 X 区间：三条走廊之间的侧翼（不可通行、无野区）。
const BLOCKED_X := [Vector2(0.0, 24.0), Vector2(36.0, 54.0), Vector2(66.0, 84.0), Vector2(96.0, 120.0)]

const FLOOR_MAT := preload("res://assets/materials/gray_floor.tres")
const WALL_MAT := preload("res://assets/materials/gray_wall.tres")
const LANE_MAT := preload("res://assets/materials/lane_strip.tres")
const MARK_MAT := preload("res://assets/materials/range_mark.tres")
const BLUE_BASE_MAT := preload("res://assets/materials/base_blue.tres")
const RED_BASE_MAT := preload("res://assets/materials/base_red.tres")

func _ready() -> void:
	_build_floor()
	_build_walls()
	_build_ground_marks()

func _build_floor() -> void:
	var center := Vector3(MAP_SIZE.x * 0.5, -0.25, MAP_SIZE.y * 0.5)
	_add_box("Ground", center, Vector3(MAP_SIZE.x, 0.5, MAP_SIZE.y), FLOOR_MAT, true)

## 侧翼全部用 3 米高的墙封死：玩家不能从走廊外绕到塔后或基地。
func _build_walls() -> void:
	for z_range in BLOCKED_Z:
		for x_range in BLOCKED_X:
			var size := Vector3(x_range.y - x_range.x, WALL_HEIGHT, z_range.y - z_range.x)
			var center := Vector3(
				(x_range.x + x_range.y) * 0.5,
				WALL_HEIGHT * 0.5,
				(z_range.x + z_range.y) * 0.5
			)
			_add_box("Wall_%d_%d" % [int(center.x), int(center.z)], center, size, WALL_MAT, true)

## 地面贴片（纯视觉、无碰撞）：三条走廊 + 两个基地，用来一眼分辨位置。
func _build_ground_marks() -> void:
	for lane_x in LANE_X:
		_add_box(
			"LaneMark_%d" % int(lane_x),
			Vector3(lane_x, 0.012, MAP_SIZE.y * 0.5),
			Vector3(LANE_WIDTH, 0.02, MAP_SIZE.y),
			LANE_MAT, false
		)
	_add_box("BaseMark_Blue", Vector3(MAP_SIZE.x * 0.5, 0.014, 7.5), Vector3(MAP_SIZE.x, 0.02, 15.0), BLUE_BASE_MAT, false)
	_add_box("BaseMark_Red", Vector3(MAP_SIZE.x * 0.5, 0.014, MAP_SIZE.y - 7.5), Vector3(MAP_SIZE.x, 0.02, 15.0), RED_BASE_MAT, false)

	# 中路 10m 距离刻度（视觉，无碰撞）
	var mid_x: float = LANE_X[1]
	for distance in RANGE_MARK_DISTANCES:
		_add_box(
			"RangeMark_%dm" % int(distance),
			Vector3(mid_x, 0.016, RANGE_MARK_ORIGIN_Z + distance),
			Vector3(LANE_WIDTH, 0.02, 0.2),
			MARK_MAT, false
		)

## 生成一个长方体：StaticBody3D(碰撞) + MeshInstance3D(显示)。
## with_collision = false 时只做视觉贴片，不产生碰撞。
func _add_box(node_name: String, center: Vector3, box_size: Vector3, material: Material, with_collision: bool) -> void:
	var mesh_instance := MeshInstance3D.new()
	var box_mesh := BoxMesh.new()
	box_mesh.size = box_size
	mesh_instance.mesh = box_mesh
	mesh_instance.material_override = material
	mesh_instance.name = "Mesh"

	if not with_collision:
		var visual := Node3D.new()
		visual.name = node_name
		visual.position = center
		visual.add_child(mesh_instance)
		add_child(visual)
		return

	var body := StaticBody3D.new()
	body.name = node_name
	body.position = center
	body.collision_layer = 1   # world 层
	body.collision_mask = 0
	body.add_child(mesh_instance)

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = box_size
	shape.shape = box_shape
	body.add_child(shape)
	add_child(body)
