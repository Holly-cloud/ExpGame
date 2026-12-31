extends Node
## 全局信号总线（Autoload: Events）。
## 只做"广播"，不存任何游戏对象引用。HUD / 音效 / 结算界面订阅它即可，
## 删掉 HUD 游戏照样跑——这是玩法代码与表现代码唯一的连接点。

## 造成伤害。target 是被打的单位（Health 的父节点）。
signal damage_dealt(target: Node, amount: float, source: Node)
## 打到无敌目标（水晶没解锁）：target 是被打的结构。
signal damage_blocked(target: Node)
## 打到友军（自己的塔 / 水晶）：target 是被打的结构。不掉血，只给 HUD 提示。
signal friendly_fire_blocked(target: Node)
## 准星指着的单位变了（没指着任何单位就是 null）。HUD 用它显示敌我 / 血量。
signal aim_target_changed(target: Node)
## 单位死亡。
signal unit_died(unit: Node, team: int)
## 水晶解锁（该阵营某一路双塔全毁），team 是被解锁水晶的阵营。
signal crystal_unlocked(team: int)
## 比赛结束：result 见 GameState.Result，time 用时，towers 拆塔数，deaths 死亡次数。
signal match_ended(result: int, time: float, towers: int, deaths: int)

## 玩家血量变化（HUD 用）。
signal player_health_changed(current: float, maximum: float)
## 玩家弹药变化（HUD 用）。current = 弹匣内剩余，size = 弹匣容量。
signal player_ammo_changed(current: int, size: int)

## 玩家被打了（HUD 受击红晕用）。local_dir = 伤害来源方向（玩家本地坐标，零向量 = 来源未知）。
signal player_damaged(amount: float, local_dir: Vector3)
## 玩家死亡，delay 秒后在出生点复活（HUD 死亡遮罩用）。
signal player_died(delay: float, deaths: int)
## 玩家复活。
signal player_respawned()

## 一次射击是否命中了有效目标（HUD 命中标记用）。
signal hit_confirmed(hit: bool)
## 请求画一条弹道线：from -> to，hit 表示是否命中目标。
signal tracer_requested(from: Vector3, to: Vector3, hit: bool)

## 开了一枪（HUD / 后坐力用）。spread_deg = 这一枪的总散布角。
signal weapon_fired(spread_deg: float)
## 当前总散布变化（连射扩散回落时 HUD 准星要跟着收）。
signal spread_changed(spread_deg: float)
## 换弹开始，duration 秒后结束（HUD 换弹进度用）。
signal reload_started(duration: float)
## 换弹结束。
signal reload_finished()

## 伤害倍率调试开关变化（F3）。enabled = true 表示当前是 ×100。
signal damage_boost_changed(enabled: bool)
