class_name WeaponStats
extends Resource
## 武器数值资源。所有手感参数都放这里，改数值不用改代码。
## 阶段 0 数值取自《MVP 玩法设计稿》7.1 节。

## 每分钟射速。600 = 每 0.1 秒一发。
@export var rpm := 600.0
## 满伤伤害。
@export var damage := 25.0
## 满伤距离（米），超出后伤害衰减。
@export var full_damage_range := 30.0
## 衰减距离（米），超出后完全无效；同时也是射线长度。
@export var half_damage_range := 60.0
## 散布半角（度）。0 = 绝对精准。
@export var spread_deg := 0.8
## 弹匣容量。
@export var mag_size := 30
## 换弹时间（秒）。
@export var reload_time := 2.0

## 两发之间的最短间隔（秒）。
func fire_interval() -> float:
	return 60.0 / maxf(rpm, 1.0)

## 按距离取伤害：满伤距离内 100%，衰减距离内 50%，更远 0。
func damage_at_distance(distance: float) -> float:
	if distance <= full_damage_range:
		return damage
	if distance <= half_damage_range:
		return damage * 0.5
	return 0.0
