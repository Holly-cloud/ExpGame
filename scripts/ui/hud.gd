extends Control
## 最小 HUD：准星 / 命中标记 / 血量 / 弹药 / 换弹进度 / 受击红晕 / 低血量 / 死亡倒计时 / 暂停。
## 只订阅 Events，不持有任何玩法对象引用——删掉这个节点游戏照样跑。
## 识别准星指着的东西只用节点组和 has_method()，不依赖 Tower / Crystal 等全局类名，
## 第一次打开工程、全局类缓存还没生成时也不会挂。

const Team = preload("res://scripts/components/team.gd")

## 准星四根线离中心的距离与长度（像素）。
const CROSS_GAP := 7.0
const CROSS_LEN := 9.0
## 命中 / 击杀标记的显示时长（秒）。
const HIT_TIME := 0.12
const KILL_TIME := 0.35
## 受击红晕时长（秒）。
const DAMAGE_TIME := 0.45
## 低血量阈值（占总血量比例）。
const LOW_HP_RATIO := 0.3
## 准星扩散换算：每度散布张开多少像素。
const SPREAD_PX_PER_DEG := 6.0

var _hp := 0.0
var _hp_max := 0.0
var _ammo_text := "--"
var _hit_until := 0.0
var _kill_until := 0.0
var _damage_until := 0.0
var _damage_dir := Vector3.ZERO
var _spread := 0.0
## 换弹提示：只由 reload_started / reload_finished 事件开关，进度自己按 delta 走（暂停不动）。
var _reload_showing := false
var _reload_elapsed := 0.0
var _reload_total := 0.0
var _dead := false
var _respawn_left := 0.0
var _deaths := 0
var _ended := false
var _crystal_hint_until := 0.0
## 准星指着的单位（null = 没指着东西），以及"打自己人"提示的结束时间。
var _aim_target: Node = null
var _friendly_until := 0.0

@onready var _hp_label: Label = $HpLabel
@onready var _ammo_label: Label = $AmmoLabel
@onready var _hint_label: Label = $HintLabel
@onready var _pause_label: Label = $PauseLabel
@onready var _reload_label: Label = $ReloadLabel
@onready var _death_label: Label = $DeathLabel
@onready var _end_label: Label = $EndLabel
@onready var _crystal_label: Label = $CrystalLabel
@onready var _aim_label: Label = $AimLabel
## F3 百倍伤害提示：自身状态只由 damage_boost_changed 事件驱动，不引用武器节点。
var _boost_label: Label
## 顶部常驻信息（P0）：比赛倒计时、兵线波次、局内拆塔数、水晶解锁横幅。
## 数据全部读 GameState（autoload）或订阅 Events，HUD 不引用任何玩法节点。
var _clock_label: Label
var _wave_label: Label
var _tower_label: Label
var _unlock_label: Label
## 解锁横幅还能显示几秒 / 一共弹过几次（测试用）。
var _unlock_left := 0.0
var _unlock_shows := 0
## 开局规则提示（只显示几秒，不做教程）。
var _onboarding_label: Label
var _onboarding_left := 0.0

## 剩余不足这么多秒时倒计时变红闪烁。
const CLOCK_WARN_SECONDS := 60.0
const CLOCK_COLOR := Color(0.88, 0.92, 0.96)
const CLOCK_WARN_COLOR := Color(1.0, 0.36, 0.30)
## 解锁横幅显示时长（秒）。
const UNLOCK_BANNER_SECONDS := 3.0
## 开局规则提示显示时长（秒）。
const ONBOARDING_SECONDS := 5.0

func _ready() -> void:
	# 暂停时 HUD 仍要刷新，否则暂停提示框永远不会出现
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.player_health_changed.connect(_on_health_changed)
	Events.player_ammo_changed.connect(_on_ammo_changed)
	Events.hit_confirmed.connect(_on_hit_confirmed)
	Events.unit_died.connect(_on_unit_died)
	Events.player_damaged.connect(_on_player_damaged)
	Events.player_died.connect(_on_player_died)
	Events.player_respawned.connect(_on_player_respawned)
	Events.spread_changed.connect(_on_spread_changed)
	Events.reload_started.connect(_on_reload_started)
	Events.reload_finished.connect(_on_reload_finished)
	Events.match_ended.connect(_on_match_ended)
	Events.damage_blocked.connect(_on_damage_blocked)
	Events.friendly_fire_blocked.connect(_on_friendly_fire_blocked)
	Events.aim_target_changed.connect(_on_aim_target_changed)
	Events.damage_boost_changed.connect(_on_damage_boost_changed)
	Events.crystal_unlocked.connect(_on_crystal_unlocked)
	_boost_label = _build_boost_label()
	_build_top_info()
	_build_onboarding()
	_refresh_labels()

func _process(delta: float) -> void:
	_pause_label.visible = get_tree().paused and not _ended
	_end_label.visible = _ended
	_crystal_label.visible = not _ended and _now() < _crystal_hint_until
	_hint_label.visible = not get_tree().paused and not _dead and not _ended
	_refresh_aim_label()
	if _dead:
		_respawn_left = maxf(_respawn_left - delta, 0.0)
		_death_label.text = "YOU DIED\nrespawning in %.1fs\ndeaths: %d" % [_respawn_left, _deaths]
	_death_label.visible = _dead

	var reloading := _reload_showing
	_reload_label.visible = reloading
	if reloading:
		if not get_tree().paused:
			_reload_elapsed += delta
		var progress := clampf(_reload_elapsed / maxf(_reload_total, 0.01), 0.0, 1.0)
		_reload_label.text = "RELOADING  %d%%" % roundi(progress * 100.0)
	queue_redraw()
	# P0 顶部常驻信息：倒计时 / 波次 / 拆塔数 / 解锁横幅
	_update_clock()
	_update_wave()
	_update_towers()
	_update_unlock(delta)
	_update_onboarding(delta)

func _draw() -> void:
	if _dead:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.35, 0.02, 0.02, 0.55))
	_draw_damage()
	_draw_crosshair()
	_draw_health_bar()

func _draw_crosshair() -> void:
	if _dead:
		return
	var center := size * 0.5
	var color := Color(1.0, 1.0, 1.0, 0.85)
	if _now() < _kill_until:
		color = Color(1.0, 0.32, 0.28)
	elif _now() < _hit_until:
		color = Color(1.0, 0.82, 0.4)
	elif _now() < _friendly_until:
		color = Color(0.4, 0.75, 1.0)   # 打了自己人：准星变蓝，意思是"别打"

	# 连射扩散时准星张开，停火自己收回
	var gap := CROSS_GAP + clampf(_spread * SPREAD_PX_PER_DEG, 0.0, 40.0)
	var tip := gap + CROSS_LEN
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

## 受击反馈：屏幕边缘红晕 + 伤害来源方向的红色弧（来源未知时画整圈）。
func _draw_damage() -> void:
	var left := _damage_until - _now()
	if left <= 0.0:
		return
	var alpha := clampf(left / DAMAGE_TIME, 0.0, 1.0)
	# 一圈一圈往内叠，做出从屏幕边缘往里淡出的红晕
	var steps := 10
	var thickness := 14.0
	for i in steps:
		var fade := 1.0 - float(i) / float(steps)
		var color := Color(0.78, 0.08, 0.08, alpha * 0.16 * fade)
		var offset := float(i) * thickness
		var inner := size.y - offset * 2.0 - thickness * 2.0
		draw_rect(Rect2(offset, offset, size.x - offset * 2.0, thickness), color)
		draw_rect(Rect2(offset, size.y - offset - thickness, size.x - offset * 2.0, thickness), color)
		draw_rect(Rect2(offset, offset + thickness, thickness, inner), color)
		draw_rect(Rect2(size.x - offset - thickness, offset + thickness, thickness, inner), color)

	var line_color := Color(1.0, 0.25, 0.2, alpha)
	if _damage_dir.length_squared() > 0.0001:
		var screen_dir := Vector2(_damage_dir.x, _damage_dir.z).normalized()
		var angle := screen_dir.angle()
		var spot := size * 0.5 + screen_dir * 150.0
		draw_arc(spot, 46.0, angle - 0.5, angle + 0.5, 16, line_color, 6.0)
	else:
		draw_arc(size * 0.5, 150.0, 0.0, TAU, 48, line_color, 4.0)

func _draw_health_bar() -> void:
	var rect := Rect2(44.0, size.y - 96.0, 320.0, 14.0)
	draw_rect(Rect2(rect.position - Vector2(2.0, 2.0), rect.size + Vector2(4.0, 4.0)), Color(0.0, 0.0, 0.0, 0.5))
	draw_rect(rect, Color(0.12, 0.13, 0.16, 0.9))

	var ratio := 0.0 if _hp_max <= 0.0 else clampf(_hp / _hp_max, 0.0, 1.0)
	# 血少偏红、血多偏绿
	var fill := Color(0.92, 0.32, 0.27).lerp(Color(0.38, 0.82, 0.45), ratio)
	if is_low_health() and int(_now() * 6.0) % 2 == 0:
		fill = fill.lightened(0.35)   # 低血量时血条一闪一闪
	draw_rect(Rect2(rect.position, Vector2(rect.size.x * ratio, rect.size.y)), fill)

func is_low_health() -> bool:
	return _hp_max > 0.0 and _hp / _hp_max <= LOW_HP_RATIO and _hp > 0.0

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

func _on_player_damaged(_amount: float, local_dir: Vector3) -> void:
	_damage_until = _now() + DAMAGE_TIME
	_damage_dir = local_dir

func _on_player_died(_delay: float, deaths: int) -> void:
	_dead = true
	_deaths = deaths
	_respawn_left = _delay
	_reload_showing = false

func _on_player_respawned() -> void:
	_dead = false
	_damage_until = 0.0
	_damage_dir = Vector3.ZERO

func _on_spread_changed(spread_deg: float) -> void:
	_spread = spread_deg

func _on_reload_started(duration: float) -> void:
	_reload_showing = true
	_reload_elapsed = 0.0
	_reload_total = duration

func _on_reload_finished() -> void:
	_reload_showing = false
	_reload_elapsed = 0.0

## F3 百倍伤害提示：做得显眼一点，避免以为是自己改坏了数值。
func _build_boost_label() -> Label:
	var label := Label.new()
	label.name = "BoostLabel"
	label.text = "DAMAGE x100"
	label.visible = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.anchor_left = 0.5
	label.anchor_right = 0.5
	label.offset_left = -180.0
	label.offset_right = 180.0
	label.offset_top = 96.0
	label.offset_bottom = 150.0
	label.add_theme_font_size_override("font_size", 40)
	label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.12))
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	label.add_theme_constant_override("outline_size", 6)
	add_child(label)
	return label

func _on_damage_boost_changed(enabled: bool) -> void:
	_boost_label.visible = enabled

## P0 顶部信息：倒计时（正中）、波次（倒计时下方）、拆塔数（右上）、解锁横幅（正中偏下）。
func _build_top_info() -> void:
	_clock_label = _make_label("ClockLabel", "15:00", 44, CLOCK_COLOR)
	_clock_label.anchor_left = 0.5
	_clock_label.anchor_right = 0.5
	_clock_label.offset_left = -120.0
	_clock_label.offset_right = 120.0
	_clock_label.offset_top = 10.0
	_clock_label.offset_bottom = 66.0

	_wave_label = _make_label("WaveLabel", "FIRST WAVE  0:15", 20, Color(0.82, 0.86, 0.92))
	_wave_label.anchor_left = 0.5
	_wave_label.anchor_right = 0.5
	_wave_label.offset_left = -180.0
	_wave_label.offset_right = 180.0
	_wave_label.offset_top = 68.0
	_wave_label.offset_bottom = 94.0

	_tower_label = _make_label("TowerLabel", "TOWERS  0/0", 20, Color(0.82, 0.86, 0.92))
	_tower_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tower_label.anchor_left = 1.0
	_tower_label.anchor_right = 1.0
	_tower_label.offset_left = -260.0
	_tower_label.offset_right = -20.0
	_tower_label.offset_top = 16.0
	_tower_label.offset_bottom = 42.0

	_unlock_label = _make_label("UnlockLabel", "CRYSTAL UNLOCKED", 34, Color(1.0, 0.85, 0.35))
	_unlock_label.anchor_left = 0.5
	_unlock_label.anchor_right = 0.5
	_unlock_label.offset_left = -280.0
	_unlock_label.offset_right = 280.0
	_unlock_label.offset_top = 210.0
	_unlock_label.offset_bottom = 256.0
	_unlock_label.visible = false

## 开局规则提示：一屏三行，5 秒后自动收，不做整页教程。
func _build_onboarding() -> void:
	_onboarding_label = _make_label("OnboardingLabel", "", 22, Color(0.94, 0.97, 0.90))
	_onboarding_label.anchor_left = 0.5
	_onboarding_label.anchor_right = 0.5
	_onboarding_label.offset_left = -390.0
	_onboarding_label.offset_right = 390.0
	_onboarding_label.offset_top = 300.0
	_onboarding_label.offset_bottom = 396.0
	_onboarding_label.text = "DESTROY THE ENEMY CRYSTAL BEFORE 15:00\n3 LANES · 2 TOWERS EACH · CRYSTAL UNLOCKS WHEN BOTH TOWERS FALL\nWASD MOVE · SPACE JUMP · LMB FIRE · R RELOAD"
	_onboarding_left = ONBOARDING_SECONDS

## 开局提示倒计时：暂停时不走，到点自己收起。
func _update_onboarding(delta: float) -> void:
	if _onboarding_left <= 0.0:
		_onboarding_label.visible = false
		return
	if not get_tree().paused:
		_onboarding_left -= delta
	_onboarding_label.visible = true

## 生成一个 HUD 文字节点（英文文案：引擎自带字体没有中文字形）。
func _make_label(label_name: String, text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.name = label_name
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0))
	label.add_theme_constant_override("outline_size", 5)
	add_child(label)
	return label

## 倒计时：读 GameState.match_time（HUD 不存任何时间常量，满值来自 MATCH_TIME_LIMIT）。
func _update_clock() -> void:
	var left := maxf(GameState.MATCH_TIME_LIMIT - GameState.match_time, 0.0)
	var seconds := int(ceil(left))
	_clock_label.text = "%02d:%02d" % [seconds / 60, seconds % 60]
	var warning := left < CLOCK_WARN_SECONDS and GameState.phase == GameState.Phase.RUNNING
	_clock_label.add_theme_color_override("font_color", CLOCK_WARN_COLOR if warning else CLOCK_COLOR)
	# 不足 1 分钟：变红 + 慢闪，提醒"要超时了"
	var blink_off := warning and int(Time.get_ticks_msec() / 400) % 2 == 1
	_clock_label.modulate.a = 0.35 if blink_off else 1.0

## 波次：数据由 MinionSpawner 写进 GameState，HUD 只读。
func _update_wave() -> void:
	var next_seconds := int(ceil(maxf(GameState.next_wave_in, 0.0)))
	if GameState.wave_number <= 0:
		_wave_label.text = "FIRST WAVE  00:%02d" % next_seconds
	else:
		_wave_label.text = "WAVE %d   NEXT 00:%02d" % [GameState.wave_number, next_seconds]

## 拆塔数：和结算面板同一个口径（GameState.towers_destroyed）。
func _update_towers() -> void:
	_tower_label.text = "TOWERS  %d/%d" % [GameState.towers_destroyed, GameState.enemy_tower_total]

## 解锁横幅：收到 crystal_unlocked 才弹一次，3 秒后自己收起（暂停时不走）。
func _update_unlock(delta: float) -> void:
	if _unlock_left <= 0.0:
		_unlock_label.visible = false
		return
	if not get_tree().paused:
		_unlock_left -= delta
	_unlock_label.visible = true

func _on_crystal_unlocked(_team: int) -> void:
	_unlock_shows += 1
	_unlock_left = UNLOCK_BANNER_SECONDS
	_unlock_label.visible = true

## 结算：胜/负 + 用时 + 拆塔数 + 死亡次数。
func _on_match_ended(result: int, time: float, towers: int, deaths: int) -> void:
	_ended = true
	var title := "VICTORY" if result == GameState.Result.WIN else "DEFEAT"
	_end_label.text = "%s\n\ntime  %d:%02d\ntowers destroyed  %d\ndeaths  %d\n\nEnter to restart" % [
		title, int(time) / 60, int(time) % 60, towers, deaths
	]

## 打了还没解锁的水晶：提示先拆塔。
func _on_damage_blocked(target: Node) -> void:
	if target != null and target.is_in_group("crystals"):
		_crystal_hint_until = _now() + 2.0
		_crystal_label.text = "CRYSTAL SHIELDED  -  destroy both towers in one lane"

## 打了自己人：准星变蓝 + 文字提示，玩家立刻知道"这座塔是我方的"。
func _on_friendly_fire_blocked(_target: Node) -> void:
	_friendly_until = _now() + 0.8

func _on_aim_target_changed(target: Node) -> void:
	_aim_target = target

## 准星指着的单位：显示敌我 + 血量，塔和水晶一眼分清是哪一边的。
func _refresh_aim_label() -> void:
	if _aim_target == null or not is_instance_valid(_aim_target) or get_tree().paused or _ended or _dead:
		_aim_label.visible = false
		return
	var friendly: bool = _aim_target.has_method("get_team") and _aim_target.get_team() == Team.BLUE
	var info := _describe_target(_aim_target, friendly)
	var text: String = info["text"]
	if _now() < _friendly_until:
		text += "   NO DAMAGE"
	_aim_label.text = text
	_aim_label.add_theme_color_override("font_color", info["color"])
	_aim_label.visible = true

## 返回 {text, color}。敌人红、自己人蓝。
## 类型靠节点组识别：塔在 towers、水晶在 crystals、训练靶在 dummies，HUD 不认识具体脚本。
func _describe_target(target: Node, friendly: bool) -> Dictionary:
	var kind := "TARGET"
	if target.is_in_group("towers"):
		kind = "TOWER"
	elif target.is_in_group("crystals"):
		kind = "CRYSTAL"
	elif target.is_in_group("dummies"):
		kind = "TRAINING TARGET"
	elif target.is_in_group("minions"):
		kind = "MINION"
	var text := ("FRIENDLY " if friendly else "ENEMY ") + kind
	var health := target.get_node_or_null("Health")
	if health != null:
		text += "   %d / %d" % [roundi(float(health.get("current"))), roundi(float(health.get("max_hp")))]
	if target.is_in_group("crystals") and target.has_method("is_protected") and target.is_protected():
		text += "   SHIELDED"
	var color := Color(0.42, 0.76, 1.0) if friendly else Color(1.0, 0.4, 0.33)
	return {"text": text, "color": color}

func _refresh_labels() -> void:
	_hp_label.text = "HP  %d / %d" % [roundi(_hp), roundi(_hp_max)]
	_ammo_label.text = _ammo_text
	# 低血量：血量数字变红并闪烁
	if is_low_health():
		var blink := 0.55 + 0.45 * absf(sin(_now() * 5.0))
		_hp_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.3, blink))
	else:
		_hp_label.add_theme_color_override("font_color", Color(0.93, 0.96, 1.0, 1.0))

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0
