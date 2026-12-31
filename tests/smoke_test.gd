extends Node
## 无头冒烟测试（不属于游戏本体，不参与正常游玩）。
## 运行：godot --headless --path . res://tests/smoke_test.tscn
## 先查工程/启动配置与本项目所有脚本、场景能否加载，再把一局 match.tscn 跑起来，
## 用真实射线和真实输入动作验证阶段 1 + 阶段 2 的验收点。
## 全部类型用 preload 显式引用，不依赖全局类缓存。

const Team = preload("res://scripts/components/team.gd")
const Health = preload("res://scripts/components/health.gd")
const DamageReceiver = preload("res://scripts/components/damage_receiver.gd")
const Tower = preload("res://scripts/world/tower.gd")
const Crystal = preload("res://scripts/world/crystal.gd")
const Player = preload("res://scripts/actors/player.gd")
const DummyTarget = preload("res://scripts/actors/dummy_target.gd")
const Rifle = preload("res://scripts/combat/rifle.gd")
const Hourglass = preload("res://scripts/components/hourglass.gd")
const MinionStats = preload("res://scripts/actors/minion_stats.gd")
const Hud = preload("res://scripts/ui/hud.gd")
const HealthBar3D = preload("res://scripts/world/health_bar_3d.gd")
const WeaponStats = preload("res://scripts/combat/weapon_stats.gd")

var _checks := 0
var _failures: Array[String] = []

func _ready() -> void:
	await _run_all()
	print("--------")
	if _failures.is_empty() and _checks > 0:
		print("SMOKE TEST PASS (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		for failure in _failures:
			printerr("FAILED: " + failure)
		print("SMOKE TEST FAIL (%d failures / %d checks)" % [_failures.size(), _checks])
		get_tree().quit(1)

func _run_all() -> void:
	# --- 启动 / 加载检查（不依赖游戏已跑起来） ---
	_check_startup()
	_check_assets_load()
	await _check_hourglass_component()

	var match_scene: Node = load("res://scenes/match/match.tscn").instantiate()
	add_child(match_scene)
	for i in 20:
		await get_tree().physics_frame

	var player: Player = match_scene.get_node("Player")
	# 正式刷兵会干扰别的用例（小兵会打塔/打玩家）：测试里先关掉，需要时手动 advance()
	match_scene.get_node("MinionSpawner").enabled = false
	var camera: Camera3D = player.get_node("Head/Camera3D")
	var head: Node3D = player.get_node("Head")
	var weapon: Rifle = player.get_node("Head/Camera3D/Rifle")
	var hud: Hud = match_scene.get_node("UI/HUD")
	var target: DummyTarget = match_scene.get_node("Targets/TargetA")
	var target_health: Health = target.get_node("Health")
	var target_damage_receiver: DamageReceiver = target.get_node("DamageReceiver")

	_check(match_scene.get_node("Map").get_child_count() > 16, "灰盒地图生成了地面/墙体")
	_check(player.is_on_floor() and absf(player.global_position.y) < 0.05, "玩家出生后站在地面（脚底 y=%.3f）" % player.global_position.y)
	_check(is_equal_approx(camera.global_position.y, 1.6), "眼睛高度 1.6m（y=%.2f）" % camera.global_position.y)
	_check(hud.get_node("HpLabel").text.contains("1000"), "HUD 收到初始血量（%s）" % hud.get_node("HpLabel").text)
	_check(GameState.phase == GameState.Phase.RUNNING, "比赛进入 RUNNING 状态")
	var onboarding: Label = hud.get_node("OnboardingLabel")
	_check(onboarding.visible and onboarding.text.contains("15:00"),
		"开局弹出规则提示（%s）" % onboarding.text.replace("\n", " / "))

	_check_ui_chinese(hud, match_scene)
	await _check_movement(player)
	await _check_jump(player, head)
	await _check_recoil(player, head, weapon, camera)

	# 瞄准测试需要稳定视角：关掉玩家物理（含后坐力），并把后坐力参数清零
	player.recoil_pitch_deg = 0.0
	player.recoil_yaw_deg = 0.0
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	await _check_shooting(camera, weapon, target, target_health, target_damage_receiver)
	await _check_reload(weapon, hud)
	await _check_spread(weapon)
	await _check_reload_race(weapon)
	# 把相机放回玩家头上：后面塔 / 水晶的瞄准都按"相机在眼睛高度"来算
	camera.position = Vector3.ZERO

	# 受击 / 死亡 / 复活要让物理帧跑起来（复活倒计时在 _physics_process 里）
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	await _check_damage_and_death(player, hud, weapon)
	await _check_damage_boost(player, weapon, hud, match_scene)
	await _check_minion_walk(match_scene)
	await _check_minion_fight(match_scene, player, weapon)
	await _check_minion_spawn(match_scene)
	await _check_hud_p0(match_scene, hud)
	await _check_debug_p1(match_scene, player, weapon, hud)
	await _check_hud_visibility_p2(match_scene, player, hud)
	await _check_tower_readability(player, hud, weapon, match_scene)
	await _check_structures(player, hud, weapon, match_scene)
	await _check_time_limit(hud)
	GameState.set_paused(true)
	_check(get_tree().paused, "Esc 暂停生效")
	GameState.set_paused(false)
	_check(not get_tree().paused, "继续游戏生效")

## 启动配置：4.8 工程、主场景、自动加载、输入、碰撞层、显示 / 物理 / 渲染
func _check_startup() -> void:
	var version := Engine.get_version_info()
	_check(version["major"] == 4 and version["minor"] == 8, "引擎是 Godot 4.8（%s）" % version["string"])
	_check(str(ProjectSettings.get_setting("application/run/main_scene")) == "res://scenes/main.tscn", "主场景指向 res://scenes/main.tscn")
	var features: PackedStringArray = ProjectSettings.get_setting("application/config/features")
	_check(features.has("4.8") and not features.has("4.3"), "工程特性标记为 4.8（%s）" % [features])
	_check(int(ProjectSettings.get_setting("display/window/size/viewport_width")) == 1600
		and int(ProjectSettings.get_setting("display/window/size/viewport_height")) == 900
		and str(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items",
		"窗口 1600x900 / canvas_items 拉伸")
	_check(str(ProjectSettings.get_setting("rendering/renderer/rendering_method")) == "forward_plus", "渲染器为 Forward+")
	_check(str(ProjectSettings.get_setting("physics/3d/physics_engine")) == "Jolt Physics", "3D 物理引擎显式为 Jolt Physics")
	_check(int(ProjectSettings.get_setting("physics/common/physics_ticks_per_second")) == 60, "物理帧率 60")

	var expected_layers := ["world", "player", "blue_unit", "red_unit", "damage_receiver", "trigger"]
	var layers_ok := true
	for i in expected_layers.size():
		if str(ProjectSettings.get_setting("layer_names/3d_physics/layer_%d" % (i + 1))) != expected_layers[i]:
			layers_ok = false
	_check(layers_ok, "六个碰撞层命名正确（world/player/blue_unit/red_unit/damage_receiver/trigger）")

	var actions := ["move_forward", "move_back", "move_left", "move_right", "jump", "fire", "reload", "training_hit", "training_kill", "toggle_damage_boost"]
	var actions_ok := true
	for action in actions:
		if not InputMap.has_action(action):
			actions_ok = false
	_check(actions_ok, "十个输入动作全部注册")

	_check(get_node_or_null("/root/Events") != null and get_node_or_null("/root/GameState") != null, "Events / GameState 自动加载已就绪")
	_check(GameState.phase == GameState.Phase.RUNNING, "启动后 GameState 进入 RUNNING 状态")

## 启动加载：所有脚本能被解析、所有场景能被加载，main.tscn 实例化后结构完整
func _check_assets_load() -> void:
	var scripts := [
		"res://scripts/autoload/events.gd",
		"res://scripts/autoload/game_state.gd",
		"res://scripts/components/team.gd",
		"res://scripts/components/health.gd",
		"res://scripts/components/damage_receiver.gd",
		"res://scripts/components/target_picker.gd",
		"res://scripts/components/hourglass.gd",
		"res://scripts/combat/weapon_stats.gd",
		"res://scripts/combat/rifle.gd",
		"res://scripts/combat/tracer.gd",
		"res://scripts/actors/player.gd",
		"res://scripts/actors/dummy_target.gd",
		"res://scripts/world/map.gd",
		"res://scripts/world/tower.gd",
		"res://scripts/world/crystal.gd",
		"res://scripts/world/health_bar_3d.gd",
		"res://scripts/ui/hud.gd",
	]
	var scripts_ok := true
	for path in scripts:
		var script := load(path) as Script
		if script == null or not script.can_instantiate():
			scripts_ok = false
			printerr("脚本无法加载或无法实例化：" + path)
	_check(scripts_ok, "17 个脚本全部解析成功（不依赖全局类缓存）")

	var scenes := [
		"res://scenes/main.tscn",
		"res://scenes/match/match.tscn",
		"res://scenes/map/map.tscn",
		"res://scenes/actors/player.tscn",
		"res://scenes/actors/dummy_target.tscn",
		"res://scenes/combat/rifle.tscn",
		"res://scenes/world/tower.tscn",
		"res://scenes/world/crystal.tscn",
		"res://scenes/ui/hud.tscn",
	]
	var scenes_ok := true
	for path in scenes:
		var packed := load(path) as PackedScene
		if packed == null:
			scenes_ok = false
			printerr("场景无法加载：" + path)
	_check(scenes_ok, "9 个场景全部加载成功")

	var main_packed := load("res://scenes/main.tscn") as PackedScene
	var main_instance := main_packed.instantiate() if main_packed != null else null
	var main_ok := main_instance != null \
		and main_instance.get_node_or_null("Match") != null \
		and main_instance.get_node("Match").get_node_or_null("Player") != null \
		and main_instance.get_node("Match").get_node_or_null("Structures") != null \
		and main_instance.get_node("Match").get_node_or_null("UI/HUD") != null
	_check(main_ok, "main.tscn 能实例化，包含 Match / Player / Structures / HUD")
	if main_instance != null:
		main_instance.free()

## 界面中文化：主题字体、界面汉字覆盖、各标签是中文、旧英文不再出现
func _check_ui_chinese(hud: Hud, match_scene: Node) -> void:
	var theme: Theme = load("res://assets/fonts/ui_theme.tres")
	var font: Font = theme.default_font if theme != null else null
	_check(font is FontFile, "工程主题的默认字体是 FontFile")
	_check(font != null and (font as FontFile).resource_path.get_file() == "NotoSansSC-UI.otf",
		"主题字体是仓库内的 NotoSansSC 子集（%s）" % ((font as FontFile).resource_path if font != null else "无"))
	_check(ProjectSettings.get_setting("gui/theme/custom") == "res://assets/fonts/ui_theme.tres",
		"project.godot 挂上了这个主题")
	var missing := ""
	for ch in "胜利失败水晶已解锁暂停敌方防御塔小兵换弹中秒后复活伤害拆塔波次首波生命弹药摧毁限时":
		if font != null and not font.has_char(ch.unicode_at(0)):
			missing += ch
	_check(missing == "", "字体覆盖全部界面汉字（缺：%s）" % ("无" if missing == "" else missing))
	_check(FileAccess.file_exists("res://assets/fonts/OFL.txt"), "字体带 OFL 许可文件")
	# 代码里 new 出来的标签（波次/倒计时/F4 面板）也要走这个字体
	var runtime_font: Font = (hud.get_node("WaveLabel") as Label).get_theme_font("font")
	_check(runtime_font != null and runtime_font.has_char("波".unicode_at(0)), "代码创建的标签也用中文字体")

	var expectations := [
		["HpLabel", "生命"], ["AmmoLabel", "弹药"], ["HintLabel", "移动"],
		["ReloadLabel", "换弹"], ["DeathLabel", "阵亡"],
		["PauseLabel", "已暂停"], ["EndLabel", "胜利"], ["CrystalLabel", "护盾"],
		["OnboardingLabel", "摧毁"], ["WaveLabel", "首波"], ["TowerLabel", "拆塔"],
		["UnlockLabel", "水晶"], ["ClockLabel", ":"],
	]
	for pair in expectations:
		var label := hud.get_node_or_null(String(pair[0])) as Label
		var text := label.text if label != null else "缺节点"
		_check(label != null and text.contains(String(pair[1])), "%s 是中文（%s）" % [pair[0], text])

	var aim_label: Label = hud.get_node("AimLabel")
	_check(aim_label.text.contains("防御塔") or aim_label.text.contains("水晶") or aim_label.text.contains("小兵")
		or aim_label.text.contains("训练靶") or aim_label.text.contains("目标"),
		"准星标签是中文（%s）" % aim_label.text)
	var hint: Label = hud.get_node("HintLabel")
	_check(not hint.text.contains("LMB") and not hint.text.contains("fire") and not hint.text.contains("pause"),
		"操作行里没有旧英文（%s）" % hint.text)
	var pause_label: Label = hud.get_node("PauseLabel")
	_check(pause_label.text.contains("点击继续") and pause_label.text.contains("按回车重开"),
		"暂停文案是中文（%s）" % pause_label.text.replace("\n", " / "))
	var end_label: Label = hud.get_node("EndLabel")
	_check(not end_label.text.contains("Enter to restart"), "结算界面不再写 Enter to restart")
	# 小兵 / 塔的准星文案也是中文（直接问 HUD 的识别函数）
	var tower: Node = match_scene.get_node("Structures/Tower_Red_Mid_T1")
	var tower_text: String = String(hud._describe_target(tower, false)["text"])
	_check(tower_text.begins_with("敌方防御塔"), "准星认塔是「敌方防御塔」（%s）" % tower_text)

## 移动：起步有加速，松键能刹车
func _check_movement(player: Player) -> void:
	var start_pos := player.global_position
	Input.action_press("move_forward")
	for i in 30:
		await get_tree().physics_frame
	var walked := player.global_position.distance_to(start_pos)
	_check(walked > 1.5, "按 W 能往前走（30 帧位移 %.2fm）" % walked)
	_check(player.velocity.length() > 5.0, "跑起来后水平速度接近设定值（%.2f m/s）" % player.velocity.length())

	Input.action_release("move_forward")
	for i in 12:
		await get_tree().physics_frame
	var speed_after := Vector2(player.velocity.x, player.velocity.z).length()
	_check(speed_after < 1.2, "松键后 0.2 秒内刹住（残余速度 %.2f m/s）" % speed_after)

## 跳跃：按住跳得高，轻点只是小跳（跳跃截断）
func _check_jump(player: Player, head: Node3D) -> void:
	var ground_y := player.global_position.y
	Input.action_press("jump")
	var apex := 0.0
	for i in 40:
		await get_tree().physics_frame
		apex = maxf(apex, player.global_position.y - ground_y)
	Input.action_release("jump")
	for i in 30:
		await get_tree().physics_frame
	_check(apex > 0.5, "按住空格跳起高度 %.2fm" % apex)
	_check(player.is_on_floor(), "跳完能落回地面")

	# 轻点：一帧就松键，跳跃被截断
	ground_y = player.global_position.y
	Input.action_press("jump")
	await get_tree().physics_frame
	Input.action_release("jump")
	var tap_apex := 0.0
	for i in 40:
		await get_tree().physics_frame
		tap_apex = maxf(tap_apex, player.global_position.y - ground_y)
	_check(tap_apex < apex * 0.8, "轻点空格是小跳（%.2fm < 按住 %.2fm）" % [tap_apex, apex])
	_check(is_equal_approx(head.rotation.x, 0.0) or absf(head.rotation.x) < 0.01, "跳完俯仰角没被带偏（%.3f rad）" % head.rotation.x)

## 后坐力：开枪抬视角，停火自动回正
func _check_recoil(player: Player, head: Node3D, weapon: Rifle, camera: Camera3D) -> void:
	player.recoil_pitch_deg = 1.0
	player.recoil_yaw_deg = 0.0
	# 朝天上打，别把靶子算进后面的命中测试
	camera.look_at(camera.global_position + Vector3(0.0, 40.0, 0.0), Vector3.FORWARD)
	var before := head.rotation.x
	await _fire(weapon)
	var kicked := head.rotation.x - before
	_check(kicked > deg_to_rad(0.5), "开枪把视角往上抬（%.2f 度）" % rad_to_deg(kicked))
	for i in 50:
		await get_tree().physics_frame
	var left := absf(head.rotation.x - before)
	_check(left < deg_to_rad(0.1), "停火后视角自动回正（残余 %.3f 度）" % rad_to_deg(left))

## 射击：命中判定 / 伤害 / 击毁 / 复位 / 打墙
func _check_shooting(camera: Camera3D, weapon: Rifle, target: DummyTarget,
		target_health: Health, target_damage_receiver: DamageReceiver) -> void:
	camera.global_position = Vector3(48, 1.6, 20.5)
	camera.look_at(Vector3(48, 1.2, 30), Vector3.UP)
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
	_check(target_damage_receiver.collision_layer == 0, "被击毁的靶子已从射线检测层摘掉")

	await get_tree().create_timer(2.3).timeout
	_check(target_health.current == target_health.max_hp, "靶子 %0.0f 秒后满血复位" % target.respawn_delay)
	_check(target_damage_receiver.collision_layer == 16, "复位的靶子重新回到射线检测层")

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

	# 射速上限
	await get_tree().create_timer(0.2).timeout
	var ammo_check := weapon.ammo
	weapon.try_fire()
	weapon.try_fire()
	weapon.try_fire()
	_check(weapon.ammo == ammo_check - 1, "同一帧连点 3 次只射出 1 发（%.0f RPM 限制生效）" % weapon.stats.rpm)

	# 距离衰减（纯数值）
	var stats: WeaponStats = weapon.stats
	_check(is_equal_approx(stats.damage_at_distance(20.0), 25.0), "20m 内满伤 25")
	_check(is_equal_approx(stats.damage_at_distance(45.0), 12.5), "45m 伤害衰减为 12.5")
	_check(is_equal_approx(stats.damage_at_distance(70.0), 0.0), "70m 外无伤害")

## 换弹：HUD 能看到进度，结束后补满并收起提示
func _check_reload(weapon: Rifle, hud: Hud) -> void:
	var ammo_check := weapon.ammo
	weapon.request_reload()
	_check(weapon.hourglass.is_running(), "换弹开始")
	await _wait_process_frames(2)
	var reload_label: Label = hud.get_node("ReloadLabel")
	_check(reload_label.visible and reload_label.text.contains("%"), "HUD 显示换弹进度（%s）" % reload_label.text)
	await get_tree().create_timer(weapon.stats.reload_time + 0.2).timeout
	_check(weapon.ammo == weapon.stats.mag_size, "换弹结束弹匣补满（%d -> %d）" % [ammo_check, weapon.ammo])
	await _wait_process_frames(2)
	_check(not reload_label.visible, "换弹结束后 HUD 收起进度提示")

## 沙漏组件纯 API（不依赖游戏）：重复 start 不重置、到期只结算一次、cancel 后不再 finished、查询无副作用
func _check_hourglass_component() -> void:
	var glass: Hourglass = Hourglass.new()
	add_child(glass)
	var started := [0]
	var finished := [0]
	var cancelled := [0]
	glass.started.connect(func(_duration: float) -> void: started[0] += 1)
	glass.finished.connect(func() -> void: finished[0] += 1)
	glass.cancelled.connect(func() -> void: cancelled[0] += 1)

	glass.duration = 0.05
	_check(glass.start(), "沙漏 start 第一次返回 true")
	_check(not glass.start(), "沙漏 start 第二次返回 false")
	_check(started[0] == 1, "重复 start 只发一次 started（%d）" % started[0])
	_check(glass.finish_if_done() == false, "没到点不结算（finish_if_done=false）")
	_check(is_equal_approx(glass.remaining(), 0.05) or (glass.remaining() > 0.0 and glass.remaining() <= 0.05),
		"remaining 在跑时是剩余秒数（%.3f）" % glass.remaining())

	await get_tree().create_timer(0.12).timeout
	_check(glass.finish_if_done(), "到点结算返回 true")
	_check(glass.finish_if_done() == false, "一次 start 只给一次 true")
	_check(finished[0] == 1, "finished 只发一次（%d）" % finished[0])
	_check(not glass.is_running() and is_equal_approx(glass.progress(), 0.0), "结算后不在跑、progress 归 0")

	glass.duration = 0.1
	glass.start()
	glass.cancel()
	_check(cancelled[0] == 1 and not glass.is_running(), "cancel 只发一次 cancelled 并停表")
	await get_tree().create_timer(0.2).timeout
	_check(glass.finish_if_done() == false and finished[0] == 1, "cancel 后不会再 finished")

	glass.duration = 0.0
	_check(glass.start() == false, "duration<=0 不启动（会打一条预期 warning）")
	_check(not glass.is_running(), "duration<=0 后状态仍是未运行")

	glass.duration = 1.0
	glass.start()
	var progress_a: float = glass.progress()
	var remaining_a: float = glass.remaining()
	for i in 5:
		glass.progress()
		glass.remaining()
	_check(is_equal_approx(glass.progress(), progress_a) and is_equal_approx(glass.remaining(), remaining_a),
		"progress / remaining 是纯查询，不变也不结算")
	_check(glass.is_running(), "查询不会把沙漏结算掉")
	glass.cancel()
	glass.queue_free()

## 小兵战斗：遇敌停下互打、目标优先级、打塔半伤、打玩家、友军免伤、死亡移除、塔优先小兵
func _check_minion_fight(match_scene: Node, player: Player, weapon: Rifle) -> void:
	var melee: MinionStats = load("res://resources/minions/melee.tres")
	var red_tower: Tower = match_scene.get_node("Structures/Tower_Red_Mid_T1")
	var blue_tower: Tower = match_scene.get_node("Structures/Tower_Blue_Mid_T1")
	var red_tower_health: Health = red_tower.get_node("Health")
	var blue_tower_health: Health = blue_tower.get_node("Health")
	var player_health: Health = player.get_node("Health")
	var spawned: Array[Node] = []

	# 这段只测小兵行为：先让所有塔停火，免得塔把小兵打死打乱结论（结尾会恢复）
	var towers := get_tree().get_nodes_in_group("towers")
	for tower in towers:
		tower.set_physics_process(false)

	# 1) 两兵迎面相遇：停下、互相攻击
	var blue: Node = _spawn_minion(match_scene, Team.BLUE, 60.0, 60.0, melee, spawned)
	var red: Node = _spawn_minion(match_scene, Team.RED, 60.0, 70.0, melee, spawned)
	for i in 90:
		await get_tree().physics_frame
	var blue_health: Health = blue.get_node("Health")
	var red_health: Health = red.get_node("Health")
	_check(blue.target != null and blue.target.is_in_group("minions"), "小兵先锁敌方小兵")
	_check(blue_health.current < 300.0 and red_health.current < 300.0,
		"遇敌停下互相攻击（蓝 %.0f / 红 %.0f）" % [blue_health.current, red_health.current])
	var gap: float = blue.global_position.distance_to(red.global_position)
	_check(gap > 1.0 and gap < 3.2, "在近战射程附近停住（间距 %.2fm）" % gap)

	# 2) 优先级：旁边只有塔时先打塔
	var hero: Node = _spawn_minion(match_scene, Team.BLUE, 60.0, 83.0, melee, spawned)
	for i in 15:
		await get_tree().physics_frame
	_check(hero.target == red_tower, "附近只有塔时打塔")

	# 3) 打塔伤害 ×0.5（20 -> 10）
	red_tower_health.reset()
	var before_tower: float = red_tower_health.current
	for i in 75:
		await get_tree().physics_frame
	var tower_drop: float = before_tower - red_tower_health.current
	_check(tower_drop >= 10.0 and absf(fmod(tower_drop, 10.0)) < 0.01,
		"小兵打塔是半伤（掉了 %.0f，是 10 的整数倍）" % tower_drop)

	# 4) 旁边来了敌方小兵：转火小兵，不再打塔
	var guard: Node = _spawn_minion(match_scene, Team.RED, 60.0, 87.0, melee, spawned)
	for i in 15:
		await get_tree().physics_frame
	_check(hero.target == guard, "有敌方小兵时优先打小兵（不继续打塔）")

	# 4) 打玩家（挑一块没有塔的空地，避免小兵改打塔）
	var attacker: Node = _spawn_minion(match_scene, Team.RED, 45.0, 26.5, melee, spawned)
	player.global_position = Vector3(45.0, 0.0, 25.0)
	player_health.reset()
	for i in 75:
		await get_tree().physics_frame
	_check(attacker.target == player, "没有小兵和塔时，小兵会打玩家")
	_check(player_health.current < player_health.max_hp, "小兵能打掉玩家血（%.0f）" % player_health.current)

	# 5) 友军免伤：蓝兵贴着蓝塔也不掉血
	blue_tower_health.reset()
	_spawn_minion(match_scene, Team.BLUE, 60.0, 63.0, melee, spawned)
	for i in 75:
		await get_tree().physics_frame
	_check(is_equal_approx(blue_tower_health.current, blue_tower_health.max_hp),
		"友军小兵不打自家塔（塔血 %.0f）" % blue_tower_health.current)

	# 6) 塔优先小兵
	var tower_target: Node3D = red_tower.selector.find_target(red_tower.global_position + Vector3(0.0, 4.2, 0.0), red_tower.team)
	_check(tower_target != null and tower_target.is_in_group("minions"),
		"塔优先锁小兵（%s）" % (tower_target.name if tower_target != null else "无"))

	# 7) 死亡直接移除
	var dying: Node = _spawn_minion(match_scene, Team.BLUE, 90.0, 55.0, melee, spawned)
	await get_tree().physics_frame
	var dying_health: Health = dying.get_node("Health")
	dying_health.take_damage(999.0, null)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_check(not is_instance_valid(dying), "小兵死亡后直接从场景移除（不给金币/经验）")

	# 8) 玩家能打小兵
	player.set_physics_process(false)
	var camera: Camera3D = _camera_of(player)
	var target_minion: Node = _spawn_minion(match_scene, Team.RED, 60.0, 100.0, melee, spawned)
	await get_tree().physics_frame
	var minion_health: Health = target_minion.get_node("Health")
	camera.global_position = Vector3(60.0, 1.6, 95.0)
	camera.look_at(Vector3(60.0, 0.9, 100.0), Vector3.UP)
	await _fire(weapon)
	_check(is_equal_approx(minion_health.current, 275.0), "玩家一发打掉小兵 25 血（300 -> %.0f）" % minion_health.current)
	camera.position = Vector3.ZERO
	player.set_physics_process(true)

	# 收尾：清掉测试小兵，把塔和玩家的血还原，别影响后面的塔/水晶用例
	for node in spawned:
		if is_instance_valid(node):
			node.queue_free()
	spawned.clear()
	await get_tree().physics_frame
	red_tower_health.reset()
	blue_tower_health.reset()
	player_health.reset()
	player.global_position = Vector3(60.0, 0.0, 4.0)
	for tower in towers:
		if is_instance_valid(tower):
			tower.set_physics_process(true)

## 生成一个测试小兵（不参与正式刷兵）
func _spawn_minion(match_scene: Node, team: int, x: float, z: float, stats: MinionStats, bucket: Array[Node]) -> Node:
	var minion: Node = load("res://scenes/actors/minion.tscn").instantiate()
	minion.stats = stats
	minion.team = team
	minion.lane_x = x
	minion.goal_z = 132.0 if team == Team.BLUE else 18.0
	minion.position = Vector3(x, 0.9, z)
	match_scene.add_child(minion)
	bucket.append(minion)
	return minion

## 刷兵：0:15 首波、每 30 秒一波、3 近战 + 1 远程、三路、红方成长封顶、结算/暂停停刷
func _check_minion_spawn(match_scene: Node) -> void:
	var spawner: Node = match_scene.get_node("MinionSpawner")
	spawner.enabled = true
	spawner.current_wave = 0
	spawner.time_to_next = 15.0
	_check(is_equal_approx(spawner.time_to_next, 15.0), "首波定在 0:15")

	spawner.advance(14.8)
	_check(spawner.current_wave == 0, "15 秒之前不刷兵")
	spawner.advance(0.3)
	_check(spawner.current_wave == 1, "0:15 刷出第 1 波")

	var melee_blue := 0
	var melee_red := 0
	var ranged_blue := 0
	var ranged_red := 0
	var lane_set := {}
	for node in get_tree().get_nodes_in_group("minions"):
		var is_melee: bool = node.stats.display_name.contains("近战")
		if node.team == Team.BLUE:
			melee_blue += 1 if is_melee else 0
			ranged_blue += 0 if is_melee else 1
		else:
			melee_red += 1 if is_melee else 0
			ranged_red += 0 if is_melee else 1
		lane_set[node.lane_x] = true
	_check(melee_blue == 9 and ranged_blue == 3, "蓝方三路共 9 近战 + 3 远程（实际 %d + %d）" % [melee_blue, ranged_blue])
	_check(melee_red == 9 and ranged_red == 3, "红方第 1 波也是 9 近战 + 3 远程（实际 %d + %d）" % [melee_red, ranged_red])
	_check(lane_set.size() == 3, "三路同时出兵（%d 条路）" % lane_set.size())

	spawner.advance(29.8)
	_check(spawner.current_wave == 1, "两波之间不到 30 秒不刷")
	spawner.advance(0.3)
	_check(spawner.current_wave == 2, "每 30 秒刷一波")

	# 敌方成长：每 3 波 +1 近战，上限 +3（最多 6 近战 + 1 远程 = 7 兵）
	_check(spawner.melee_count(Team.BLUE, 12) == 3, "蓝方每波固定 3 近战")
	_check(spawner.melee_count(Team.RED, 3) == 3, "红方第 3 波还是 3 近战")
	_check(spawner.melee_count(Team.RED, 4) == 4, "红方第 4 波多 1 个近战")
	_check(spawner.melee_count(Team.RED, 7) == 5, "红方第 7 波 5 个近战")
	_check(spawner.melee_count(Team.RED, 10) == 6, "红方第 10 波 6 个近战")
	_check(spawner.melee_count(Team.RED, 99) == 6, "红方成长封顶（6 近战 + 1 远程）")

	# 结算 / 暂停停刷
	GameState.phase = GameState.Phase.ENDED
	var wave_before: int = spawner.current_wave
	_check(spawner.spawn_wave() == 0 and spawner.current_wave == wave_before, "比赛（胜负）结束后不再刷兵")
	GameState.phase = GameState.Phase.RUNNING
	GameState.set_paused(true)
	_check(spawner.spawn_wave() == 0, "暂停时不刷兵")
	GameState.set_paused(false)

	# 收尾：清掉这一波小兵，把刷兵器关回关闭状态
	for node in get_tree().get_nodes_in_group("minions"):
		node.queue_free()
	await get_tree().physics_frame
	spawner.enabled = false
	spawner.current_wave = 0
	spawner.time_to_next = 15.0

## P0 玩家可见信息：顶部倒计时 / 解锁横幅 / 波次 / 局内拆塔数（全部通过 HUD 节点 + GameState 验）
func _check_hud_p0(match_scene: Node, hud: Hud) -> void:
	var clock: Label = hud.get_node("ClockLabel")
	var wave_label: Label = hud.get_node("WaveLabel")
	var tower_label: Label = hud.get_node("TowerLabel")
	var unlock: Label = hud.get_node("UnlockLabel")

	# 1) 开局满值
	GameState.match_time = 0.0
	await _wait_process_frames(2)
	_check(clock.text == "15:00", "倒计时开局显示 15:00（%s）" % clock.text)

	# 2) 逐秒递减
	GameState.match_time = 1.0
	await _wait_process_frames(2)
	_check(clock.text == "14:59", "过 1 秒显示 14:59（%s）" % clock.text)
	GameState.match_time = 61.0
	await _wait_process_frames(2)
	_check(clock.text == "13:59", "过 61 秒显示 13:59（%s）" % clock.text)

	# 3) 暂停停表
	GameState.set_paused(true)
	var frozen_time := GameState.match_time
	var frozen_text := clock.text
	for i in 5:
		await _wait_process_frames(2)
	_check(is_equal_approx(GameState.match_time, frozen_time) and clock.text == frozen_text,
		"暂停时停表（%.0fs / %s）" % [GameState.match_time, clock.text])
	GameState.set_paused(false)

	# 4) 不足 1 分钟变色
	var normal_color: Color = clock.get_theme_color("font_color")
	GameState.match_time = GameState.MATCH_TIME_LIMIT - 45.0
	await _wait_process_frames(2)
	_check(clock.text == "00:45", "剩余 45 秒显示 00:45（%s）" % clock.text)
	_check(not clock.get_theme_color("font_color").is_equal_approx(normal_color), "剩不足 1 分钟倒计时变色")
	GameState.match_time = 0.0
	await _wait_process_frames(2)
	_check(clock.get_theme_color("font_color").is_equal_approx(normal_color), "回到 15:00 颜色恢复")

	# 5) 波次与下一波
	var spawner: Node = match_scene.get_node("MinionSpawner")
	spawner.enabled = true
	spawner.current_wave = 0
	spawner.time_to_next = 15.0
	spawner.publish()
	await _wait_process_frames(2)
	_check(wave_label.text.contains("首波") and wave_label.text.contains("00:15"),
		"首波前显示「首波 00:15」（%s）" % wave_label.text)
	spawner.advance(15.2)
	await _wait_process_frames(2)
	_check(GameState.wave_number == 1 and wave_label.text.contains("第 1 波"), "第一波后显示「第 1 波」（%s）" % wave_label.text)
	_check(wave_label.text.contains("下一波") and GameState.next_wave_in > 25.0,
		"同时显示下一波倒计时（还剩 %.1fs）" % GameState.next_wave_in)

	# 6) 局内拆塔数（和结算同一个口径）
	_check(GameState.enemy_tower_total == 6, "敌方塔总数统计到 6 座（%d）" % GameState.enemy_tower_total)
	GameState.towers_destroyed = 0
	await _wait_process_frames(2)
	_check(tower_label.text == "拆塔  0/6", "局内显示已拆 0/6（%s）" % tower_label.text)
	GameState.towers_destroyed = 2
	await _wait_process_frames(2)
	_check(tower_label.text == "拆塔  2/6", "拆掉两座后显示 2/6（%s）" % tower_label.text)
	GameState.towers_destroyed = 0

	# 7) 水晶解锁横幅：只弹一次，不每帧刷
	var shows_before: int = hud._unlock_shows
	Events.crystal_unlocked.emit(Team.RED)
	await _wait_process_frames(2)
	_check(hud._unlock_shows == shows_before + 1 and unlock.visible, "解锁时弹出横幅（%s）" % unlock.text)
	_check(unlock.text.contains("水晶已解锁"), "横幅是中文「水晶已解锁」（%s）" % unlock.text)
	for i in 8:
		await _wait_process_frames(2)
	_check(hud._unlock_shows == shows_before + 1, "同一次解锁只弹一次（共 %d 次）" % (hud._unlock_shows - shows_before))

	# 收尾：清掉这波小兵、关掉刷兵器、把倒计时复位
	for node in get_tree().get_nodes_in_group("minions"):
		node.queue_free()
	await get_tree().physics_frame
	spawner.enabled = false
	spawner.current_wave = 0
	spawner.time_to_next = 15.0
	GameState.wave_number = 0
	GameState.next_wave_in = 15.0
	GameState.match_time = 0.0
	hud._unlock_left = 0.0
	await _wait_process_frames(2)

## P1 开发者可见：F4 面板、塔/小兵目标缓存、停刷原因、上一发距离伤害
func _check_debug_p1(match_scene: Node, player: Player, weapon: Rifle, hud: Hud) -> void:
	var panel: Node = match_scene.get_node_or_null("DebugPanel")
	_check(panel != null and panel.is_available(), "debug 构建里有 F4 面板，且走 OS.is_debug_build() 守卫")
	_check(OS.is_debug_build(), "当前跑的是 debug 构建（发布构建里面板会自删）")
	_check(hud.get_node_or_null("DebugText") == null, "面板不在玩家 HUD 里，HUD 没新增可见内容")

	var bound_f4 := false
	for event in InputMap.action_get_events("toggle_debug_panel"):
		var key := event as InputEventKey
		if key != null and (key.keycode == KEY_F4 or key.physical_keycode == KEY_F4):
			bound_f4 = true
	_check(InputMap.has_action("toggle_debug_panel") and bound_f4, "InputMap 有 toggle_debug_panel 且绑在 F4")

	# 开关：打开 = 暂停 + 放开鼠标
	panel.set_open(true)
	await _wait_process_frames(2)
	_check(panel.is_open() and panel.visible and get_tree().paused, "开面板会暂停并显示")
	_check(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "开面板时鼠标解锁（不会点按钮同时开枪）")
	var text: Label = panel.get_node("Root/DebugText")
	_check(text.text.contains("对局") and text.text.contains("阶段") and text.text.contains("结果"), "面板显示比赛时间/阶段/结果")
	_check(text.text.contains("波次"), "面板显示波次")
	_check(text.text.contains("小兵") and text.text.contains("防御塔"), "面板显示蓝红小兵数与塔数")
	_check(text.text.contains("水晶"), "面板显示水晶状态")
	_check(text.text.contains("上一发"), "面板显示上一发距离/伤害/命中")
	_check(text.text.contains("刷兵"), "面板显示停刷状态")
	_check(text.text.contains("帧率"), "面板显示帧率")

	# 真实数据：改 GameState 的数，面板立刻跟着变（不是模拟值）
	GameState.towers_destroyed = 3
	panel._refresh()
	_check(text.text.contains("已拆 3/"), "面板读的是真实拆塔数（%s）" % text.text.split("\n")[5])
	GameState.towers_destroyed = 0
	panel._refresh()
	var restart: Button = panel.get_node("Root/RestartButton")
	_check(restart.pressed.get_connections().size() > 0, "重启按钮接的是正常重开流程（restart_match）")
	_check(restart.text == "重新开局", "重启按钮文案（%s）" % restart.text)

	panel.set_open(false)
	await _wait_process_frames(2)
	_check(not panel.is_open() and not get_tree().paused, "关面板后游戏恢复")
	_check(not GameState.debug_panel_open, "关面板后不再拦截暂停界面的点击")

	# 塔 / 小兵的目标缓存
	var melee: MinionStats = load("res://resources/minions/melee.tres")
	var bucket: Array[Node] = []
	var tower: Tower = match_scene.get_node("Structures/Tower_Red_Mid_T1")
	var minion: Node = _spawn_minion(match_scene, Team.BLUE, 60.0, 82.5, melee, bucket)
	for i in 20:
		await get_tree().physics_frame
	_check(tower.target_name == minion.name and tower.target_team == Team.BLUE,
		"塔缓存了当前目标（%s）" % tower.target_name)
	_check(minion.target_name == tower.name and minion.target_team == Team.RED,
		"小兵缓存了当前目标（%s）" % minion.target_name)
	var dead_name: String = minion.name
	minion.get_node("Health").take_damage(9999.0, null)
	for i in 20:
		await get_tree().physics_frame
	_check(tower.target_name != dead_name, "目标死了缓存会清掉（现在 %s）" % tower.target_name)
	for node in bucket:
		if is_instance_valid(node):
			node.queue_free()
	await get_tree().physics_frame
	# 小兵刚才咬过塔，把塔血还原，别影响后面塔的用例
	tower.get_node("Health").reset()

	# 停刷原因
	var spawner: Node = match_scene.get_node("MinionSpawner")
	_check(spawner.stop_reason() == "disabled", "刷兵器关着时报 disabled")
	spawner.enabled = true
	_check(spawner.stop_reason() == "", "正常跑着时没有停刷原因")
	GameState.phase = GameState.Phase.ENDED
	GameState.result = GameState.Result.WIN
	_check(spawner.stop_reason() == "victory", "胜利后报 victory")
	GameState.result = GameState.Result.LOSE
	_check(spawner.stop_reason() == "defeat", "失败后报 defeat")
	GameState.phase = GameState.Phase.RUNNING
	GameState.result = GameState.Result.NONE
	GameState.set_paused(true)
	_check(spawner.stop_reason() == "paused", "暂停时报 paused")
	GameState.set_paused(false)
	spawner.enabled = false

	# 上一发记录（不改伤害公式，只是记下来）
	player.set_physics_process(false)
	var camera: Camera3D = _camera_of(player)
	var target: DummyTarget = match_scene.get_node("Targets/TargetC")
	target.get_node("Health").reset()
	camera.global_position = target.global_position + Vector3(1.5, 1.1, 0.0)
	camera.look_at(target.global_position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	await _fire(weapon)
	_check(weapon.last_shot_hit and weapon.last_shot_damage > 0.0 and weapon.last_shot_distance > 0.5,
		"记录上一发：%.1fm / %.0f 伤害 / 命中" % [weapon.last_shot_distance, weapon.last_shot_damage])
	camera.position = Vector3.ZERO
	player.set_physics_process(true)

## P2 玩家可见：小兵血条 + 准星报小兵血量 + 开局规则提示 + 操作表
func _check_hud_visibility_p2(match_scene: Node, player: Player, hud: Hud) -> void:
	# 1) 小兵血条
	var melee: MinionStats = load("res://resources/minions/melee.tres")
	var bucket: Array[Node] = []
	var minion: Node = _spawn_minion(match_scene, Team.RED, 90.0, 50.0, melee, bucket)
	await get_tree().physics_frame
	var bar: Node3D = minion.get_node("HealthBar")
	_check(bar != null and is_equal_approx(bar.ratio(), 1.0), "小兵头顶有血条且开局满格（%.2f）" % bar.ratio())
	_check(bar.position.y > 1.5, "血条在小兵头顶上方（y=%.2f）" % bar.position.y)
	minion.get_node("Health").take_damage(150.0, null)
	await get_tree().physics_frame
	_check(is_equal_approx(bar.ratio(), 0.5), "掉一半血后血条比例 0.5（%.2f）" % bar.ratio())

	# 2) 准星指到小兵：显示阵营 + 血量
	# 直接调刷新函数，不等帧：武器每 0.1s 会自己打一条准星射线，等帧可能被它覆盖成别的目标。
	Events.aim_target_changed.emit(minion)
	hud._refresh_aim_label()
	var aim: Label = hud.get_node("AimLabel")
	_check(aim.visible and aim.text.contains("小兵"), "准星指向小兵显示类别（%s）" % aim.text)
	_check(aim.text.contains("敌方") and aim.text.contains("150 / 300"), "敌方小兵显示「敌方」+ 血量（%s）" % aim.text)
	# 友军分支：直接走准星标签用的同一个函数，避免依赖逐帧刷新的时序
	var friendly: Node = _spawn_minion(match_scene, Team.BLUE, 90.0, 45.0, melee, bucket)
	await get_tree().physics_frame
	var friend_info: Dictionary = hud._describe_target(friendly, true)
	_check(String(friend_info["text"]).contains("我方") and String(friend_info["text"]).contains("小兵"),
		"友军小兵显示「我方」（%s）" % friend_info["text"])
	Events.aim_target_changed.emit(null)
	hud._refresh_aim_label()
	_check(not aim.visible, "准星离开后不再显示标签")
	for node in bucket:
		if is_instance_valid(node):
			node.queue_free()
	await get_tree().physics_frame

	# 3) 开局规则提示：写清规则、自动收起（是否出现已在开局时验过）
	var onboarding: Label = hud.get_node("OnboardingLabel")
	_check(onboarding.text.contains("15:00") and onboarding.text.contains("三路"), "提示里写了 15:00 与三路（%s）" % onboarding.text.replace("\n", " / "))
	_check(onboarding.text.contains("水晶") and onboarding.text.contains("WASD"), "提示里写了水晶目标与操作键")
	hud._onboarding_left = 0.01
	await _wait_process_frames(6)
	_check(not onboarding.visible, "提示 5 秒后自动收起（不用按键）")

	# 4) 操作表：文档里要有 WASD / Space 行，HUD 顶部操作行也要有
	var aim_label: Label = hud.get_node("AimLabel")
	_check(aim_label.text.contains("防御塔") or aim_label.text.contains("水晶") or aim_label.text.contains("小兵")
		or aim_label.text.contains("训练靶") or aim_label.text.contains("目标"),
		"准星标签是中文（%s）" % aim_label.text)
	var hint: Label = hud.get_node("HintLabel")
	_check(hint.text.contains("WASD") and hint.text.contains("空格"), "HUD 顶部操作行有 WASD/空格（%s）" % hint.text)
	var file := FileAccess.open("res://DEVELOPMENT.md", FileAccess.READ)
	_check(file != null, "能读到 DEVELOPMENT.md")
	if file != null:
		var doc := file.get_as_text()
		_check(doc.contains("| `W A S D` |") and doc.contains("| `Space` |"), "操作表里补上了 WASD / Space 两行")
		_check(doc.contains("| `F4` |"), "操作表里也有 F4")

## 15:00 硬时限：到点还没拆水晶直接判负（放最后测，它会让比赛立刻结束）
func _check_time_limit(hud: Hud) -> void:
	var ended := [0]
	var on_ended := func(_result: int, _time: float, _towers: int, _deaths: int) -> void:
		ended[0] += 1
	Events.match_ended.connect(on_ended)
	_check(is_equal_approx(GameState.MATCH_TIME_LIMIT, 900.0), "硬时限是 15 分钟（%.0f 秒）" % GameState.MATCH_TIME_LIMIT)
	GameState.phase = GameState.Phase.RUNNING
	GameState.result = GameState.Result.NONE
	GameState.match_time = GameState.MATCH_TIME_LIMIT - 0.5
	GameState._process(0.0)
	_check(GameState.phase == GameState.Phase.RUNNING, "14:59.5 还没到点，比赛继续")
	GameState.match_time = GameState.MATCH_TIME_LIMIT
	GameState._process(0.0)
	_check(GameState.phase == GameState.Phase.ENDED, "到 15:00 比赛直接结束")
	_check(GameState.result == GameState.Result.LOSE, "超时未拆掉敌方水晶判负")
	_check(is_equal_approx(GameState.final_time, 900.0), "结算用时记的是 15:00（%.0f 秒）" % GameState.final_time)
	# 归零只结算一次：继续推时间不会重复触发
	GameState._process(1.0)
	GameState._process(1.0)
	_check(ended[0] == 1, "归零只结算一次（match_ended 一共发了 %d 次）" % ended[0])
	_check(is_equal_approx(GameState.match_time, GameState.MATCH_TIME_LIMIT),
		"结算后停表（%.0f 秒）" % GameState.match_time)
	Events.match_ended.disconnect(on_ended)

	# 重开：真正重开会 reload 场景，这里只验它调用的 start_match() 把表清回满值
	GameState.set_paused(false)
	GameState.start_match()
	await get_tree().process_frame
	await get_tree().process_frame
	_check(GameState.match_time < 1.0, "重开后比赛时间归零（%.2f）" % GameState.match_time)
	var clock: Label = hud.get_node("ClockLabel")
	_check(clock.text == "15:00", "重开后倒计时回到 15:00（%s）" % clock.text)

## 小兵走路：本路中线直行、不偏、到敌方基地门口停下
func _check_minion_walk(match_scene: Node) -> void:
	var minion_scene: PackedScene = load("res://scenes/actors/minion.tscn")
	var melee: MinionStats = load("res://resources/minions/melee.tres")
	var ranged: MinionStats = load("res://resources/minions/ranged.tres")
	_check(is_equal_approx(melee.max_hp, 300.0) and is_equal_approx(melee.damage, 20.0), "近战兵数值 300 血 / 20 伤")
	_check(is_equal_approx(ranged.max_hp, 180.0) and is_equal_approx(ranged.damage, 25.0), "远程兵数值 180 血 / 25 伤")
	_check(is_equal_approx(melee.move_speed, 4.0) and is_equal_approx(ranged.move_speed, 4.0), "两种小兵移速都是 4.0")

	var minion: Node = minion_scene.instantiate()
	minion.stats = melee
	minion.team = Team.BLUE
	minion.lane_x = 60.0
	minion.goal_z = 132.0
	minion.position = Vector3(60.0, 0.9, 17.0)
	match_scene.add_child(minion)
	await get_tree().physics_frame
	_check(minion.is_in_group("units") and minion.is_in_group("minions"), "小兵在 units + minions 组里")
	_check(minion.get_team() == Team.BLUE and minion.is_alive(), "小兵有 get_team()/is_alive()")

	var start_z: float = minion.global_position.z
	for i in 60:
		await get_tree().physics_frame
	var moved: float = minion.global_position.z - start_z
	_check(moved > 2.0, "小兵沿本路往敌基地走（约 1 秒走了 %.2fm）" % moved)
	_check(absf(minion.global_position.x - 60.0) < 1.5, "小兵不偏离本路中线（x=%.2f）" % minion.global_position.x)

	minion.global_position = Vector3(60.0, 0.9, 131.0)
	for i in 30:
		await get_tree().physics_frame
	_check(minion.global_position.z > 131.0 and minion.global_position.z < 132.8,
		"到敌方基地门口就停下（z=%.2f）" % minion.global_position.z)
	minion.queue_free()
	await get_tree().physics_frame

## F3 百倍伤害调试开关：输入绑定、倍率切换、资源数值不变、HUD 提示、暂停不触发
func _check_damage_boost(player: Player, weapon: Rifle, hud: Hud, match_scene: Node) -> void:
	var bound_f3 := false
	for event in InputMap.action_get_events("toggle_damage_boost"):
		var key := event as InputEventKey
		if key != null and (key.keycode == KEY_F3 or key.physical_keycode == KEY_F3):
			bound_f3 = true
	_check(InputMap.has_action("toggle_damage_boost") and bound_f3, "InputMap 有 toggle_damage_boost 且绑在 F3")

	_check(is_equal_approx(weapon.damage_multiplier, 1.0) and not weapon.damage_boosted, "默认伤害倍率 1.0（未开启）")
	_check(is_equal_approx(weapon.stats.damage, 25.0), "默认 stats.damage 是 25")
	_check(is_equal_approx(weapon.stats.damage * weapon.damage_multiplier, 25.0), "默认单发伤害 25")

	var boost_events := []
	var on_boost := func(enabled: bool) -> void: boost_events.append(enabled)
	Events.damage_boost_changed.connect(on_boost)

	# 走真实输入：按一下 F3
	Input.action_press("toggle_damage_boost")
	await get_tree().physics_frame
	Input.action_release("toggle_damage_boost")
	await get_tree().physics_frame
	_check(weapon.damage_boosted and is_equal_approx(weapon.damage_multiplier, 100.0),
		"按 F3 开启百倍伤害（倍率 %.0f）" % weapon.damage_multiplier)
	_check(is_equal_approx(weapon.stats.damage, 25.0), "开启后 rifle.tres 的 stats.damage 仍是 25（资源没被改）")
	_check(is_equal_approx(weapon.stats.damage * weapon.damage_multiplier, 2500.0), "开启后单发伤害 2500")
	_check(boost_events.size() == 1 and boost_events[0] == true, "Events.damage_boost_changed 发出 enabled=true")
	var boost_label: Label = hud.get_node_or_null("BoostLabel")
	_check(boost_label != null and boost_label.visible and boost_label.text.contains("100"),
		"HUD 显示「伤害 ×100」（%s）" % (boost_label.text if boost_label != null else "缺节点"))

	# 再按一次恢复
	Input.action_press("toggle_damage_boost")
	await get_tree().physics_frame
	Input.action_release("toggle_damage_boost")
	await get_tree().physics_frame
	_check(not weapon.damage_boosted and is_equal_approx(weapon.damage_multiplier, 1.0), "再按一次 F3 恢复 1.0（单发 25）")
	_check(boost_label != null and not boost_label.visible, "恢复后 HUD 收起百倍提示")

	# 暂停时按 F3 不生效
	GameState.set_paused(true)
	Input.action_press("toggle_damage_boost")
	for i in 3:
		await get_tree().physics_frame
	Input.action_release("toggle_damage_boost")
	GameState.set_paused(false)
	await get_tree().physics_frame
	_check(not weapon.damage_boosted, "暂停时按 F3 不触发")
	Events.damage_boost_changed.disconnect(on_boost)

	# 实测伤害：100 血靶子，普通一发 25，开启后一发打掉
	player.set_physics_process(false)
	var camera: Camera3D = _camera_of(player)
	var target: DummyTarget = match_scene.get_node("Targets/TargetB")
	var target_health: Health = target.get_node("Health")
	target_health.current = target_health.max_hp
	camera.global_position = target.global_position + Vector3(2.0, 1.6, 0.0)
	camera.look_at(target.global_position + Vector3(0.0, 0.9, 0.0), Vector3.UP)
	await _fire(weapon)
	_check(is_equal_approx(target_health.current, 75.0), "普通枪一发打掉 25（100 -> %.0f）" % target_health.current)
	weapon.toggle_damage_boost()
	await _fire(weapon)
	_check(not target_health.is_alive(), "开启百倍后一发打掉 100 血靶子（2500 伤害）")
	weapon.toggle_damage_boost()
	_check(is_equal_approx(weapon.damage_multiplier, 1.0), "测试结束恢复默认倍率")
	camera.position = Vector3.ZERO
	player.set_physics_process(true)

## 换弹 ↔ 一直按住开火（RT1~RT4）
func _check_reload_race(weapon: Rifle) -> void:
	var glass = weapon.hourglass
	var started := [0]
	var finished := [0]
	var cancelled := [0]
	var fired := [0]
	glass.started.connect(func(_duration: float) -> void: started[0] += 1)
	glass.finished.connect(func() -> void: finished[0] += 1)
	glass.cancelled.connect(func() -> void: cancelled[0] += 1)
	weapon.fired.connect(func(_spread: float) -> void: fired[0] += 1)

	# --- RT1：换弹期间每帧都按着左键（等价于一直按住 fire），也要能换完并接着开火 ---
	var filled_ammo := [-1]
	Events.reload_finished.connect(func() -> void: filled_ammo[0] = weapon.ammo)
	weapon.ammo = 0
	var fired_at_rt1: int = fired[0]
	var started_at_rt1: int = started[0]
	weapon.request_reload()
	var deadline := Time.get_ticks_msec() + int((weapon.stats.reload_time + 0.3) * 1000.0)
	while Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if not glass.is_running():
			break
		weapon.try_fire()
	_check(filled_ammo[0] == weapon.stats.mag_size, "RT1 按住开火也能换完：换完那一刻弹匣补到 %d" % filled_ammo[0])
	_check(not glass.is_running(), "RT1 换完后沙漏停转")
	_check(started[0] == started_at_rt1 + 1, "RT1 换弹只开始一次（started +%d）" % (started[0] - started_at_rt1))
	weapon.try_fire()
	_check(fired[0] > fired_at_rt1 and weapon.ammo > 0,
		"RT1 换完立刻能接着开枪（fired +%d，ammo=%d）" % [fired[0] - fired_at_rt1, weapon.ammo])

	# --- RT2：换完之后再连续请求换弹 / 开火，不会把换弹重启，也不会把弹匣清空 ---
	weapon.refill()
	var started_at_rt2: int = started[0]
	for i in 3:
		weapon.request_reload()
	_check(started[0] == started_at_rt2, "RT2 弹匣满时 request_reload 不启动换弹")
	_check(not glass.is_running(), "RT2 没有多余的换弹在跑")
	_check(weapon.ammo == weapon.stats.mag_size, "RT2 弹匣仍是满的（%d）" % weapon.ammo)
	var fired_at_rt2: int = fired[0]
	await get_tree().create_timer(0.15).timeout   # 等过上一发的最小射速间隔
	for i in 2:
		weapon.try_fire()
	_check(fired[0] == fired_at_rt2 + 1, "RT2 同帧连点 2 次只打出 1 发（射速限制）")
	_check(started[0] == started_at_rt2, "RT2 开火没有再触发换弹（started 仍 %d）" % started[0])
	_check(weapon.ammo == weapon.stats.mag_size - 1, "RT2 只少 1 发（ammo=%d）" % weapon.ammo)

	# --- RT3：换弹中开火全被拦住，换完当帧能打一发 ---
	weapon.ammo = 0
	weapon.request_reload()
	var fired_at_rt3: int = fired[0]
	for i in 10:
		weapon.try_fire()
	_check(weapon.ammo == 0 and fired[0] == fired_at_rt3, "RT3 换弹中开火全被拦住（ammo=%d fired+%d）" % [weapon.ammo, fired[0] - fired_at_rt3])
	_check(glass.is_running(), "RT3 换弹还在跑")
	var rt3_deadline := Time.get_ticks_msec() + int((weapon.stats.reload_time + 0.5) * 1000.0)
	while glass.is_running() and Time.get_ticks_msec() < rt3_deadline:
		await get_tree().physics_frame
	_check(weapon.ammo == weapon.stats.mag_size, "RT3 换完弹匣是满的（%d）" % weapon.ammo)
	var fired_before_shot: int = fired[0]
	weapon.try_fire()
	_check(fired[0] == fired_before_shot + 1 and weapon.ammo == weapon.stats.mag_size - 1,
		"RT3 换完立刻开火：fired +%d，ammo=%d" % [fired[0] - fired_before_shot, weapon.ammo])

	# --- RT4：复活 refill 取消换弹，之后不会再有二次装填 ---
	weapon.ammo = 5
	var started_at_rt4: int = started[0]
	var cancelled_at_rt4: int = cancelled[0]
	var finished_at_rt4: int = finished[0]
	weapon.request_reload()
	_check(glass.is_running(), "RT4 换弹已开始")
	weapon.refill()
	_check(not glass.is_running(), "RT4 refill 取消换弹")
	_check(weapon.ammo == weapon.stats.mag_size, "RT4 refill 补满弹匣（%d）" % weapon.ammo)
	_check(started[0] == started_at_rt4 + 1, "RT4 换弹只开始一次")
	_check(cancelled[0] == cancelled_at_rt4 + 1, "RT4 发出一次 cancelled（%d）" % (cancelled[0] - cancelled_at_rt4))
	await get_tree().create_timer(weapon.stats.reload_time + 0.3).timeout
	_check(weapon.ammo == weapon.stats.mag_size, "RT4 过一个换弹周期后弹匣仍是满的（%d）" % weapon.ammo)
	_check(finished[0] == finished_at_rt4, "RT4 取消后没有多余的 finished")


## 连射扩散：越打越散，停火自己收回
func _check_spread(weapon: Rifle) -> void:
	var base := weapon.stats.spread_deg
	_check(is_equal_approx(weapon.current_spread_deg(), base), "首发按基础散布走（%.2f 度）" % weapon.current_spread_deg())
	for i in 4:
		await _fire(weapon)
	var bloomed := weapon.current_spread_deg()
	_check(bloomed > base + 0.5, "连射 4 发后扩散涨到 %.2f 度" % bloomed)
	await get_tree().create_timer(1.2).timeout
	var recovered := weapon.current_spread_deg()
	_check(absf(recovered - base) < 0.05, "停火 1.2 秒扩散收回（%.2f 度）" % recovered)

## 受击 / 低血量 / 死亡 / 复活
func _check_damage_and_death(player: Player, hud: Hud, weapon: Rifle) -> void:
	var damage_log := []
	var on_damaged := func(amount: float, dir: Vector3) -> void:
		damage_log.append([amount, dir])
	Events.player_damaged.connect(on_damaged)

	# 正前方 10m 来的伤害：本地坐标里应该是 -Z
	player.take_hit(300.0, player.global_position + Vector3(0, 0, 10))
	_check(is_equal_approx(player.get_node("Health").current, 700.0), "玩家受击后血量 1000 -> %.0f" % player.get_node("Health").current)
	_check(not damage_log.is_empty() and is_equal_approx(damage_log[0][1].z, -1.0), "受击事件带来源方向（正前方）")
	_check(hud.get_node("HpLabel").text.contains("700"), "HUD 血量同步（%s）" % hud.get_node("HpLabel").text)

	player.take_hit(500.0)
	_check(hud.is_low_health(), "血量低于 30% 时 HUD 进入低血量状态")

	# 死亡：设短复活时间，验证流程而不是干等 8 秒
	var died_log := []
	var on_died := func(delay: float, deaths: int) -> void:
		died_log.append([delay, deaths])
	Events.player_died.connect(on_died)
	player.respawn_delay = 0.4
	player.take_hit(500.0)
	_check(player.is_dead(), "血量归零后玩家进入死亡状态")
	_check(not died_log.is_empty() and died_log[0][1] == 1, "死亡事件带死亡次数（%d）" % (died_log[0][1] if not died_log.is_empty() else -1))
	await get_tree().process_frame
	await get_tree().process_frame
	var death_label: Label = hud.get_node("DeathLabel")
	_check(death_label.visible and death_label.text.contains("秒后复活"), "HUD 显示死亡遮罩与复活倒计时")

	# 死亡期间不能动、不能开火
	var ammo_before := weapon.ammo
	var pos_before := player.global_position
	Input.action_press("move_forward")
	Input.action_press("fire")
	for i in 12:
		await get_tree().physics_frame
	Input.action_release("move_forward")
	Input.action_release("fire")
	_check(player.global_position.distance_to(pos_before) < 0.1, "死亡期间无法移动")
	_check(weapon.ammo == ammo_before, "死亡期间无法开火")

	await get_tree().create_timer(0.8).timeout
	_check(not player.is_dead(), "到时间自动复活")
	_check(is_equal_approx(player.get_node("Health").current, 1000.0), "复活后满血")
	_check(player.global_position.distance_to(Vector3(60, 0, 4)) < 0.5, "复活回到出生点（%s）" % player.global_position)
	_check(weapon.ammo == weapon.stats.mag_size, "复活后弹匣补满")
	await _wait_process_frames(2)
	_check(not death_label.visible, "复活后死亡遮罩收起")

	Events.player_damaged.disconnect(on_damaged)
	Events.player_died.disconnect(on_died)

## 阶段 2 修复：打塔没伤害 / 分不清两边塔的阵营
func _check_tower_readability(player: Player, hud: Hud, weapon: Rifle, match_scene: Node) -> void:
	var structures: Node3D = match_scene.get_node("Structures")
	# 用上路的塔做检查，不碰阶段 2 后期要按血量断言的塔
	var red_tower: Tower = structures.get_node("Tower_Red_Top_T1")
	var blue_tower: Tower = structures.get_node("Tower_Blue_Top_T1")
	var camera := _camera_of(player)
	var aim_label: Label = hud.get_node("AimLabel")
	_only_tower(null)
	player.health.reset()
	camera.position = Vector3.ZERO

	# --- 阵营色：整座塔都染色，塔顶和底座还发光 ---
	var red_shaft := red_tower.get_node("Shaft").material_override as StandardMaterial3D
	var blue_shaft := blue_tower.get_node("Shaft").material_override as StandardMaterial3D
	var red_pad := red_tower.get_node("Pad").material_override as StandardMaterial3D
	var red_top := red_tower.get_node("Top").material_override as StandardMaterial3D
	_check(red_shaft.albedo_color.r > red_shaft.albedo_color.b + 0.5, "红塔塔身是红的（%s）" % red_shaft.albedo_color)
	_check(blue_shaft.albedo_color.b > blue_shaft.albedo_color.r + 0.5, "蓝塔塔身是蓝的（%s）" % blue_shaft.albedo_color)
	_check(red_pad.emission_enabled and red_top.emission_enabled, "塔顶和地面底座带阵营色自发光")

	# --- 训练靶不能挡中路 ---
	var lane_blocked := false
	for node in match_scene.get_node("Targets").get_children():
		var dummy := node as Node3D
		if dummy != null and dummy.global_position.x > 54.0 and dummy.global_position.x < 66.0:
			lane_blocked = true
	_check(not lane_blocked, "训练靶都在中路走廊外，不会挡住打塔的射线")

	# --- 敌方塔：真实 hitscan 能打中并掉血 ---
	player.global_position = Vector3(30, 0, 70)
	camera.look_at(Vector3(30, 3.7, 85), Vector3.UP)
	await get_tree().create_timer(0.25).timeout
	await _wait_process_frames(2)
	_check(aim_label.visible and aim_label.text.contains("敌方防御塔"), "准星指着敌塔时显示「敌方防御塔」（%s）" % aim_label.text)
	var hp_before := red_tower.health.current
	await _fire(weapon)
	_check(is_equal_approx(hp_before - red_tower.health.current, 25.0),
		"步枪打敌塔掉 25 血（%.0f -> %.0f）" % [hp_before, red_tower.health.current])

	# --- 我方塔：不掉血 + HUD 提示 ---
	player.global_position = Vector3(30, 0, 52)
	camera.look_at(Vector3(30, 3.7, 65), Vector3.UP)
	await get_tree().create_timer(0.25).timeout
	await _wait_process_frames(2)
	_check(aim_label.visible and aim_label.text.contains("我方防御塔"), "准星指着我方塔时显示「我方防御塔」（%s）" % aim_label.text)

	var friendly_blocks := [0]
	var hit_flags := []
	var on_friendly := func(_target: Node) -> void:
		friendly_blocks[0] += 1
	var on_hit := func(hit: bool) -> void:
		hit_flags.append(hit)
	Events.friendly_fire_blocked.connect(on_friendly)
	Events.hit_confirmed.connect(on_hit)
	var friendly_before := blue_tower.health.current
	await _fire(weapon)
	_check(is_equal_approx(blue_tower.health.current, friendly_before), "我方塔不掉血（%.0f）" % blue_tower.health.current)
	_check(friendly_blocks[0] >= 1, "打我方塔会广播 friendly_fire_blocked")
	_check(hit_flags.size() == 1 and hit_flags[0] == false, "打我方塔不算命中（准星不闪命中标记）")
	await _wait_process_frames(2)
	_check(aim_label.text.contains("无效伤害"), "HUD 当场提示「无效伤害」（%s）" % aim_label.text)
	Events.friendly_fire_blocked.disconnect(on_friendly)
	Events.hit_confirmed.disconnect(on_hit)

	# 收尾：人回出生点、镜头回正，别影响阶段 2 的瞄准
	player.global_position = Vector3(60, 0, 4)
	player.health.reset()
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO

## 阶段 2：三路塔 / 水晶 / 解锁 / 胜负
func _check_structures(player: Player, hud: Hud, weapon: Rifle, match_scene: Node) -> void:
	var structures: Node3D = match_scene.get_node("Structures")
	var health: Health = player.get_node("Health")
	var towers := get_tree().get_nodes_in_group("towers")
	var crystals := get_tree().get_nodes_in_group("crystals")
	_check(towers.size() == 12, "三路各有 2 座塔，共 12 座（实际 %d）" % towers.size())
	_check(crystals.size() == 2, "双方基地各 1 座水晶（实际 %d）" % crystals.size())

	var red_mid_t1: Tower = structures.get_node("Tower_Red_Mid_T1")
	var red_mid_t2: Tower = structures.get_node("Tower_Red_Mid_T2")
	var red_top_t1: Tower = structures.get_node("Tower_Red_Top_T1")
	var blue_mid_t1: Tower = structures.get_node("Tower_Blue_Mid_T1")
	var blue_mid_t2: Tower = structures.get_node("Tower_Blue_Mid_T2")
	var red_crystal: Crystal = structures.get_node("Crystal_Red")
	var blue_crystal: Crystal = structures.get_node("Crystal_Blue")
	_check(red_mid_t1.team == Team.RED and red_mid_t1.lane == 1, "塔的阵营与所在路正确（红/中）")
	_check(blue_mid_t1.team == Team.BLUE, "我方塔是蓝方")

	# --- 友方塔不打自己 ---
	_only_tower(blue_mid_t1)
	health.reset()
	player.global_position = Vector3(56, 0, 52)      # 离蓝中路前塔 13m
	await get_tree().create_timer(1.5).timeout
	_check(is_equal_approx(health.current, 1000.0), "走进我方塔射程内不会被打（HP %.0f）" % health.current)

	# --- 敌方塔在射程内会打玩家 ---
	_only_tower(red_mid_t1)
	health.reset()
	player.global_position = Vector3(56, 0, 60)      # 离红中路前塔 25m，避开蓝塔的遮挡
	await get_tree().create_timer(1.6).timeout
	_check(health.current < 1000.0, "进入敌方塔 30m 内会挨打（HP %.0f）" % health.current)
	var tower_damage := 1000.0 - health.current
	_check(tower_damage >= 150.0 and is_equal_approx(fmod(tower_damage, 150.0), 0.0), "塔每发 150 伤害（1.6 秒内挨了 %d 发）" % int(tower_damage / 150.0))

	# --- 超出射程不打 ---
	health.reset()
	player.global_position = Vector3(56, 0, 54)      # 离塔 31m
	await get_tree().create_timer(1.6).timeout
	_check(is_equal_approx(health.current, 1000.0), "出了 30m 射程塔就不打（HP %.0f）" % health.current)

	# --- 隔墙不打（视线判定） ---
	_only_tower(red_top_t1)
	health.reset()
	player.global_position = Vector3(56, 0, 85)      # 与红上路前塔相距 26m，中间隔着侧翼墙
	await get_tree().create_timer(1.6).timeout
	_check(is_equal_approx(health.current, 1000.0), "隔着墙塔打不到（HP %.0f）" % health.current)

	# --- 塔血条 ---
	_only_tower(red_mid_t1)
	var bar: HealthBar3D = red_mid_t1.get_node("HealthBar")
	_check(bar.visible and is_equal_approx(bar.ratio(), 1.0), "塔顶有满血血条")
	red_mid_t1.health.take_damage(2500.0)
	_check(is_equal_approx(bar.ratio(), 0.5), "掉一半血后血条比例 0.5（实际 %.2f）" % bar.ratio())

	# --- 玩家能打塔、塔被摧毁后停火 ---
	player.global_position = Vector3(60, 0, 70)
	player.health.reset()
	red_mid_t1.health.take_damage(2475.0)            # 剩 25 血，一枪带走
	_camera_of(player).look_at(Vector3(60, 3.5, 85), Vector3.UP)
	await _fire(weapon)
	_check(not red_mid_t1.is_alive(), "玩家可以把塔打掉")
	_check(not bar.visible, "塔被摧毁后血条消失")
	await get_tree().physics_frame
	_check(red_mid_t1.get_node("DamageReceiver").collision_layer == 0, "被摧毁的塔摘掉受击层（留残骸不复活）")
	health.reset()
	await get_tree().create_timer(1.6).timeout
	_check(is_equal_approx(health.current, 1000.0), "被摧毁的塔不再开火（HP %.0f）" % health.current)

	# --- 水晶未解锁：不掉血 + HUD 提示 ---
	var blocked := [0]
	var on_blocked := func(target: Node) -> void:
		if target != null and target.is_in_group("crystals"):
			blocked[0] += 1
	Events.damage_blocked.connect(on_blocked)
	_only_tower(null)
	player.global_position = Vector3(60, 0, 130)
	var crystal_view := _camera_of(player)
	crystal_view.look_at(Vector3(60, 2.0, 140), Vector3.UP)
	_check(red_crystal.is_protected(), "没拆双塔时水晶处于无敌")
	await _fire(weapon)
	_check(blocked[0] >= 1, "打无敌水晶会广播 damage_blocked")
	_check(is_equal_approx(red_crystal.health.current, 6000.0), "无敌水晶不掉血（%.0f）" % red_crystal.health.current)
	await _wait_process_frames(2)
	var crystal_label: Label = hud.get_node("CrystalLabel")
	_check(crystal_label.visible and crystal_label.text.contains("护盾"), "HUD 提示先拆一路双塔")

	# --- 拆掉中路双塔 → 水晶解锁 ---
	red_mid_t2.health.take_damage(9999.0)
	_check(GameState.is_crystal_unlocked(Team.RED), "中路双塔全毁后水晶解锁")
	_check(not red_crystal.is_protected(), "解锁后水晶不再无敌")
	await _fire(weapon)
	_check(red_crystal.health.current < 6000.0, "解锁后水晶能掉血（%.0f）" % red_crystal.health.current)

	# --- 打爆水晶 → 胜利结算 ---
	red_crystal.health.take_damage(red_crystal.health.current - 25.0)
	await _fire(weapon)
	await _wait_process_frames(2)
	_check(GameState.phase == GameState.Phase.ENDED and GameState.result == GameState.Result.WIN, "打爆敌方水晶判胜")
	_check(get_tree().paused, "结算时冻结场景")
	var end_label: Label = hud.get_node("EndLabel")
	_check(end_label.visible and end_label.text.contains("胜利"), "HUD 显示胜利遮罩")
	var frozen_time := GameState.match_time
	await get_tree().create_timer(0.3).timeout
	_check(is_equal_approx(GameState.match_time, frozen_time), "结算后计时停止")

	# --- 失败路径：己方水晶被拆 ---
	get_tree().paused = false
	GameState.phase = GameState.Phase.RUNNING
	GameState.result = GameState.Result.NONE
	blue_mid_t1.health.take_damage(9999.0)
	blue_mid_t2.health.take_damage(9999.0)
	_check(not blue_crystal.is_protected(), "我方水晶在被拆双塔后也会解锁")
	blue_crystal.health.take_damage(9999.0)
	await _wait_process_frames(2)
	_check(GameState.result == GameState.Result.LOSE, "己方水晶被拆判负")
	_check(end_label.text.contains("失败"), "HUD 显示失败遮罩")
	get_tree().paused = false
	Events.damage_blocked.disconnect(on_blocked)

## 只让指定的一座塔工作（null = 全部关掉），其余塔停掉物理帧，保证测试互不干扰
func _only_tower(active: Tower) -> void:
	for node in get_tree().get_nodes_in_group("towers"):
		var tower := node as Tower
		tower.set_physics_process(tower == active)

func _camera_of(player: Player) -> Camera3D:
	return player.get_node("Head/Camera3D") as Camera3D

## 开一枪并等到下一物理帧（射线结果在物理帧内产生）
func _fire(weapon: Rifle) -> void:
	await get_tree().create_timer(weapon.stats.fire_interval() + 0.02).timeout
	weapon.try_fire()
	await get_tree().physics_frame

## 等若干个渲染帧：HUD 的标签是在 _process 里刷新的，信号发完要等它跑一轮
func _wait_process_frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("[PASS] " + label)
	else:
		_failures.append(label)
		print("[FAIL] " + label)
