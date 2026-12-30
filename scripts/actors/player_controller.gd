class_name PlayerController
extends CharacterBody3D
## 第一人称控制器：移动 / 跳跃 / 鼠标视角 / 射击 / 换弹。
## 旋转拆成两个节点：身体只转 Y（水平），Head 只转 X（俯仰），避免"身体跟着抬头"的经典 bug。

@export_group("移动")
## 移动速度（米/秒）。设计稿 6.0，略快于 CS 以便游走三路。
@export var move_speed := 6.0
## 地面加速度：越大越"贴手"，越小越"滑"。
@export var accel := 14.0
## 空中控制：0 = 空中完全无法修正方向，1 = 与地面一致。
@export var air_control := 0.35
## 起跳初速（米/秒）。
@export var jump_velocity := 5.5
## 重力（米/秒²）。比现实大，是游戏手感惯例。
@export var gravity := 24.0

@export_group("视角")
## 鼠标灵敏度（弧度/像素）。
@export var mouse_sensitivity := 0.0025
## 俯仰钳制角度，防翻转。
@export var max_pitch_deg := 89.0

@onready var head: Node3D = $Head
@onready var weapon: HitscanWeapon = $Head/Camera3D/Rifle
@onready var health: Health = $Health

func _ready() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# 信号转发：武器 / 血量不直接认识 HUD，HUD 只订阅 Events
	weapon.ammo_changed.connect(Events.player_ammo_changed.emit)
	health.changed.connect(Events.player_health_changed.emit)
	# 等所有节点（含 HUD）的 _ready 跑完再补发初始值
	_publish_vitals.call_deferred()

func _unhandled_input(event: InputEvent) -> void:
	var motion := event as InputEventMouseMotion
	if motion == null or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	rotate_y(-motion.relative.x * mouse_sensitivity)
	var pitch: float = head.rotation.x - motion.relative.y * mouse_sensitivity
	head.rotation.x = clampf(pitch, deg_to_rad(-max_pitch_deg), deg_to_rad(max_pitch_deg))

func _physics_process(delta: float) -> void:
	_move(delta)
	_handle_weapon()

func _move(delta: float) -> void:
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_action_just_pressed("jump"):
		velocity.y = jump_velocity

	# 注意：get_vector 的 Y 轴正方向是"后退"，所以要落到 Vector3.z（-Z 才是前方）
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var wish := (transform.basis * Vector3(input.x, 0.0, input.y)).normalized() * move_speed
	var control := 1.0 if is_on_floor() else air_control
	var t := clampf(accel * control * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, wish.x, t)
	velocity.z = lerpf(velocity.z, wish.z, t)
	move_and_slide()

func _handle_weapon() -> void:
	if Input.is_action_pressed("fire"):
		weapon.try_fire()
	if Input.is_action_just_pressed("reload"):
		weapon.start_reload()

func _publish_vitals() -> void:
	Events.player_health_changed.emit(health.current, health.max_hp)
	Events.player_ammo_changed.emit(weapon.ammo, weapon.stats.mag_size if weapon.stats else 0)
