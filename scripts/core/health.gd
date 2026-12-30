class_name Health
extends Node
## 可挂载的血量组件。需要血量的单位把它挂成子节点，不需要改单位本身的代码。
## 单位关心"死了要做什么"就连接 died；HUD 关心"掉血了"就连接 changed。

signal changed(current: float, maximum: float)
signal died(source: Node)

## 最大生命值。在检查器里改，或由 .tres 数值资源覆写。
@export var max_hp: float = 100.0
## 无敌时受击不掉血（阶段 1 的水晶护盾会用到这个开关）。
@export var invulnerable := false

var current: float = 0.0

func _ready() -> void:
	# 只在第一次进入场景树时初始化，避免 reset() 之后又被覆盖
	if current <= 0.0:
		current = max_hp

## 扣血。amount <= 0、已死亡或无敌时直接忽略（返回 false），调用方不需要先判断。
func take_damage(amount: float, source: Node = null) -> bool:
	if invulnerable or not is_alive() or amount <= 0.0:
		return false
	current = maxf(current - amount, 0.0)
	changed.emit(current, max_hp)
	if current <= 0.0:
		died.emit(source)
	return true

## 回满血（阶段 0 用于靶子复位）。
func reset() -> void:
	current = max_hp
	changed.emit(current, max_hp)

func is_alive() -> bool:
	return current > 0.0

func ratio() -> float:
	return 0.0 if max_hp <= 0.0 else current / max_hp
