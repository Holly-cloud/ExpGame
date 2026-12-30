class_name Team
extends RefCounted
## 阵营常量与判断工具（阶段 0 只有蓝 / 红两方）。
## 用法：if Team.is_enemy(my_team, other_team): ...

const BLUE := 0
const RED := 1

## 两个阵营不同即为敌人。阶段 0 没有中立单位。
static func is_enemy(a: int, b: int) -> bool:
	return a != b
