class_name Hitbox
extends Area3D
## 受击判定区。射线只查 hitbox 层，命中后由它把伤害转交给同级的 Health。
## 好处：武器代码不关心打的是什么单位；想加"爆头"，多挂一个 Hitbox 并调倍率即可。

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
		push_warning("%s 的 Hitbox 找不到 Health 节点：%s" % [name, health_path])

## 由武器调用：amount 是原始伤害，这里乘上倍率再交给 Health。
## 打在无敌目标（没解锁的水晶）上会广播 damage_blocked，HUD 据此给提示。
func take_damage(amount: float, source: Node) -> void:
	if _health == null:
		return
	var dealt := amount * damage_multiplier
	if not _health.take_damage(dealt, source):
		Events.damage_blocked.emit(_health.get_parent())
		return
	Events.damage_dealt.emit(_health.get_parent(), dealt, source)
