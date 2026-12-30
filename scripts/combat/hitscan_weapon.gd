class_name HitscanWeapon
extends Node3D
## 瞬时射线武器（hitscan）。挂在 Camera3D 下面使用。
## 关键点：射线起点用相机而不是枪口，保证"准星指哪打哪"。
## 只查 world + hitbox 两层，命中后由 Hitbox 自己处理伤害与阵营，本脚本不认识任何单位类型。

signal ammo_changed(current: int, size: int)

## 武器数值资源（resources/weapons/rifle.tres）。检查器里换资源即可换枪。
@export var stats: WeaponStats
## 射线检测层：world(1) + hitbox(5=16) = 17。
@export_flags_3d_physics var hit_mask: int = 1 | 16
## 弹道线的起点相对相机的位置（右手下方一点）。射线本身仍从相机中心发出，
## 保证"准星指哪打哪"；弹道线错开一点只是为了看得见。
@export var muzzle_offset := Vector3(0.25, -0.2, -0.6)

## 弹匣内剩余子弹。
var ammo := 0

var _camera: Camera3D
var _next_fire_at := 0.0
var _reload_ends_at := 0.0

func _ready() -> void:
	_camera = get_parent() as Camera3D
	if _camera == null:
		push_error("HitscanWeapon 必须挂在 Camera3D 下（射线起点用相机位置）")
	if stats == null:
		push_error("HitscanWeapon 没有配置 WeaponStats")
		return
	ammo = stats.mag_size
	ammo_changed.emit(ammo, stats.mag_size)

## 扣一次扳机。射速、弹药、换弹都在这里拦住，调用方可以每帧无脑调用。
func try_fire() -> void:
	if stats == null or is_reloading():
		return
	if _now() < _next_fire_at:
		return
	if ammo <= 0:
		start_reload()
		return

	_next_fire_at = _now() + stats.fire_interval()
	ammo -= 1
	_shoot()
	ammo_changed.emit(ammo, stats.mag_size)
	if ammo == 0:
		start_reload()

func start_reload() -> void:
	if stats == null or is_reloading() or ammo == stats.mag_size:
		return
	_reload_ends_at = _now() + stats.reload_time

func is_reloading() -> bool:
	return stats != null and _now() < _reload_ends_at

func _physics_process(_delta: float) -> void:
	# 换弹结束：弹匣补满
	if _reload_ends_at > 0.0 and not is_reloading():
		_reload_ends_at = 0.0
		ammo = stats.mag_size
		ammo_changed.emit(ammo, stats.mag_size)

## 真正开一枪：从相机射一条射线，命中 Hitbox 就造成伤害，无论如何画一条弹道线。
func _shoot() -> void:
	var from := _camera.global_position
	var dir := _spread_direction(-_camera.global_basis.z)
	var to := from + dir * stats.half_damage_range

	var query := PhysicsRayQueryParameters3D.create(from, to, hit_mask)
	query.collide_with_areas = true          # Hitbox 是 Area3D，必须打开
	query.collide_with_bodies = true         # 墙 / 地面在 body 上
	query.exclude = _exclude_rids()

	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end_point := to
	var hit_target := false
	if not hit.is_empty():
		end_point = hit.position
		var hitbox := hit.collider as Hitbox
		if hitbox != null:
			var damage := stats.damage_at_distance(from.distance_to(hit.position))
			if damage > 0.0:
				hitbox.take_damage(damage, owner)
				hit_target = true

	Events.tracer_requested.emit(_camera.to_global(muzzle_offset), end_point, hit_target)
	Events.hit_confirmed.emit(hit_target)

## 在锥角内随机扰动方向，模拟散布。
func _spread_direction(base_dir: Vector3) -> Vector3:
	if stats.spread_deg <= 0.0:
		return base_dir
	var spread := deg_to_rad(stats.spread_deg)
	var dir := base_dir.rotated(_camera.global_basis.x, randf_range(-spread, spread))
	dir = dir.rotated(_camera.global_basis.y, randf_range(-spread, spread))
	return dir.normalized()

## 排除玩家自己的物理体，避免"开枪打到自己脚下"。
func _exclude_rids() -> Array[RID]:
	var rids: Array[RID] = []
	var body := owner as CollisionObject3D
	if body != null:
		rids.append(body.get_rid())
	return rids

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
