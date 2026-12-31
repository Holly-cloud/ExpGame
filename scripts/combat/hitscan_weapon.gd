extends Node3D
## 瞬时射线武器（hitscan）。挂在 Camera3D 下面使用。
## 关键点：射线起点用相机而不是枪口，保证"准星指哪打哪"。
## 只查 world + hitbox 两层，命中后由 Hitbox 自己处理伤害与阵营，本脚本不认识任何单位类型。
## 手感：连射越打越散，停火自动收回（扩散值只存在这里，HUD 通过 Events 收播）。

const Hitbox = preload("res://scripts/components/hitbox.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")

## 真正打出一发时发出（玩家控制器拿它做后坐力）。
signal fired(spread_deg: float)
signal ammo_changed(current: int, size: int)

## 武器数值资源（resources/weapons/rifle.tres）。检查器里换资源即可换枪。
@export var stats: WeaponStats
## 射线检测层：world(1) + hitbox(5=16) = 17。
@export_flags_3d_physics var hit_mask: int = 1 | 16
## 弹道线的起点相对相机的位置（右手下方一点）。射线本身仍从相机中心发出，
## 保证"准星指哪打哪"；弹道线错开一点只是为了看得见。
@export var muzzle_offset := Vector3(0.25, -0.2, -0.6)
## 准星目标探测间隔（秒）。只为 HUD 显示敌我，10 Hz 足够，不用每帧打射线。
@export var aim_probe_interval := 0.1

## 弹匣内剩余子弹。
var ammo := 0

var _camera: Camera3D
var _next_fire_at := 0.0
var _reload_ends_at := 0.0
var _aim_left := 0.0
## 当前连射扩散（度），停火时按 bloom_recover_per_sec 回落。
var _bloom := 0.0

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
	fired.emit(current_spread_deg())
	ammo_changed.emit(ammo, stats.mag_size)
	if ammo == 0:
		start_reload()

func start_reload() -> void:
	if stats == null or is_reloading() or ammo == stats.mag_size:
		return
	_reload_ends_at = _now() + stats.reload_time
	Events.reload_started.emit(stats.reload_time)

func is_reloading() -> bool:
	return stats != null and _now() < _reload_ends_at

## 换弹进度 0~1（没在换弹时为 -1，HUD 用）。
func reload_progress() -> float:
	if not is_reloading():
		return -1.0
	return 1.0 - (_reload_ends_at - _now()) / stats.reload_time

## 当前总散布角（度）：基础散布 + 连射扩散。
func current_spread_deg() -> float:
	return 0.0 if stats == null else stats.spread_deg + _bloom

## 复活时把弹匣补满（不播换弹动画）。
func refill() -> void:
	if stats == null:
		return
	_reload_ends_at = 0.0
	_bloom = 0.0
	ammo = stats.mag_size
	ammo_changed.emit(ammo, stats.mag_size)
	Events.reload_finished.emit()
	Events.spread_changed.emit(current_spread_deg())

func _physics_process(delta: float) -> void:
	# 换弹结束：弹匣补满
	if _reload_ends_at > 0.0 and not is_reloading():
		_reload_ends_at = 0.0
		ammo = stats.mag_size
		ammo_changed.emit(ammo, stats.mag_size)
		Events.reload_finished.emit()

	# 连射扩散回落
	if stats != null and _bloom > 0.0:
		_bloom = maxf(_bloom - stats.bloom_recover_per_sec * delta, 0.0)
		Events.spread_changed.emit(current_spread_deg())

func _process(delta: float) -> void:
	_aim_left -= delta
	if _aim_left > 0.0 or stats == null:
		return
	_aim_left = aim_probe_interval
	_probe_aim()

## 沿准星打一条"只看命中体"的射线，把指着的单位告诉 HUD（墙会挡住，所以也能查 body）。
func _probe_aim() -> void:
	var from := _camera.global_position
	var to := from - _camera.global_basis.z * stats.half_damage_range
	var query := PhysicsRayQueryParameters3D.create(from, to, hit_mask)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.exclude = _exclude_rids()
	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var target: Node = null
	if not hit.is_empty():
		var hitbox := hit.collider as Hitbox
		if hitbox != null:
			target = hitbox.get_parent()
	Events.aim_target_changed.emit(target)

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
				# 打自己人不掉血，take_damage 会返回 false，准星就不闪命中标记
				hit_target = hitbox.take_damage(damage, owner)

	# 打完之后再加扩散（第一发永远按基础散布走，符合"首发精准"的直觉）
	_bloom = minf(_bloom + stats.bloom_per_shot, stats.max_bloom_deg)
	Events.spread_changed.emit(current_spread_deg())

	Events.tracer_requested.emit(_camera.to_global(muzzle_offset), end_point, hit_target)
	Events.hit_confirmed.emit(hit_target)

## 在锥角内随机扰动方向，模拟散布。
func _spread_direction(base_dir: Vector3) -> Vector3:
	var spread := deg_to_rad(current_spread_deg())
	if spread <= 0.0:
		return base_dir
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
