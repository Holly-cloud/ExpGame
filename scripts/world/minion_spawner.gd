extends Node
## 兵线刷兵（MinionSpawner）：0:15 首波，之后每 30 秒一波，三路同时刷。
## 每波 3 近战 + 1 远程；红方每 3 波多 1 个近战，上限 +3（最多 6 近战 + 1 远程 = 7 兵）。
## 暂停或比赛结束（胜负结算）后停刷；数值全部来自 resources/minions/ 的两个 .tres。

const Team = preload("res://scripts/components/team.gd")
const MinionStats = preload("res://scripts/actors/minion_stats.gd")

const FIRST_WAVE_DELAY := 15.0
const WAVE_INTERVAL := 30.0
## 三条路的中心 X，和地图数据表一致。
const LANE_X := [30.0, 60.0, 90.0]
## 每波基础近战数 / 红方成长上限。
const BASE_MELEE := 3
const MAX_EXTRA_MELEE := 3
## 出兵点与终点：基地门口出发，走到对方基地门口（小兵不进基地平台）。
const SPAWN_Z_BLUE := 16.0
const SPAWN_Z_RED := 134.0
const GOAL_Z_BLUE := 132.0
const GOAL_Z_RED := 18.0
## 站位间距：近战一列排开，远程站在后面。
const MELEE_SPACING := 1.6
const RANGED_BACK := 2.6

@export var melee_scene: PackedScene
@export var ranged_scene: PackedScene
@export var melee_stats: MinionStats
@export var ranged_stats: MinionStats
## 关掉就不刷兵（冒烟测试会先关掉，避免小兵干扰别的用例）。
@export var enabled := true

## 已经刷出的波数（第 1 波 = 1）。
var current_wave := 0
## 还有多少秒到下一波。
var time_to_next := FIRST_WAVE_DELAY

func _ready() -> void:
	# 不配也能跑：默认就是仓库里那两个场景 / 数值
	if melee_scene == null:
		melee_scene = load("res://scenes/actors/minion.tscn")
	if ranged_scene == null:
		ranged_scene = load("res://scenes/actors/minion.tscn")
	if melee_stats == null:
		melee_stats = load("res://resources/minions/melee.tres")
	if ranged_stats == null:
		ranged_stats = load("res://resources/minions/ranged.tres")
	publish()

func _process(delta: float) -> void:
	advance(delta)

## 推进时钟。测试直接调它，不用真等 30 秒。
func advance(delta: float) -> void:
	if not is_spawning():
		return
	time_to_next -= delta
	while time_to_next <= 0.0:
		spawn_wave()
		time_to_next += WAVE_INTERVAL
	publish()

## 把波次状态播给 HUD：只写 GameState，HUD 不去找刷兵器。
func publish() -> void:
	GameState.wave_number = current_wave
	GameState.next_wave_in = maxf(time_to_next, 0.0)

## 停刷原因（F4 面板读）：空串 = 正在刷，否则是停下来的原因。
func stop_reason() -> String:
	if not enabled:
		return "disabled"
	if get_tree().paused:
		return "paused"
	if GameState.phase != GameState.Phase.RUNNING:
		if GameState.result == GameState.Result.WIN:
			return "victory"
		if GameState.result == GameState.Result.LOSE:
			return "defeat"
		return "not running"
	return ""

## 现在该不该刷兵：开着 + 比赛进行中 + 没暂停。
func is_spawning() -> bool:
	return enabled and GameState.phase == GameState.Phase.RUNNING and not get_tree().paused

## 这一波某方该出几个近战：蓝方固定 3，红方每 3 波 +1，最多 +3。
func melee_count(team: int, wave: int) -> int:
	if team == Team.BLUE:
		return BASE_MELEE
	var extra := int(floor((wave - 1) / 3.0))
	return BASE_MELEE + mini(extra, MAX_EXTRA_MELEE)

## 刷一波（三路 × 双方），返回这一波一共刷了几个兵。
func spawn_wave() -> int:
	if not is_spawning():
		return 0
	current_wave += 1
	var total := 0
	for lane_x in LANE_X:
		for team in [Team.BLUE, Team.RED]:
			total += _spawn_lane(team, lane_x, current_wave)
	return total

func _spawn_lane(team: int, lane_x: float, wave: int) -> int:
	var to_blue := team == Team.BLUE
	var facing := 1.0 if to_blue else -1.0
	var spawn_z: float = SPAWN_Z_BLUE if to_blue else SPAWN_Z_RED
	var goal_z: float = GOAL_Z_BLUE if to_blue else GOAL_Z_RED
	var melee := melee_count(team, wave)
	for i in melee:
		_spawn(melee_scene, melee_stats, team, lane_x, spawn_z - facing * i * MELEE_SPACING, goal_z)
	_spawn(ranged_scene, ranged_stats, team, lane_x, spawn_z - facing * (melee * MELEE_SPACING + RANGED_BACK), goal_z)
	return melee + 1

func _spawn(scene: PackedScene, stats: MinionStats, team: int, lane_x: float, z: float, goal_z: float) -> void:
	var minion: Node3D = scene.instantiate()
	minion.stats = stats
	minion.team = team
	minion.lane_x = lane_x
	minion.goal_z = goal_z
	minion.position = Vector3(lane_x, 0.9, z)
	_parent().add_child(minion)

## 小兵挂在兄弟节点 Minions 下（不存在就挂在刷兵器旁边）。
func _parent() -> Node:
	var node := get_node_or_null("../Minions")
	return node if node != null else get_parent()
