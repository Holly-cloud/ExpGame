extends RefCounted
## 阵营常量与判断工具（蓝 / 红两方）。
## 不声明 class_name：其他脚本用 preload 引用，第一次打开工程不用等全局类缓存生成。
## 用法：const Team = preload("res://scripts/components/team.gd")；if Team.is_enemy(a, b): ...

const BLUE := 0
const RED := 1

## 两个阵营不同即为敌人（没有中立单位）。
static func is_enemy(a: int, b: int) -> bool:
	return a != b
