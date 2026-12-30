# FPS-MOBA · 阶段 1 手感打磨（灰盒靶场）

3D 第一人称射击 + 三路推塔游戏的**阶段 1 可玩构建**：Godot 4 + 纯 GDScript + 零插件。
本阶段只做一件事：**把已有的移动、跳跃、射击、换弹、命中与受击反馈、死亡复活、HUD 调到能玩，并且每个手感参数都能在检查器里改**。

> 兵线、防御塔、水晶、胜负结算属于阶段 2，**本阶段没有实现**（见文末「已知限制」）。
> 阶段 0 的工程骨架说明仍然有效，本文已按阶段 1 更新；阶段划分口径见 `docs/阶段1验收摘要.md` 第零节。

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

# 自动验收（51 项真实物理/射击/手感检查，逐条打印 PASS/FAIL）
godot --headless --path . res://tests/smoke_test.tscn
```

> **新克隆 / 新拷入的工程先导入一次**（生成 `.godot/` 里的类缓存，否则自定义 `class_name` 会报"找不到类型"）：
> `godot --headless --path . --import`。用编辑器打开项目会自动完成同样的导入。

## 3. 操作

| 输入 | 作用 |
| --- | --- |
| `W A S D` | 移动（6 m/s，起步加速、松键刹车） |
| `Space` | 跳跃（按住大跳、轻点小跳；落地前按会缓冲） |
| 鼠标 | 转视角（`Esc` 前的鼠标被捕获） |
| 鼠标左键 | 射击（600 RPM 全自动，弹匣 30 发；连射会变散、有后坐力） |
| `R` | 换弹（2 秒，HUD 显示百分比进度） |
| `Esc` | 暂停 / 继续（暂停时释放鼠标） |
| 暂停时 `Enter` | 重开一局 |
| `F1` | **训练键**：自伤 200（看受击红晕、低血量提示） |
| `F2` | **训练键**：直接死亡（看 8 秒复活流程） |

靶场里有 4 个靶子：中路上 3 个（距出生点 12 / 22 / 28 m，满伤，4 发击毁）、远端 1 个（48 m，半伤，8 发）。
靶子被击毁后 2 秒自动复位，方便连续测试。

死亡与复活：血量归零后屏幕变红并显示 `YOU DIED` 与倒计时，**8 秒后**在出生点满血复活（弹匣同时补满）；
死亡期间不能移动、不能开火。靶场里没有会反击的单位，所以想验证这条链路请按 `F2`。

## 4. 目录结构（阶段 1 实际存在的文件）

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
scripts/combat/weapon_stats.gd  武器数值 Resource（含连射扩散）
scripts/combat/hitscan_weapon.gd 瞬时射线武器（射速、弹药、换弹、散布、连射扩散）
scripts/combat/tracer.gd      弹道线可视化（零资产）
scripts/actors/player_controller.gd 第一人称移动 / 跳跃 / 视角 / 开火 / 后坐力 / 受击 / 死亡复活
scripts/actors/dummy_target.gd 靶子：闪白、击毁、复位
scripts/world/graybox_map.gd  三路地图数据表 + 几何生成
scripts/ui/hud.gd             自绘准星/血条 + 受击红晕 + 换弹进度 + 死亡遮罩
tests/smoke_test.tscn/.gd     无头冒烟测试（51 项，不参与导出）
docs/阶段0验收摘要.md          阶段 0 验收对照表与复现步骤（历史记录）
docs/阶段1验收摘要.md          阶段 1 验收清单、参数化清单与取舍记录
```

## 5. 手感与数值调参位置

| 想改什么 | 改哪里 |
| --- | --- |
| 移动速度 / 地面加速 / 刹车 / 空中加速 / 跳跃 / 重力 / 鼠标灵敏度 / 俯仰上限 | `scenes/actors/player.tscn` → `Player` 检查器（`player_controller.gd` 的 `@export`） |
| 土狼时间 / 跳跃缓冲 / 跳跃截断（短按小跳） | 同上 |
| 后坐力：每发上抬 / 左右随机 / 回正速度 | 同上 |
| 复活时间 / 训练自伤伤害 | 同上 |
| FOV、近裁面 | `scenes/actors/player.tscn` → `Head/Camera3D` |
| 伤害 / 射速 / 射程 / 基础散布 / 弹匣 / 换弹 | `resources/weapons/rifle.tres`（运行中改也即时生效） |
| 连射扩散：每发增量 / 上限 / 回收速度 | 同上（`bloom_per_shot` / `max_bloom_deg` / `bloom_recover_per_sec`） |
| 玩家血量 | `player.tscn` → `Health.max_hp` |
| 靶子血量 / 复位时间 / 闪白时长 | `dummy_target.tscn` → `Health.max_hp` / `DummyTarget` 检查器 |
| 地图尺寸、三条路位置、横廊与墙体 | `scripts/world/graybox_map.gd` 顶部的常量（纯数据，改数字即可） |
| HUD 配色 / 张什么样 | `scripts/ui/hud.gd` 的 `_draw()`；文字在 `hud.tscn` |
| 低血量阈值 / 受击红晕时长 / 准星张开幅度 | `scripts/ui/hud.gd` 顶部的常量 |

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

## 9. 阶段 1 范围与已知限制

**阶段 1 做的**（不新增系统，只打磨既有系统）：起步/刹车分离的移动、土狼时间 + 跳跃缓冲 + 跳跃截断、
hitscan 射击的连射扩散与后坐力回正、换弹进度反馈、命中反馈（闪白 / 弹道线 / 准星命中色）、
玩家受击反馈（红晕 + 低血量提示）、死亡与 8 秒复活、HUD 补齐、全部手感参数检查器可调。

**阶段 0 已有**：第一人称移动/跳跃/视角、hitscan 射击（射速/弹药/换弹/散布/距离衰减）、
可复位靶子、三路灰盒地图（侧翼封闭）、暂停与重开、无头冒烟测试。

**本阶段刻意没做**（不新增系统）：小兵与兵线、防御塔、水晶、胜负结算、泉水回血。
因此玩家 1000 HP 在正常游玩里不会被扣，只有按 `F1` / `F2` 训练键才能看到受击与死亡流程。

**其他限制**：

- 受击方向指示需要一个真实的伤害来源；靶场里没有会打玩家的单位，所以训练自伤时画整圈。
  阶段 2 的塔/兵调用 `PlayerController.take_hit(amount, 来源坐标)` 后就会显示扇形方向。
- 复活是「满血 + 满弹匣」，泉水回血属于阶段 2。
- HUD 文案用英文：Godot 内置字体不含中文字形，直接写中文会显示方块。
  要中文 UI，往 `assets/fonts/` 放一个 CJK 字体（如 Noto Sans SC）并在主题里指定即可。
- 靶子击毁后是"隐藏 + 2 秒复位"，真实单位在阶段 2 是"死亡即移除"。
- 没有音效、没有第一人称枪模型、没有小地图——都在后续阶段。
- 沙盒没有 Vulkan 驱动，导出的 Forward+ 产物在这里要加 `--rendering-method gl_compatibility` 才出画面（真机不需要）。

## 10. 与两份设计文档的差异（取舍记录）

1. **阶段 1 的划分**：《MVP 玩法设计稿》把 P1 定成「兵线」，《技术方案与阶段 0 骨架》只有阶段 0 与阶段 2、
   没有阶段 1 章节。本项目按「阶段 1 不新增系统、只打磨既有射击与基础操作」执行，两处差异与理由写在
   `docs/阶段1验收摘要.md` 第零节。
2. **数值**取《MVP 玩法设计稿》7.1 节：25 伤 / 600 RPM / 30 发 / 30 m 满伤、30–60 m 半伤。
   技术方案 3.5 节的 18 伤 / 400 RPM 是更早的占位值，未采用。
3. **复活时间 8 秒**：MVP 设计稿 7.1 / P4 是 8 秒，技术方案早稿写过 5 秒，采用 8 秒。
4. **碰撞层**：技术方案正文把 `hitbox` 列为第 5 层，但示例代码写的是 `1 | 32`（第 6 层）。
   本项目统一为**第 5 层（值 16）**，`trigger` 为第 6 层。
5. 阶段 0/1 都**没有塔/兵/水晶**，所以验收标准里与之相关的条目本阶段未验（详见两份验收摘要）。
