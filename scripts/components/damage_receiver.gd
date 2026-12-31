extends Area3D
## 受击判定区。射线只查第 5 层（层名 damage_receiver），命中后由它把伤害转交给同级的 Health。
## 好处：武器代码不关心打的是什么单位；想加"爆头"，多挂一个 DamageReceiver 并调倍率即可。

const Team = preload("res://scripts/components/team.gd")
const Health = preload("res://scripts/components/health.gd")

## 所属阵营，见 Team。
@export var team: int = Team.RED
## 伤害倍率（1.0 = 正常，2.0 = 爆头/弱点）。
@export var damage_multiplier := 1.0
## 伤害最终交给哪个 Health 节点。
@export var health_path: NodePath = ^"../Health"

var _health: Health

func _ready() -> void:
	_health = get_node_or_null(health_path) as Health
	if _health == null:
		push_warning("%s 的 DamageReceiver 找不到 Health 节点：%s" % [name, health_path])

## 由武器 / 小兵调用：amount 是原始伤害，这里乘上倍率再交给 Health。
## 返回 true = 真的造成了伤害（HUD 的命中标记用它）。
## 三种打不动的情况：
##   打自己人        → friendly_fire_blocked（我方塔 / 水晶不能被自己拆）
##   打无敌的水晶    → damage_blocked
func take_damage(amount: float, source: Node) -> bool:
	if _health == null:
		return false
	if not _is_hostile(source):
		Events.friendly_fire_blocked.emit(_health.get_parent())
		return false
	var dealt := amount * damage_multiplier
	if not _health.take_damage(dealt, source):
		Events.damage_blocked.emit(_health.get_parent())
		return false
	Events.damage_dealt.emit(_health.get_parent(), dealt, source)
	return true

## 来源和我是不是敌人。来源没实现 get_team()（比如环境伤害）就当作敌人处理。
func _is_hostile(source: Node) -> bool:
	if source == null or not source.has_method("get_team"):
		return true
	return Team.is_enemy(source.get_team(), team)
