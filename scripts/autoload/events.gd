extends Node
## 全局信号总线（Autoload: Events）。
## 只做"广播"，不存任何游戏对象引用。HUD / 音效 / 结算界面订阅它即可，
## 删掉 HUD 游戏照样跑——这是玩法代码与表现代码唯一的连接点。

## 造成伤害。target 是被打的单位（Health 的父节点）。
signal damage_dealt(target: Node, amount: float, source: Node)
## 单位死亡。
signal unit_died(unit: Node, team: int)

## 玩家血量变化（HUD 用）。
signal player_health_changed(current: float, maximum: float)
## 玩家弹药变化（HUD 用）。current = 弹匣内剩余，size = 弹匣容量。
signal player_ammo_changed(current: int, size: int)

## 一次射击是否命中了有效目标（HUD 命中标记用）。
signal hit_confirmed(hit: bool)
## 请求画一条弹道线：from -> to，hit 表示是否命中目标。
signal tracer_requested(from: Vector3, to: Vector3, hit: bool)
