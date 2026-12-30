extends Node
## 全局比赛状态（Autoload: GameState）。
## 阶段 1 只负责：比赛是否在跑、计时、暂停 / 重开、死亡次数。
## 水晶引用、塔数、胜负判定留到阶段 2（见技术方案 5.2 节）。

enum Phase { IDLE, RUNNING, ENDED }

var phase: Phase = Phase.IDLE
## 本局进行时长（秒），暂停时不增长。
var match_time := 0.0
## 本局死了几次（HUD 死亡遮罩显示用）。
var deaths := 0

func _ready() -> void:
	# 暂停时本节点仍然要能收输入（Esc 继续、回车重开）
	process_mode = Node.PROCESS_MODE_ALWAYS
	start_match()

func _process(delta: float) -> void:
	if phase == Phase.RUNNING and not get_tree().paused:
		match_time += delta

func start_match() -> void:
	phase = Phase.RUNNING
	match_time = 0.0
	deaths = 0

func add_death() -> void:
	deaths += 1

## 暂停 = 冻结场景 + 释放鼠标；继续 = 反过来。
func set_paused(paused: bool) -> void:
	get_tree().paused = paused
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED

## 重开一局：先解除暂停再重载当前场景。
func restart_match() -> void:
	set_paused(false)
	get_tree().reload_current_scene()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
		return
	if not get_tree().paused:
		return
	# 暂停中：鼠标左键继续，回车重开
	if event is InputEventMouseButton and event.pressed:
		set_paused(false)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
		restart_match()
