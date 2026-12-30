# FPS-MOBA · 阶段 0 骨架（灰盒靶场）

3D 第一人称射击 + 三路推塔游戏的**阶段 0 工程骨架**：Godot 4 + 纯 GDScript + 零插件。
本阶段只做三件事：**能跑起来、能被读懂、能被验证**——能走能跳能开枪，能打靶并有命中反馈，有一块三路灰盒地图和一个最小 HUD。

> 兵线、防御塔、水晶、胜负结算属于阶段 1，**本阶段没有实现**（见文末「已知限制」）。

---

## 1. 环境与安装

| 项 | 说明 |
| --- | --- |
| 引擎 | **Godot 4.3 稳定版（标准版，非 .NET）**，官网下载压缩包解压即用，不需要安装 |
| 插件 | 无（`addons/` 为空） |
| 导出模板 | 只在「导出可执行文件」时需要，一次性下载约 1 GB |

打开项目：Godot 启动器 → `Import` → 选中本目录的 `project.godot` → `F5` 运行。

## 2. 运行方式

```bash
godot --path .                 # 直接运行游戏
godot --path . --editor        # 打开编辑器
godot --path . -e -w           # 打开编辑器并加载主场景

# 无头跑 200 帧后退出：只想确认"启动没报错"时用
godot --headless --path . --quit-after 200

# 自动验收（26 项真实物理/射击检查，逐条打印 PASS/FAIL）
godot --headless --path . res://tests/smoke_test.tscn
```

> **新克隆 / 新拷入的工程先导入一次**（生成 `.godot/` 里的类缓存，否则自定义 `class_name` 会报"找不到类型"）：
> `godot --headless --path . --import`。用编辑器打开项目会自动完成同样的导入。

## 3. 操作

| 输入 | 作用 |
| --- | --- |
| `W A S D` | 移动（6 m/s，带加减速平滑） |
| `Space` | 跳跃 |
| 鼠标 | 转视角（`Esc` 前的鼠标被捕获） |
| 鼠标左键 | 射击（600 RPM 全自动，弹匣 30 发） |
| `R` | 换弹（2 秒） |
| `Esc` | 暂停 / 继续（暂停时释放鼠标） |
| 暂停时 `Enter` | 重开一局 |

靶场里有 4 个靶子：中路上 3 个（距出生点 12 / 22 / 28 m，满伤，4 发击毁）、远端 1 个（48 m，半伤，8 发）。
靶子被击毁后 2 秒自动复位，方便连续测试。

## 4. 目录结构（阶段 0 实际存在的文件）

```
project.godot                 项目设置：输入映射、碰撞层名、Autoload、窗口 1600x900
export_presets.cfg            Linux / Windows 导出配置
assets/materials/*.tres       灰盒材质（只调颜色，改这里即可）
resources/weapons/rifle.tres  步枪数值（改数值不改代码）
scenes/main.tscn              入口场景，只做加载
scenes/match/match.tscn       一局：地图 + 玩家 + 靶子 + 弹道线 + HUD
scenes/map/map_graybox.tscn   地图壳（几何由脚本生成，见 scripts/world/graybox_map.gd）
scenes/actors/player.tscn     玩家：CharacterBody3D + Head + Camera3D + Rifle + Health
scenes/actors/dummy_target.tscn  靶子：StaticBody3D + Mesh + Health + Hitbox
scenes/combat/rifle.tscn      武器节点（挂在相机下）
scenes/ui/hud.tscn            HUD：准星、血量、弹药、提示、暂停面板
scripts/autoload/events.gd    全局信号总线（HUD 与玩法唯一的连接点）
scripts/autoload/game_state.gd 比赛状态 / 计时 / 暂停 / 重开
scripts/core/team.gd          阵营常量
scripts/core/health.gd        可挂载血量组件
scripts/core/hitbox.gd        受击判定区（伤害倍率在这里）
scripts/combat/weapon_stats.gd  武器数值 Resource
scripts/combat/hitscan_weapon.gd 瞬时射线武器（含射速、弹药、换弹、散布）
scripts/combat/tracer.gd      弹道线可视化（零资产）
scripts/actors/player_controller.gd 第一人称移动 + 视角 + 开火输入
scripts/actors/dummy_target.gd 靶子：闪白、击毁、复位
scripts/world/graybox_map.gd  三路地图数据表 + 几何生成
scripts/ui/hud.gd             自绘准星/血条 + 订阅 Events
tests/smoke_test.tscn/.gd     无头冒烟测试（不参与导出）
docs/阶段0验收摘要.md          验收对照表与复现步骤
```

## 5. 手感与数值调参位置

| 想改什么 | 改哪里 |
| --- | --- |
| 移动速度 / 加速度 / 空中控制 / 跳跃 / 重力 / 鼠标灵敏度 / 俯仰上限 | `scenes/actors/player.tscn` → `Player` 检查器（`player_controller.gd` 的 `@export`） |
| FOV、近裁面 | `scenes/actors/player.tscn` → `Head/Camera3D` |
| 伤害 / 射速 / 射程 / 散布 / 弹匣 / 换弹 | `resources/weapons/rifle.tres`（运行中改也即时生效） |
| 玩家血量 | `player.tscn` → `Health.max_hp` |
| 靶子血量 / 复位时间 / 闪白时长 | `dummy_target.tscn` → `Health.max_hp` / `DummyTarget` 检查器 |
| 地图尺寸、三条路位置、横廊与墙体 | `scripts/world/graybox_map.gd` 顶部的常量（纯数据，改数字即可） |
| HUD 配色 / 张什么样 | `scripts/ui/hud.gd` 的 `_draw()`；文字在 `hud.tscn` |

## 6. 读代码前需要知道的四条约定

1. **射线只查 `world` + `hitbox` 两层**（`hit_mask = 1 | 16`），命中后交给 `Hitbox` 判断阵营与倍率。
   好处：武器代码不认识任何单位类型；要加"爆头"，多挂一个 `Hitbox` 调倍率即可。
2. **射线起点是相机中心**（保证"准星指哪打哪"），弹道线起点比相机偏右下 0.6 m，只是为了让线可见。
3. **HUD 只订阅 `Events`**，不持有玩家/靶子引用；删掉 `UI` 节点游戏照常运行。
4. **地图是数据表生成的**：`graybox_map.gd` 里 `BLOCKED_X`（侧翼）与 `BLOCKED_Z`（基地/横廊之外）
   两组区间决定墙体，改地图不用在编辑器里拖节点。

## 7. 调试手段

| 场景 | 手段 |
| --- | --- |
| 射线/碰撞不对 | 编辑器 `调试 → 可见碰撞形状`，直接看碰撞体与射线落点 |
| 逻辑不对 | 下断点，`F5` 启动后在调试器看局部变量 |
| 帧率/耗时 | `调试器 → 分析器 / 监视器` |
| 启动有报错 | 终端跑 `godot --path . 2>&1 \| tee run.log` 看 stderr |
| 回归验收 | `godot --headless --path . res://tests/smoke_test.tscn`（退出码 0 = 全过） |

## 8. 导出可执行文件

```bash
# 首次：编辑器 → 编辑器菜单 → 管理导出模板 → 下载并安装（约 1 GB）
godot --headless --path . --export-release "Linux/X11" build/linux/fps-moba.x86_64
godot --headless --path . --export-release "Windows Desktop" build/windows/fps-moba.exe
```

`export_presets.cfg` 已配置好两个预设（PCK 内嵌，产物是单文件）。
`build/` 已被 `.gitignore` 忽略，不进版本库。

## 9. 阶段 0 范围与已知限制

**已实现**：第一人称移动/跳跃/视角、hitscan 射击（射速/弹药/换弹/散布/距离衰减）、
弹道线 + 受击闪白 + 准星命中反馈、可复位靶子、三路灰盒地图（侧翼封闭）、
最小 HUD（血量/弹药/准星/暂停）、暂停与重开、无头冒烟测试。

**本阶段刻意没做**（按任务要求不提前实现）：小兵与兵线、防御塔、水晶、胜负结算、
泉水回血、玩家死亡与复活。因此玩家 1000 HP 在本阶段不会被扣，血量条恒定满值。

**其他限制**：

- HUD 文案用英文：Godot 内置字体不含中文字形，直接写中文会显示方块。
  要中文 UI，往 `assets/fonts/` 放一个 CJK 字体（如 Noto Sans SC）并在主题里指定即可。
- 靶子击毁后是"隐藏 + 2 秒复位"，真实单位在阶段 1 是"死亡即移除"。
- 没有音效、没有第一人称枪模型、没有小地图——都在阶段 2/3。

## 10. 与两份设计文档的差异（取舍记录）

1. **数值**取《MVP 玩法设计稿》7.1 节：25 伤 / 600 RPM / 30 发 / 30 m 满伤、30–60 m 半伤。
   技术方案 3.5 节的 18 伤 / 400 RPM 是更早的占位值，未采用。
2. **碰撞层**：技术方案正文把 `hitbox` 列为第 5 层，但示例代码写的是 `1 | 32`（第 6 层）。
   本项目统一为**第 5 层（值 16）**，`trigger` 为第 6 层。
3. 阶段 0 **没有塔/兵/水晶**，所以验收标准里与之相关的 4 条本阶段未验（详见验收摘要）。
