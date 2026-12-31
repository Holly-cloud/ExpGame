extends Node
## 全局比赛状态（Autoload: GameState）。
## 负责：比赛状态、计时、暂停 / 重开、死亡次数、塔与水晶的战况、胜负判定。
## 水晶解锁规则：某阵营某一路的双塔全毁 → 该阵营的水晶可被打（MVP 设计稿 2.2 节）。

const Team = preload("res://scripts/components/team.gd")

enum Phase { IDLE, RUNNING, ENDED }
enum Result { NONE, WIN, LOSE }

## 一局硬时限（秒）：15 分钟。到点还没拆掉敌方水晶就判负，接现有的胜负结算。
const MATCH_TIME_LIMIT := 900.0

var phase: Phase = Phase.IDLE
var result: Result = Result.NONE
## 本局进行时长（秒），暂停时不增长。
var match_time := 0.0
## 结束时的用时，结算面板显示用。
var final_time := 0.0
## 本局死了几次。
var deaths := 0
## 拆掉的敌方塔数。
var towers_destroyed := 0
## 敌方塔总数（塔注册时统计，HUD 显示 "TOWERS 2/6" 用）。
var enemy_tower_total := 0
## 当前兵线波次 / 距离下一波还有几秒（MinionSpawner 每帧写入，HUD 只读）。
var wave_number := 0
var next_wave_in := 0.0
## F4 调试面板是否打开：打开时暂停界面的鼠标点击不要顺手把游戏恢复。
var debug_panel_open := false

var _towers: Array[Node] = []
var _crystals: Array[Node] = []

func _ready() -> void:
	# 暂停 / 结束时本节点仍要能收输入（Esc 继续、回车重开）
	process_mode = Node.PROCESS_MODE_ALWAYS
	start_match()

func _process(delta: float) -> void:
	if phase != Phase.RUNNING or get_tree().paused:
		return
	match_time += delta
	# 硬时限：15 分钟没拆掉敌方水晶就判负（设计稿 6 节）
	if match_time >= MATCH_TIME_LIMIT:
		finish_match(false)

func start_match() -> void:
	phase = Phase.RUNNING
	result = Result.NONE
	match_time = 0.0
	final_time = 0.0
	deaths = 0
	towers_destroyed = 0
	enemy_tower_total = 0
	wave_number = 0
	next_wave_in = 0.0
	_towers.clear()
	_crystals.clear()

func add_death() -> void:
	deaths += 1

func register_tower(tower: Node) -> void:
	_towers.append(tower)
	if tower.team == Team.RED:
		enemy_tower_total += 1

func register_crystal(crystal: Node) -> void:
	_crystals.append(crystal)

## 某阵营某一路是否已被打通（该路两座塔都倒了）。
func is_lane_open(team: int, lane: int) -> bool:
	var total := 0
	var alive := 0
	for tower in _towers:
		if not is_instance_valid(tower) or tower.team != team or tower.lane != lane:
			continue
		total += 1
		if tower.is_alive():
			alive += 1
	return total >= 2 and alive == 0

## 该阵营的水晶是否解锁（任意一路打通即可）。
func is_crystal_unlocked(team: int) -> bool:
	for lane in 3:
		if is_lane_open(team, lane):
			return true
	return false

func notify_tower_destroyed(tower: Node) -> void:
	if tower.team == Team.RED:
		towers_destroyed += 1
	for crystal in _crystals:
		if is_instance_valid(crystal):
			crystal.set_protected(not is_crystal_unlocked(crystal.team))

func notify_crystal_destroyed(crystal: Node) -> void:
	finish_match(crystal.team == Team.RED)

## 结束比赛：冻结场景、放出鼠标，HUD 显示结算遮罩，回车重开。
func finish_match(won: bool) -> void:
	if phase == Phase.ENDED:
		return
	phase = Phase.ENDED
	result = Result.WIN if won else Result.LOSE
	final_time = match_time
	Events.match_ended.emit(result, final_time, towers_destroyed, deaths)
	set_paused(true)

## 暂停 = 冻结场景 + 释放鼠标；继续 = 反过来（窗口没焦点时不抢鼠标）。
func set_paused(paused: bool) -> void:
	get_tree().paused = paused
	var capture := not paused and DisplayServer.window_is_focused()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capture else Input.MOUSE_MODE_VISIBLE

## 重开一局：先解除暂停再重载当前场景。
func restart_match() -> void:
	set_paused(false)
	start_match()
	get_tree().reload_current_scene()

func _unhandled_input(event: InputEvent) -> void:
	# 打完了：只认回车重开，其它输入一概不管（鼠标点一下不会再"继续"）
	if phase == Phase.ENDED:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
			restart_match()
		return
	if event.is_action_pressed("ui_cancel"):
		set_paused(not get_tree().paused)
		get_viewport().set_input_as_handled()
		return
	if not get_tree().paused:
		return
	# 调试面板开着时，点击只归面板（否则点按钮会顺手把游戏恢复）
	if debug_panel_open:
		return
	# 暂停中：鼠标左键继续，回车重开
	if event is InputEventMouseButton and event.pressed:
		set_paused(false)
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ENTER:
		restart_match()
