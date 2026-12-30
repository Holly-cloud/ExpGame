class_name Hud
extends Control
## 最小 HUD：准星 / 命中标记 / 玩家血量条 / 弹药 / 暂停提示。
## 只订阅 Events，不持有任何玩法对象引用——删掉这个节点游戏照样跑。

## 准星四根线离中心的距离与长度（像素）。
const CROSS_GAP := 7.0
const CROSS_LEN := 9.0
## 命中 / 击杀标记的显示时长（秒）。
const HIT_TIME := 0.12
const KILL_TIME := 0.35

var _hp := 0.0
var _hp_max := 0.0
var _ammo_text := "--"
var _hit_until := 0.0
var _kill_until := 0.0

@onready var _hp_label: Label = $HpLabel
@onready var _ammo_label: Label = $AmmoLabel
@onready var _hint_label: Label = $HintLabel
@onready var _pause_label: Label = $PauseLabel

func _ready() -> void:
	# 暂停时 HUD 仍要刷新，否则暂停提示框永远不会出现
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.player_health_changed.connect(_on_health_changed)
	Events.player_ammo_changed.connect(_on_ammo_changed)
	Events.hit_confirmed.connect(_on_hit_confirmed)
	Events.unit_died.connect(_on_unit_died)
	_refresh_labels()

func _process(_delta: float) -> void:
	_pause_label.visible = get_tree().paused
	_hint_label.visible = not get_tree().paused
	queue_redraw()

func _draw() -> void:
	_draw_crosshair()
	_draw_health_bar()

func _draw_crosshair() -> void:
	var center := size * 0.5
	var color := Color(1.0, 1.0, 1.0, 0.85)
	if _now() < _kill_until:
		color = Color(1.0, 0.32, 0.28)
	elif _now() < _hit_until:
		color = Color(1.0, 0.82, 0.4)

	var gap := CROSS_GAP
	var tip := CROSS_GAP + CROSS_LEN
	draw_line(center + Vector2(gap, 0.0), center + Vector2(tip, 0.0), color, 2.0)
	draw_line(center + Vector2(-gap, 0.0), center + Vector2(-tip, 0.0), color, 2.0)
	draw_line(center + Vector2(0.0, gap), center + Vector2(0.0, tip), color, 2.0)
	draw_line(center + Vector2(0.0, -gap), center + Vector2(0.0, -tip), color, 2.0)
	draw_circle(center, 1.5, color)

	# 击杀：额外画一个 X
	if _now() < _kill_until:
		var d := CROSS_GAP + CROSS_LEN * 0.6
		draw_line(center + Vector2(-d, -d), center + Vector2(d, d), color, 2.0)
		draw_line(center + Vector2(-d, d), center + Vector2(d, -d), color, 2.0)

func _draw_health_bar() -> void:
	var rect := Rect2(44.0, size.y - 96.0, 320.0, 14.0)
	draw_rect(Rect2(rect.position - Vector2(2.0, 2.0), rect.size + Vector2(4.0, 4.0)), Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(rect, Color(0.12, 0.13, 0.16, 0.9))

	var ratio := 0.0 if _hp_max <= 0.0 else clampf(_hp / _hp_max, 0.0, 1.0)
	# 血少偏红、血多偏绿
	var fill := Color(0.92, 0.32, 0.27).lerp(Color(0.38, 0.82, 0.45), ratio)
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * ratio, rect.size.y)), fill)

func _on_health_changed(current: float, maximum: float) -> void:
	_hp = current
	_hp_max = maximum
	_refresh_labels()

func _on_ammo_changed(current: int, size_of_mag: int) -> void:
	_ammo_text = "%d / %d" % [current, size_of_mag]
	_refresh_labels()

func _on_hit_confirmed(hit: bool) -> void:
	if hit:
		_hit_until = _now() + HIT_TIME

func _on_unit_died(_unit: Node, _team: int) -> void:
	_kill_until = _now() + KILL_TIME

func _refresh_labels() -> void:
	_hp_label.text = "HP  %d / %d" % [roundi(_hp), roundi(_hp_max)]
	_ammo_label.text = _ammo_text

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
