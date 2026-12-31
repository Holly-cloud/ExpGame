extends CanvasLayer
## F4 调试面板（只在 debug 构建里存在）：一屏看内部真实状态 + 一键重开。
## 只读不写：数据全来自 GameState 字段、节点组计数、组件上的只读缓存；不塞模拟值。
## 发布版禁用：_ready 里 OS.is_debug_build() 为假就直接删掉自己，玩家按不出来。
## 打开时暂停游戏并放开鼠标，避免点按钮的同时开枪；关掉恢复原状。

const Team = preload("res://scripts/components/team.gd")

const SPAWNER_PATH := "../MinionSpawner"
const PLAYER_PATH := "../Player"
const RIFLE_PATH := "Head/Camera3D/Rifle"

## 测试用：强制在非 debug 构建里也保留（正式构建保持 false）。
@export var force_enabled := false

var _open := false
var _label: Label
var _restart: Button
var _refresh_left := 0.0
var _was_paused := false

func _ready() -> void:
	if not is_available():
		queue_free()
		return
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	_build()
	visible = false

## 这个构建里该不该有面板（发布版为 false）。
func is_available() -> bool:
	return OS.is_debug_build() or force_enabled

func _unhandled_input(event: InputEvent) -> void:
	if not is_available():
		return
	if event.is_action_pressed("toggle_debug_panel"):
		set_open(not _open)
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if not _open:
		return
	_refresh_left -= delta
	if _refresh_left <= 0.0:
		_refresh_left = 0.1
		_refresh()

## 开关面板：开 = 暂停 + 放开鼠标；关 = 回到打开前的状态。
func set_open(value: bool) -> void:
	_open = value
	visible = value
	GameState.debug_panel_open = value
	if value:
		_was_paused = get_tree().paused
		GameState.set_paused(true)
		_refresh()
	elif not _was_paused:
		GameState.set_paused(false)

func is_open() -> bool:
	return _open

## 一键重开：走正常重开流程，不另写一套。
func _on_restart() -> void:
	GameState.restart_match()

func _build() -> void:
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var background := ColorRect.new()
	background.name = "Background"
	background.color = Color(0.04, 0.05, 0.07, 0.92)
	background.position = Vector2(24.0, 24.0)
	background.size = Vector2(660.0, 580.0)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(background)

	_label = Label.new()
	_label.name = "DebugText"
	_label.position = Vector2(40.0, 36.0)
	_label.size = Vector2(630.0, 470.0)
	_label.add_theme_font_size_override("font_size", 15)
	_label.add_theme_color_override("font_color", Color(0.85, 0.92, 0.98))
	root.add_child(_label)

	_restart = Button.new()
	_restart.name = "RestartButton"
	_restart.text = "重新开局"
	_restart.position = Vector2(40.0, 520.0)
	_restart.size = Vector2(220.0, 40.0)
	_restart.pressed.connect(_on_restart)
	root.add_child(_restart)

func _refresh() -> void:
	var lines: Array[String] = []
	var player := get_node_or_null(PLAYER_PATH)
	var rifle: Node = player.get_node_or_null(RIFLE_PATH) if player != null else null
	var spawner := get_node_or_null(SPAWNER_PATH)

	lines.append("F4 调试  （按 F4 关闭）")
	lines.append("对局    时间 %.1f / %.0f   阶段 %s   结果 %s" % [
		GameState.match_time, GameState.MATCH_TIME_LIMIT,
		_phase_text(), _result_text()])
	lines.append("波次    第 %d 波   下一波 %.1f 秒" % [GameState.wave_number, GameState.next_wave_in])

	var blue := 0
	var red := 0
	var fighting := 0
	var target_lines: Array[String] = []
	for node in get_tree().get_nodes_in_group("minions"):
		if not is_instance_valid(node):
			continue
		if node.team == Team.BLUE:
			blue += 1
		else:
			red += 1
		if node.target_name != "":
			fighting += 1
		if target_lines.size() < 4:
			target_lines.append("  %s -> %s" % [node.name, node.target_name if node.target_name != "" else "-"])
	lines.append("小兵    蓝方 %d  红方 %d   交战中 %d" % [blue, red, fighting])
	for line in target_lines:
		lines.append(line)

	var alive_towers := 0
	var tower_lines: Array[String] = []
	for node in get_tree().get_nodes_in_group("towers"):
		if node.is_alive():
			alive_towers += 1
		if tower_lines.size() < 4:
			tower_lines.append("  %s -> %s" % [node.name, node.target_name if node.target_name != "" else "-"])
	lines.append("防御塔  已拆 %d/%d   存活 %d" % [GameState.towers_destroyed, GameState.enemy_tower_total, alive_towers])
	for line in tower_lines:
		lines.append(line)

	for crystal in get_tree().get_nodes_in_group("crystals"):
		var team_text := "蓝方" if crystal.team == Team.BLUE else "红方"
		lines.append("水晶 %s  存活 %s  护盾 %s" % [
			team_text, _yes_no(crystal.is_alive()), _yes_no(crystal.is_protected())])

	if player != null:
		var hp: Node = player.get_node_or_null("Health")
		lines.append("玩家    血量 %.0f   死亡 %s   伤害 ×%.0f" % [
			hp.current if hp != null else -1.0, _yes_no(player.is_dead()),
			rifle.damage_multiplier if rifle != null else 0.0])
	if rifle != null:
		lines.append("上一发  距离 %.1f 米   伤害 %.1f   命中 %s" % [
			rifle.last_shot_distance, rifle.last_shot_damage, _yes_no(rifle.last_shot_hit)])
	if spawner != null:
		lines.append("刷兵    开启 %s   状态 %s" % [
			_yes_no(spawner.enabled), _stop_text(spawner.stop_reason())])
	lines.append("帧率    %d" % Engine.get_frames_per_second())

	_label.text = "\n".join(lines)

## 状态值翻译成中文：面板是给开发者看的，但文案统一走中文。
func _phase_text() -> String:
	match GameState.phase:
		GameState.Phase.RUNNING:
			return "进行中"
		GameState.Phase.ENDED:
			return "已结束"
		_:
			return "未开始"

func _result_text() -> String:
	match GameState.result:
		GameState.Result.WIN:
			return "胜利"
		GameState.Result.LOSE:
			return "失败"
		_:
			return "无"

func _yes_no(value: bool) -> String:
	return "是" if value else "否"

## 刷兵器的停刷原因：running / paused / victory / defeat / disabled。
func _stop_text(reason: String) -> String:
	match reason:
		"paused":
			return "暂停"
		"victory":
			return "胜利"
		"defeat":
			return "失败"
		"disabled":
			return "已关闭"
		_:
			return "进行中"
