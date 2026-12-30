extends Node
## 无头冒烟测试（不属于游戏本体，不参与正常游玩）。
## 运行：godot --headless --path . res://tests/smoke_test.tscn
## 它把一局 match.tscn 跑起来，用真实射线去打靶子，验证阶段 0 的验收点。

var _checks := 0
var _failures: Array[String] = []

func _ready() -> void:
	await _run_all()
	print("--------")
	if _failures.is_empty():
		print("SMOKE TEST PASS (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("FAILED: " + failure)
		print("SMOKE TEST FAIL (%d failures / %d checks)" % [_failures.size(), _checks])
		get_tree().quit(1)

func _run_all() -> void:
	var match_scene: Node = load("res://scenes/match/match.tscn").instantiate()
	add_child(match_scene)
	# 让玩家落地、让 _ready 全部跑完（含 HUD 连接信号）
	for i in 20:
		await get_tree().physics_frame

	var player: PlayerController = match_scene.get_node("Player")
	var camera: Camera3D = player.get_node("Head/Camera3D")
	var weapon: HitscanWeapon = player.get_node("Head/Camera3D/Rifle")
	var hud: Hud = match_scene.get_node("UI/HUD")
	var target: DummyTarget = match_scene.get_node("Targets/TargetA")
	var target_health: Health = target.get_node("Health")
	var target_hitbox: Hitbox = target.get_node("Hitbox")

	_check(match_scene.get_node("Map").get_child_count() > 16, "灰盒地图生成了地面/墙体")
	_check(player.is_on_floor() and absf(player.global_position.y) < 0.05, "玩家出生后站在地面（脚底 y=%.3f）" % player.global_position.y)
	_check(is_equal_approx(camera.global_position.y, 1.6), "眼睛高度 1.6m（y=%.2f）" % camera.global_position.y)
	_check(hud.get_node("HpLabel").text.contains("1000"), "HUD 收到初始血量（%s）" % hud.get_node("HpLabel").text)
	_check(GameState.phase == GameState.Phase.RUNNING, "比赛进入 RUNNING 状态")

	# --- 0) 移动与跳跃（用真实输入动作驱动） ---
	var start_pos := player.global_position
	Input.action_press("move_forward")
	for i in 30:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	var walked := player.global_position.distance_to(start_pos)
	_check(walked > 1.5, "按 W 能往前走（30 帧位移 %.2fm）" % walked)

	var ground_y := player.global_position.y
	Input.action_press("jump")
	await get_tree().physics_frame
	Input.action_release("jump")
	for i in 6:
		await get_tree().physics_frame
	_check(player.global_position.y > ground_y + 0.2, "空格能起跳（离地 %.2fm）" % (player.global_position.y - ground_y))
	for i in 60:
		await get_tree().physics_frame
	_check(player.is_on_floor(), "跳完能落回地面")

	# 冻结玩家移动，保证瞄准稳定
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	# --- 1) 命中判定：25 伤害 / 4 发击毁 / 弹药递减 ---
	camera.global_position = Vector3(60, 1.6, 12)
	camera.look_at(Vector3(60, 1.2, 22), Vector3.UP)
	var ammo_before := weapon.ammo
	await _fire(weapon)
	_check(is_equal_approx(target_health.current, 75.0), "打中靶子 1 发，血量 100 -> %.1f" % target_health.current)
	_check(weapon.ammo == ammo_before - 1, "开一枪消耗 1 发弹药（%d -> %d）" % [ammo_before, weapon.ammo])

	var target_mesh: MeshInstance3D = target.get_node("MeshInstance3D")
	var target_material := target_mesh.material_override as StandardMaterial3D
	_check(target_material != null and target_material.albedo_color.is_equal_approx(Color.WHITE), "受击瞬间靶子闪白（可见反馈）")

	var shots := 1
	while target_health.is_alive() and shots < 8:
		await _fire(weapon)
		shots += 1
	_check(shots <= 4, "靶子在 6 发以内被击毁（实际 %d 发）" % shots)
	_check(not target_health.is_alive(), "靶子血量归零")

	await get_tree().physics_frame
	_check(target_hitbox.collision_layer == 0, "被击毁的靶子已从射线检测层摘掉")

	# 击毁后 2 秒复位
	await get_tree().create_timer(2.3).timeout
	_check(target_health.current == target_health.max_hp, "靶子 %0.0f 秒后满血复位" % target.respawn_delay)
	_check(target_hitbox.collision_layer == 16, "复位的靶子重新回到射线检测层")

	# --- 2) 打墙只有弹道线、没有伤害 ---
	var damage_events := [0]
	var hit_flags := []
	var on_damage := func(_t: Node, _a: float, _s: Node) -> void:
		damage_events[0] += 1
	var on_hit := func(hit: bool) -> void:
		hit_flags.append(hit)
	Events.damage_dealt.connect(on_damage)
	Events.hit_confirmed.connect(on_hit)

	camera.global_position = Vector3(60, 1.6, 45)
	camera.look_at(Vector3(45, 1.5, 45), Vector3.UP)
	await _fire(weapon)
	_check(damage_events[0] == 0, "打墙不产生伤害事件")
	_check(hit_flags.size() == 1 and hit_flags[0] == false, "打墙时 hit_confirmed = false")

	Events.damage_dealt.disconnect(on_damage)
	Events.hit_confirmed.disconnect(on_hit)

	# --- 3) 射速上限：同一帧连点只出一发 ---
	await get_tree().create_timer(0.2).timeout
	var ammo_check := weapon.ammo
	weapon.try_fire()
	weapon.try_fire()
	weapon.try_fire()
	_check(weapon.ammo == ammo_check - 1, "同一帧连点 3 次只射出 1 发（%.0f RPM 限制生效）" % weapon.stats.rpm)

	# --- 4) 换弹 ---
	ammo_check = weapon.ammo
	weapon.start_reload()
	_check(weapon.is_reloading(), "换弹开始")
	await get_tree().create_timer(weapon.stats.reload_time + 0.2).timeout
	_check(weapon.ammo == weapon.stats.mag_size, "换弹结束弹匣补满（%d -> %d）" % [ammo_check, weapon.ammo])

	# --- 5) 距离衰减（纯数值） ---
	var stats: WeaponStats = weapon.stats
	_check(is_equal_approx(stats.damage_at_distance(20.0), 25.0), "20m 内满伤 25")
	_check(is_equal_approx(stats.damage_at_distance(45.0), 12.5), "45m 伤害衰减为 12.5")
	_check(is_equal_approx(stats.damage_at_distance(70.0), 0.0), "70m 外无伤害")

	# --- 6) 暂停 / 继续 ---
	GameState.set_paused(true)
	_check(get_tree().paused, "Esc 暂停生效")
	GameState.set_paused(false)
	_check(not get_tree().paused, "继续游戏生效")

## 开一枪并等到下一物理帧（射线结果在物理帧内产生）
func _fire(weapon: HitscanWeapon) -> void:
	await get_tree().create_timer(weapon.stats.fire_interval() + 0.02).timeout
	weapon.try_fire()
	await get_tree().physics_frame

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] " + label)
	else:
		_failures.append(label)
		print("[FAIL] " + label)
