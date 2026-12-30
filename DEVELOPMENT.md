# FPS-MOBA · 阶段 2 三路塔与水晶（灰盒）

3D 第一人称射击 + 三路推塔游戏的**阶段 2 可玩构建**：Godot 4 + 纯 GDScript + 零插件。
本阶段交付：**三路灰盒地图、每路 2 座防御塔、双方基地水晶、阵营归属、摧毁与胜负判定**——
玩家能从己方基地一路推到敌方水晶，敌方塔会还击，血量归零会死，拆完一路双塔水晶才解锁，打爆水晶即结算。

> 兵线、小兵、野怪、经济不在本阶段（见文末「已知限制」）。
> 阶段划分口径见 `docs/阶段2验收摘要.md` 第零节。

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

# 自动验收（91 项真实物理/射击/塔/水晶检查，逐条打印 PASS/FAIL）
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
| 结算后 `Enter` | 重开一局 |
| `F1` | **训练键**：自伤 200（看受击红晕、低血量提示） |
| `F2` | **训练键**：直接死亡（看 8 秒复活流程） |

## 3.1 一局怎么打

- 你从己方基地（Z=4）出发，面前是己方水晶（Z=10），三条路各 2 座蓝塔、2 座红塔（Z=40/65 与 85/110）。
- **塔的阵营**：整座塔都染成阵营色（我方亮蓝、敌方亮红），塔顶和地面底座还带自发光，
  俯视或隔半张地图也能一眼分清；准星指到塔时屏幕中央会显示 `FRIENDLY TOWER`（蓝）/`ENEMY TOWER`（红）和它的当前血量。
- 走进敌方塔 30m 内就会被塔打（150 伤害 / 1.2s），隔墙打不到；塔顶有血条，打光 5000 血塔就废（停火、留残骸、不复活）。
- **我方塔和水晶打不掉**：打上去不掉血，准星变蓝并提示 `NO DAMAGE`（以前能把自己塔打掉，是 bug）。
- **任意一路的两座红塔都拆掉后，敌方水晶才解锁**；没解锁时打水晶不掉血，HUD 会提示先拆塔。
- 打爆敌方水晶 → `VICTORY`；己方水晶被拆 → `DEFEAT`；结算面板显示用时、拆塔数、死亡次数，回车重开。
- 现在没有兵线，所以敌方塔只打你，没有小兵帮你挡枪——这是本阶段的已知取舍。

靶场（4 个靶子）挪到了**内环横廊**：X 43–53、Z 21–30，离出生点约 23–29 米，全在满伤射程内
（25 伤害一发，4 发击毁；2 秒自动复位）。挪出来是因为它们原来站在中路正中，
压中路时子弹会先打在靶子上，看起来像"打塔没伤害"。

死亡与复活：血量归零后屏幕变红并显示 `YOU DIED` 与倒计时，**8 秒后**在出生点满血复活（弹匣同时补满）；
死亡期间不能移动、不能开火。靶场里没有会反击的单位，所以想验证这条链路请按 `F2`。

## 4. 目录结构（阶段 1 实际存在的文件）

```
project.godot                 项目设置：输入映射、碰撞层名、Autoload、窗口 1600x900
export_presets.cfg            Linux / Windows 导出配置
assets/materials/*.tres       灰盒材质（只调颜色，改这里即可）
resources/weapons/rifle.tres  步枪数值（改数值不改代码）
scenes/main.tscn              入口场景，只做加载
scenes/match/match.tscn       一局：地图 + 玩家 + 靶子 + 弹道线 + HUD + 12 座塔 + 2 座水晶（`Structures` 节点里摆位置）
scenes/world/tower.tscn       防御塔：塔基/塔身/受击区/血量/索敌组件/血条
scenes/world/crystal.tscn     基地水晶：核心/受击区/血量/血条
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
scripts/core/target_selector.gd 索敌组件：5Hz 刷新、阵营过滤、小兵优先、视线判定
scripts/world/tower.gd        防御塔行为：索敌、射程、开火、被摧毁
scripts/world/crystal.gd      水晶行为：无敌开关、被摧毁上报
scripts/world/health_bar_3d.gd 世界空间血条（面向相机、按比例缩放）
scripts/combat/weapon_stats.gd  武器数值 Resource（含连射扩散）
scripts/combat/hitscan_weapon.gd 瞬时射线武器（射速、弹药、换弹、散布、连射扩散）
scripts/combat/tracer.gd      弹道线可视化（零资产）
scripts/actors/player_controller.gd 第一人称移动 / 跳跃 / 视角 / 开火 / 后坐力 / 受击 / 死亡复活
scripts/actors/dummy_target.gd 靶子：闪白、击毁、复位
scripts/world/graybox_map.gd  三路地图数据表 + 几何生成
scripts/ui/hud.gd             自绘准星/血条 + 受击红晕 + 换弹进度 + 死亡遮罩
tests/smoke_test.tscn/.gd     无头冒烟测试（91 项，不参与导出）
docs/阶段0验收摘要.md          阶段 0 验收对照表与复现步骤（历史记录）
docs/阶段1验收摘要.md          阶段 1 验收清单、参数化清单与取舍记录（历史记录）
docs/阶段2验收摘要.md          阶段 2 验收清单、塔/水晶参数与取舍记录
docs/screenshots/              各阶段截图（`phase2fix_*` 是本轮打塔/阵营修复的证据）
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
| 塔的位置 / 属于哪一路 / 属于哪方 | `scenes/match/match.tscn` 的 `Structures` 节点：每座塔的 `position`、`lane`、`team` |
| 塔的阵营色（蓝/红） | `scripts/world/tower.gd` 顶部的 `BLUE_COLOR` / `RED_COLOR`（整座塔染色，塔顶和底座自发光） |
| 准星敌我提示的刷新频率 / 文案 | `scripts/combat/hitscan_weapon.gd` 的 `aim_probe_interval`（默认 0.1s）；文字在 `scripts/ui/hud.gd` 的 `_describe_target()` |
| 水晶位置 | 同上 `Crystal_Blue` / `Crystal_Red` |
| 塔血量 | `scenes/world/tower.tscn` → `Health.max_hp`（5000） |
| 塔伤害 / 攻击间隔 / 射程 | 塔节点的 `attack_damage`（150）/ `attack_interval`（1.2s）/ `attack_range`（30m） |
| 索敌刷新频率 / 视线层 | 塔底下 `TargetSelector` 节点 |
| 水晶血量 | `scenes/world/crystal.tscn` → `Health.max_hp`（6000） |
| 血条宽度与颜色 | 塔/水晶的 `HealthBar` 节点 |
| HUD 配色 / 张什么样 | `scripts/ui/hud.gd` 的 `_draw()`；文字在 `hud.tscn` |
| 低血量阈值 / 受击红晕时长 / 准星张开幅度 | `scripts/ui/hud.gd` 顶部的常量 |

## 6. 读代码前需要知道的六条约定

1. **射线只查 `world` + `hitbox` 两层**（`hit_mask = 1 | 16`），命中后交给 `Hitbox` 判断阵营与倍率。
   好处：武器代码不认识任何单位类型；要加"爆头"，多挂一个 `Hitbox` 调倍率即可。
2. **射线起点是相机中心**（保证"准星指哪打哪"），弹道线起点比相机偏右下 0.6 m，只是为了让线可见。
3. **HUD 只订阅 `Events`**，不持有玩家/靶子引用；删掉 `UI` 节点游戏照常运行。
4. **地图是数据表生成的**：`graybox_map.gd` 里 `BLOCKED_X`（侧翼）与 `BLOCKED_Z`（基地/横廊之外）
   两组区间决定墙体，改地图不用在编辑器里拖节点。
5. **索敌用一个组接口**：任何想让塔打它的单位，只要 `add_to_group("units")` 并实现 `get_team()` / `is_alive()`；
   想被优先锁定就再加 `add_to_group("minions")`。塔本身不认识任何具体单位类型。
6. **胜负只认结构死亡**：塔/水晶的死亡都走 `Health.died` → `GameState`，塔被摧毁会重算「某路是否打通」，
   水晶被摧毁直接判胜负；`GameState.Result` 驱动 HUD 结算遮罩。
7. **友军免伤写在 `Hitbox` 里**：受击区会拿伤害来源的 `get_team()` 和自己的 `team` 比，
   同阵营直接忽略并广播 `friendly_fire_blocked`。所以"自己的塔不能拆"是一条通用规则，
   武器、塔、将来的小兵都不用各写一遍。
8. **准星敌我信息是武器顺手打的射线**：`HitscanWeapon` 每 0.1 秒沿准星打一条只认 `hitbox` 层的射线，
   把指着的单位通过 `Events.aim_target_changed` 告诉 HUD；HUD 不认识塔，只按 `get_team()` 和类型名显示。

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

## 9. 阶段 2 范围与已知限制

**阶段 2 做的**：三路灰盒地图（沿用）、每路 2 座塔（共 12 座，Z=40/65 我方、85/110 敌方）、
双方基地水晶（(60,10) / (60,140)）、阵营配色、塔的索敌/射程/攻击/血条/被摧毁、
水晶「该路双塔全毁才解锁」、胜负判定与结算遮罩、回车重开。

**阶段 0/1 已有**：第一人称移动/跳跃/视角、hitscan 射击（连射扩散/后坐力/换弹）、距离衰减、
靶子、受击反馈、死亡与 8 秒复活、HUD、暂停与重开、无头冒烟测试。

**本阶段刻意没做**：兵线、小兵、野怪、经济、超时判负、基地回血、爆头、小地图。

**其他限制**：

- **塔只会打玩家**：兵线还没有，所以塔的索敌里「优先小兵」这条暂时没对象。将来小兵只要
  `add_to_group("units")` + `add_to_group("minions")`，并实现 `get_team()` / `is_alive()`，塔就会优先打它，塔代码不用改。
- **我方塔目前是装饰**：没有敌方单位进攻，所以不会开火。
- 玩家出生点在 (60,0,4)：水晶占了 (60,10)，出生点后移避免卡进结构里。
- 受击方向指示需要来源坐标；塔开火时传的是塔的位置，所以被塔打时方向圈是对的。
- 复活是「满血 + 满弹匣」，泉水回血属于后续阶段。
- HUD 文案用英文：Godot 内置字体不含中文字形，直接写中文会显示方块。
- 沙盒没有 Vulkan 驱动，导出的 Forward+ 产物在这里要加 `--rendering-method gl_compatibility` 才出画面（真机不需要）。

## 9.1 本轮修复：打塔没伤害 + 阵营难分

**复现结论**（用真实 hitscan 逐项验证）：塔的命中体（`Hitbox`，第 5 层 = 值 16）、武器射线掩码（`1 | 16`）都对，
20 m 内一枪确实掉 25 血，"没伤害"是下面四件事叠出来的：

1. **我方塔没有免伤**：`Hitbox` 不看阵营，玩家能把自己的塔、乃至自家水晶打掉（真 bug）。
2. **中路站着 4 个训练靶**（原来在 X=60、Z=22/32/38/58）：压中路时子弹先打在靶子上，
   靶子血条又不在 HUD 上，看起来就是"打塔不掉血"。
3. **没有可读反馈**：塔 5000 血、每发 25 血，3.2 m 的血条几乎不动，也没有"这是哪边的塔"提示。
4. **出生点正前方 4.5 m 就是自家水晶的受击区**：站着不动开枪，先打的是无敌的水晶。

**修法**：

1. `Hitbox.take_damage()` 先比阵营：同阵营不掉血、广播 `friendly_fire_blocked`，准星变蓝并显示 `NO DAMAGE`；
   返回值改成 `bool`，打友军不算命中（准星不闪命中标记）。
2. 4 个训练靶挪进内环横廊（X 43–53、Z 21–30），中路整条射击线清空。
3. 塔整座染色（我方亮蓝 / 敌方亮红），塔顶和地面底座自发光；准星指到塔时显示 `FRIENDLY TOWER` / `ENEMY TOWER` + 当前血量，
   打敌方塔时数字会跟着掉。
4. 冒烟测试从 80 项加到 91 项，覆盖上面每一条（含"敌塔一枪掉 25 血""我塔不掉血""打友军不算命中"）。

## 10. 与两份设计文档的差异（取舍记录）

1. **阶段编号**：《MVP 玩法设计稿》按 P0–P5 分层（P1 是兵线），《技术方案与阶段 0 骨架》只写了阶段 0 与阶段 2 的粗略内容。
   本项目按负责人给的「阶段 2 = 三路塔 / 水晶 / 胜负，不做兵线」执行，差异与理由写在
   `docs/阶段2验收摘要.md` 第零节（阶段 1 见 `docs/阶段1验收摘要.md`）。
2. **数值**取《MVP 玩法设计稿》7.1 节：25 伤 / 600 RPM / 30 发 / 30 m 满伤、30–60 m 半伤；
   塔 5000 血 / 150 伤 / 1.2s / 30m；水晶 6000 血。
   技术方案 3.5 节的 18 伤 / 400 RPM 是更早的占位值，未采用。
3. **复活时间 8 秒**：MVP 设计稿 7.1 / P4 是 8 秒，技术方案早稿写过 5 秒，采用 8 秒。
4. **碰撞层**：技术方案正文把 `hitbox` 列为第 5 层，但示例代码写的是 `1 | 32`（第 6 层）。
   本项目统一为**第 5 层（值 16）**，`trigger` 为第 6 层。
5. 塔的「玩家打塔后被转火」规则（设计稿 P2 第 3 条）没做：现在塔的目标永远按「小兵优先、其次玩家」选，还没有仇恨记忆。
