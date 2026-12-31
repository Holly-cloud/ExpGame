extends Node3D
## 瞬时射线武器（hitscan）。挂在 Camera3D 下面使用。
## 关键点：射线起点用相机而不是枪口，保证"准星指哪打哪"。
## 只查 world + damage_receiver 两层，命中后由 DamageReceiver 自己处理伤害与阵营，本脚本不认识任何单位类型。
## 手感：连射越打越散，停火自动收回（扩散值只存在这里，HUD 通过 Events 收播）。
## 换弹计时交给子节点沙漏（Hourglass）：这里只决定"什么时候开始换弹、换完了补弹"。

const DamageReceiver = preload("res://scripts/components/damage_receiver.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")
const Hourglass = preload("res://scripts/components/hourglass.gd")

## 真正打出一发时发出（玩家控制器拿它做后坐力）。
signal fired(spread_deg: float)
signal ammo_changed(current: int, size: int)

## 武器数值资源（resources/weapons/rifle.tres）。检查器里换资源即可换枪。
@export var stats: WeaponStats
## 射线检测层：world(1) + 受击层 damage_receiver(5=16) = 17。
@export_flags_3d_physics var hit_mask: int = 1 | 16
## 弹道线的起点相对相机的位置（右手下方一点）。射线本身仍从相机中心发出，
## 保证"准星指哪打哪"；弹道线错开一点只是为了看得见。
@export var muzzle_offset := Vector3(0.25, -0.2, -0.6)
## 准星目标探测间隔（秒）。只为 HUD 显示敌我，10 Hz 足够，不用每帧打射线。
@export var aim_probe_interval := 0.1

## 弹匣内剩余子弹。
var ammo := 0
## 调试用伤害倍率：1.0 = 正常，100.0 = F3 打开后的百倍伤害。正常数值始终留在 rifle.tres 里。
var damage_multiplier := 1.0
## 百倍伤害是否已打开（HUD / 测试用）。
var damage_boosted := false
## 上一发的距离 / 实际伤害 / 是否命中（F4 调试面板读，不影响伤害公式）。
var last_shot_distance := 0.0
var last_shot_damage := 0.0
var last_shot_hit := false

@onready var hourglass: Hourglass = $Hourglass

var _camera: Camera3D
var _next_fire_at := 0.0
var _aim_left := 0.0
## 当前连射扩散（度），停火时按 bloom_recover_per_sec 回落。
var _bloom := 0.0

func _ready() -> void:
	_camera = get_parent() as Camera3D
	if _camera == null:
		push_error("Rifle 必须挂在 Camera3D 下（射线起点用相机位置）")
	if stats == null:
		push_error("Rifle 没有配置 WeaponStats")
		return
	# 换弹：沙漏计时，这里只接信号。finished 里先补弹再广播，HUD 才不会看到"换完了弹匣还空"。
	hourglass.duration = stats.reload_time
	hourglass.started.connect(_on_reload_started)
	hourglass.finished.connect(_on_reload_finished)
	hourglass.cancelled.connect(_on_reload_cancelled)
	_fill_mag()

func _physics_process(delta: float) -> void:
	# 到期就结算：无论这一帧是武器自己先跑还是玩家输入先跑，换弹都能收掉
	hourglass.finish_if_done()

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

## 扣一次扳机。射速、弹药、换弹都在这里拦住，调用方可以每帧无脑调用。
func try_fire() -> void:
	# 先结算：上一帧刚换完的话，这一发要按满弹匣打出去
	hourglass.finish_if_done()
	if stats == null or hourglass.is_running():
		return
	if _now() < _next_fire_at:
		return
	if ammo <= 0:
		request_reload()
		return

	_next_fire_at = _now() + stats.fire_interval()
	ammo -= 1
	_shoot()
	fired.emit(current_spread_deg())
	ammo_changed.emit(ammo, stats.mag_size)
	if ammo == 0:
		request_reload()

## 请求换弹：已经在换、弹匣是满的都不重开；返回是否真的开始了。
func request_reload() -> bool:
	hourglass.finish_if_done()
	if stats == null or hourglass.is_running() or ammo >= stats.mag_size:
		return false
	hourglass.duration = stats.reload_time
	return hourglass.start()

## 复活时把弹匣补满、取消正在进行的换弹（不播换弹动画）。
func refill() -> void:
	_bloom = 0.0
	_fill_mag()
	hourglass.cancel()
	Events.spread_changed.emit(current_spread_deg())

## 切换调试用的百倍伤害（F3）：正常 1.0 ↔ 100.0。返回切换后是否处于百倍状态。
func toggle_damage_boost() -> bool:
	damage_boosted = not damage_boosted
	damage_multiplier = 100.0 if damage_boosted else 1.0
	Events.damage_boost_changed.emit(damage_boosted)
	return damage_boosted

## 补弹只在这里做：弹匣填满并广播。
func _fill_mag() -> void:
	if stats == null:
		return
	ammo = stats.mag_size
	ammo_changed.emit(ammo, stats.mag_size)

func _on_reload_started(duration: float) -> void:
	Events.reload_started.emit(duration)

func _on_reload_finished() -> void:
	_fill_mag()
	Events.reload_finished.emit()

func _on_reload_cancelled() -> void:
	Events.reload_finished.emit()

## 当前总散布角（度）：基础散布 + 连射扩散。
func current_spread_deg() -> float:
	return 0.0 if stats == null else stats.spread_deg + _bloom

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
		var damage_receiver := hit.collider as DamageReceiver
		if damage_receiver != null:
			target = damage_receiver.get_parent()
	Events.aim_target_changed.emit(target)

## 真正开一枪：从相机射一条射线，命中 DamageReceiver 就造成伤害，无论如何画一条弹道线。
func _shoot() -> void:
	var from := _camera.global_position
	var dir := _spread_direction(-_camera.global_basis.z)
	var to := from + dir * stats.half_damage_range

	var query := PhysicsRayQueryParameters3D.create(from, to, hit_mask)
	query.collide_with_areas = true          # DamageReceiver 是 Area3D，必须打开
	query.collide_with_bodies = true         # 墙 / 地面在 body 上
	query.exclude = _exclude_rids()

	var hit := get_world_3d().direct_space_state.intersect_ray(query)
	var end_point := to
	var hit_target := false
	last_shot_hit = false
	last_shot_distance = 0.0
	last_shot_damage = 0.0
	if not hit.is_empty():
		end_point = hit.position
		var damage_receiver := hit.collider as DamageReceiver
		if damage_receiver != null:
			var distance := from.distance_to(hit.position)
			var damage := stats.damage_at_distance(distance) * damage_multiplier
			last_shot_distance = distance
			last_shot_damage = damage
			if damage > 0.0:
				# 打自己人不掉血，take_damage 会返回 false，准星就不闪命中标记
				hit_target = damage_receiver.take_damage(damage, owner)
				last_shot_hit = hit_target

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
