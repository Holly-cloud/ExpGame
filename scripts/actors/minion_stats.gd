extends Resource
## 小兵数值。一个兵种一个 .tres（resources/minions/melee.tres、ranged.tres）。
## 数值取自《MVP 玩法设计稿》4.2 节：近战 300 血/20 伤/1.0s/2m，远程 180 血/25 伤/1.25s/14m，移速都是 4.0。
## 改数值只改 .tres，不动脚本。

## 给 HUD / 调试看的中文名。
@export var display_name := "近战兵"
@export var max_hp := 300.0
@export var damage := 20.0
## 两次攻击的间隔（秒）。
@export var attack_interval := 1.0
## 攻击距离（米）。
@export var attack_range := 2.0
## 移动速度（米/秒）。
@export var move_speed := 4.0
## 打建筑（塔）时的伤害倍率：设计稿要求 ×0.5（塔有结构减伤）。
@export var structure_damage_scale := 0.5
## 灰盒外观：颜色（会被阵营色覆盖）与身体高度。
@export var color := Color(0.35, 0.62, 1.0)
@export var body_height := 1.6
