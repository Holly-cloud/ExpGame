extends CharacterBody3D
## 第一人称控制器：移动 / 跳跃 / 视角 / 射击 / 换弹 / 受击 / 死亡复活。
## 旋转拆成两个节点：身体只转 Y（水平），Head 只转 X（俯仰），避免"身体跟着抬头"的经典 bug。
## 手感：起步/刹车分离、土狼时间、跳跃缓冲、跳跃截断、后坐力回正。

const Team = preload("res://scripts/components/team.gd")
const Health = preload("res://scripts/components/health.gd")
const Rifle = preload("res://scripts/combat/rifle.gd")

@export_group("移动")
## 移动速度（米/秒）。设计稿 6.0，略快于 CS 以便游走三路。
@export var move_speed := 6.0
## 地面加速度：越大越"贴手"，越小越"滑"。
@export var ground_accel := 14.0
## 地面刹车减速度：松键后减速的快慢。
@export var ground_decel := 18.0
## 空中加速度：0 = 空中完全无法修正方向。
@export var air_accel := 5.0
## 起跳初速（米/秒）。
@export var jump_velocity := 5.5
## 重力（米/秒²）。比现实大，是游戏手感惯例。
@export var gravity := 24.0
## 离开地面后仍允许起跳的宽限时间（秒），即土狼时间。
@export var coyote_time := 0.1
## 落地前一瞬按跳会被记住的时长（秒），即跳跃缓冲。
@export var jump_buffer := 0.12
## 上升期松键时把上升速度截断到这个比例：0.55 = 短按小跳。1 = 不截断。
@export var jump_cut := 0.55

@export_group("视角")
## 鼠标灵敏度（弧度/像素）。
@export var mouse_sensitivity := 0.0025
## 俯仰钳制角度，防翻转。
@export var max_pitch_deg := 89.0

@export_group("后坐力")
## 每发上抬角度（度）。0 = 没有后坐力。
@export var recoil_pitch_deg := 0.55
## 每发左右随机偏移（度）。
@export var recoil_yaw_deg := 0.25
## 每秒自动回正角度（度/秒）。
@export var recoil_recover := 9.0

@export_group("生命")
## 死亡后多久在出生点满血复活（秒）。
@export var respawn_delay := 8.0
## 训练自伤一次扣多少血（F1，靶场自检用，不影响正式玩法）。
@export var training_hit_damage := 200.0

@onready var head: Node3D = $Head
@onready var weapon: Rifle = $Head/Camera3D/Rifle
@onready var health: Health = $Health

## 玩家自己的水平朝向 / 俯仰输入，与后坐力分开存，后坐力才能自动回正。
var _yaw_input := 0.0
var _pitch_input := 0.0
var _recoil_pitch := 0.0
var _recoil_yaw := 0.0
var _coyote_left := 0.0
var _jump_buffer_left := 0.0
var _spawn_transform := Transform3D.IDENTITY
var _dead := false
var _respawn_left := 0.0

func _ready() -> void:
	add_to_group("units")
	_spawn_transform = global_transform
	_yaw_input = rotation.y
	_pitch_input = head.rotation.x
	# 信号转发：武器 / 血量不直接认识 HUD，HUD 只订阅 Events
	weapon.ammo_changed.connect(Events.player_ammo_changed.emit)
	weapon.fired.connect(_on_weapon_fired)
	health.changed.connect(Events.player_health_changed.emit)
	health.died.connect(_on_died)
	# 等所有节点（含 HUD）的 _ready 跑完再补发初始值
	_publish_vitals.call_deferred()
	# 窗口真正拿到焦点后再捕获鼠标，避免"窗口没焦点、鼠标却被锁住"
	_sync_mouse_capture.call_deferred()

## 窗口失焦时释放鼠标，重新获得焦点时再捕获（FPS 视角需要鼠标捕获）。
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN or what == NOTIFICATION_WM_WINDOW_FOCUS_IN:
		_sync_mouse_capture()

func _should_capture_mouse() -> bool:
	return not _dead and not get_tree().paused and GameState.phase == GameState.Phase.RUNNING and get_window().has_focus()

func _sync_mouse_capture() -> void:
	if _should_capture_mouse():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _unhandled_input(event: InputEvent) -> void:
	# 鼠标没被捕获时（比如窗口刚失焦回来），点一下游戏窗口先把鼠标抓回来
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		if not _dead and not get_tree().paused and GameState.phase == GameState.Phase.RUNNING:
			_sync_mouse_capture()
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("training_hit") and not _dead:
		take_hit(training_hit_damage)
		return
	if event.is_action_pressed("training_kill") and not _dead:
		take_hit(health.current)
		return

	var motion := event as InputEventMouseMotion
	if _dead or motion == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	_yaw_input -= motion.relative.x * mouse_sensitivity
	var limit := deg_to_rad(max_pitch_deg)
	_pitch_input = clampf(_pitch_input - motion.relative.y * mouse_sensitivity, -limit, limit)
	_apply_view()

func _physics_process(delta: float) -> void:
	if _dead:
		_respawn_left -= delta
		if _respawn_left <= 0.0:
			_respawn()
		return
	_move(delta)
	_handle_weapon()
	_recover_recoil(delta)

func _move(delta: float) -> void:
	var on_floor := is_on_floor()
	if on_floor:
		_coyote_left = coyote_time
	else:
		_coyote_left = maxf(_coyote_left - delta, 0.0)
		velocity.y -= gravity * delta

	# 跳跃缓冲：落地前一瞬按的跳，落地后仍然生效
	_jump_buffer_left = jump_buffer if Input.is_action_just_pressed("jump") else maxf(_jump_buffer_left - delta, 0.0)
	if _jump_buffer_left > 0.0 and _coyote_left > 0.0:
		velocity.y = jump_velocity
		_jump_buffer_left = 0.0
		_coyote_left = 0.0

	# 跳跃截断：上升期松键立刻收力，短按就是小跳
	if Input.is_action_just_released("jump") and velocity.y > 0.0:
		velocity.y *= jump_cut

	# 注意：get_vector 的 Y 轴正方向是"后退"，所以要落到 Vector3.z（-Z 才是前方）
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized() * move_speed
	var rate := ground_accel
	if not on_floor:
		rate = air_accel
	elif input.length() < 0.01:
		rate = ground_decel
	var t := clampf(rate * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, wish.x, t)
	velocity.z = lerpf(velocity.z, wish.z, t)
	move_and_slide()

func _handle_weapon() -> void:
	if Input.is_action_pressed("fire"):
		weapon.try_fire()
	if Input.is_action_just_pressed("reload"):
		weapon.request_reload()
	# F3：调试用的百倍伤害开关（暂停 / 结算时本函数不会跑，所以不会误触）
	if Input.is_action_just_pressed("toggle_damage_boost"):
		weapon.toggle_damage_boost()

## 挨一下：amount 掉血，from_position 是伤害来源的世界坐标（不知道就传 Vector3.INF）。
## 所有对玩家的伤害都走这里，HUD 才能收到受击方向。
func take_hit(amount: float, from_position: Vector3 = Vector3.INF, _source: Node = null) -> void:
	if _dead or not health.is_alive():
		return
	var local_dir := Vector3.ZERO
	if from_position != Vector3.INF:
		local_dir = global_transform.basis.inverse() * (from_position - global_position)
		local_dir.y = 0.0
		local_dir = local_dir.normalized() if local_dir.length() > 0.001 else Vector3.ZERO
	health.take_damage(amount)
	Events.player_damaged.emit(amount, local_dir)

func is_dead() -> bool:
	return _dead

## 塔 / 小兵索敌用的统一接口（配合 TargetPicker）。
func get_team() -> int:
	return Team.BLUE

func is_alive() -> bool:
	return not _dead

func _on_died(_source: Node) -> void:
	_dead = true
	_respawn_left = respawn_delay
	velocity = Vector3.ZERO
	GameState.add_death()
	Events.player_died.emit(respawn_delay, GameState.deaths)

func _respawn() -> void:
	_dead = false
	_respawn_left = 0.0
	global_transform = _spawn_transform
	_yaw_input = rotation.y
	_pitch_input = 0.0
	head.rotation.x = 0.0
	_recoil_pitch = 0.0
	_recoil_yaw = 0.0
	velocity = Vector3.ZERO
	health.reset()
	weapon.refill()
	_sync_mouse_capture()
	Events.player_respawned.emit()

func _on_weapon_fired(_spread_deg: float) -> void:
	_recoil_pitch += deg_to_rad(recoil_pitch_deg)
	_recoil_yaw += deg_to_rad(randf_range(-recoil_yaw_deg, recoil_yaw_deg))
	_apply_view()

func _recover_recoil(delta: float) -> void:
	if _recoil_pitch == 0.0 and _recoil_yaw == 0.0:
		return
	var step := deg_to_rad(recoil_recover) * delta
	_recoil_pitch = move_toward(_recoil_pitch, 0.0, step)
	_recoil_yaw = move_toward(_recoil_yaw, 0.0, step)
	_apply_view()

## 视角 = 玩家输入 + 尚未回正的后坐力。
func _apply_view() -> void:
	rotation.y = _yaw_input + _recoil_yaw
	var limit := deg_to_rad(max_pitch_deg)
	head.rotation.x = clampf(_pitch_input + _recoil_pitch, -limit, limit)

func _publish_vitals() -> void:
	Events.player_health_changed.emit(health.current, health.max_hp)
	Events.player_ammo_changed.emit(weapon.ammo, weapon.stats.mag_size if weapon.stats else 0)
