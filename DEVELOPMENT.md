# FPS-MOBA · 阶段 2 三路塔与水晶（灰盒 · Godot 4.8）

3D 第一人称射击 + 三路推塔游戏的**阶段 2 可玩构建**：Godot 4.8 原生工程 + 纯 GDScript + 零插件。
本阶段功能与 main `17b0895` 对齐：**三路灰盒地图、每路 2 座防御塔、双方基地水晶、阵营归属、摧毁与胜负判定**——
玩家能从己方基地一路推到敌方水晶，敌方塔会还击，血量归零会死，拆完一路双塔水晶才解锁，打爆水晶即结算。

> 兵线、小兵、野怪、经济不在本阶段（见「范围与已知限制」）。
> 阶段划分口径见 `docs/阶段2验收摘要.md` 第零节；4.8 重写的验收记录与旧版/新版对照见 `docs/4.8重写验收摘要.md`。
> 根目录 `README.md` 由项目负责人自己维护，开发说明以本文件为准。

---

## 开发规范

开发规范统一在 [`standards/`](standards/README.md)。动手前先读 [规范区索引](standards/README.md)。

---

## 1. 环境与安装

| 项 | 说明 |
| --- | --- |
| 引擎 | **Godot 4.8 稳定版（标准版，非 .NET）**，官网下载压缩包解压即用，不需要安装；不再使用 4.3 |
| 版本确认 | `godot --version` 应输出 `4.8.stable.official.*`（本工程验证版本：`4.8.stable.official.6b1d9928d`） |
| 插件 | 无（`addons/` 为空） |
| 导出模板 | 只在「导出可执行文件」时需要，4.8 stable 模板约 1.35 GB（解压到 `%APPDATA%\Godot\export_templates\4.8.stable\`） |

**第一次用 Godot 4.8 打开 / 导入一次：**

1. 用 Godot 4.8 启动器 → `Import` → 选中本目录的 `project.godot`，等编辑器右下角的导入完成（生成 `.godot/` 缓存和导入资源），再按 `F5`。
2. 命令行等价做法：`godot --headless --path . --import`，完成后再运行游戏。

> 说明：`.uid` 侧车文件（脚本）和 `.import` 文件都已入库；`.godot/` 与 `build/` 不入库。
> 本工程的所有脚本**不写 `class_name`**，跨脚本引用全部用 `preload("res://...")`，所以就算还没导入、没有 `.godot` 类缓存，
> 主场景与冒烟测试也能直接跑（已实测）；第一次导入仍然是推荐流程，编辑器、资源缩略图和 4.8 的 UID 缓存需要它。

## 2. 运行方式

```bash
godot --path .                 # 直接运行游戏
godot --path . --editor        # 打开编辑器
godot --path . -e -w           # 打开编辑器并加载主场景

# 无头跑 60 帧后退出：只想确认"启动没报错"时用
godot --headless --path . --quit-after 60

# 自动验收（284 项：启动/加载检查 + 真实物理/射击/塔/水晶检查，逐条打印 PASS/FAIL）
godot --headless --path . res://tests/smoke_test.tscn
```

- 退出码 `0` = 全部通过；日志里没有 `SCRIPT ERROR` / `Parse Error` / `ERROR` / `WARNING` 也算通过条件之一（见 `docs/logs/`）。
- 本机窗口渲染：VM 里没有 Vulkan / D3D12 时 Godot 会自动回退 OpenGL 兼容模式；要强制兼容模式加 `--rendering-method gl_compatibility`。
  截图即用兼容模式截的（`docs/screenshots/48_*.png`），真机有 GPU 时默认 Forward+ 即可。

### 2.1 自动化测试覆盖（284 项）

- **91 项原有行为检查**：移动/刹车、跳跃/小跳截断、后坐力、射击/射速/距离衰减/打墙、换弹进度、连射扩散、
  受击/低血/死亡/复活、塔数量与阵营、友军免伤、塔射程/视线/伤害/血条/摧毁、水晶无敌与解锁、胜负与计时冻结、暂停等。
- **14 项启动 / 加载检查**：引擎为 4.8、主场景/4.8 特性标记、窗口 1600×900、Forward+、Jolt Physics 显式设置、
  60 物理帧、六个碰撞层名、十个输入动作、自动加载就绪、17 个脚本全部可解析、9 个场景全部可加载、`main.tscn` 能实例化且结构完整。
- **36 项换弹 / 沙漏检查**：沙漏纯 API（重复 start 不重置、到期只结算一次、cancel 后不再 finished、查询无副作用）、
  按住开火也能换完、换完不重启、换弹中开火被拦、复活取消换弹。
- **15 项 F3 调试开关检查**：绑定 F3、默认单发 25、开启后 2500、`rifle.tres` 的 `stats.damage` 不被改、HUD 提示显隐、暂停不触发、
  实测普通一发打掉 25、开启后一发打掉 100 血靶子。
- **33 项兵线检查**：小兵数值/组/阵营、沿路直行与到点停下、遇敌停下互打、目标优先级（兵 > 塔 > 玩家）、
  打塔半伤（10 的整数倍）、打玩家、友军免伤、死亡即移除、玩家可打小兵、塔优先小兵、
  首波 0:15 / 每 30 秒 / 三路同时 / 3 近战 + 1 远程 / 红方每 3 波 +1 近战且封顶 6+1、结算与暂停停刷、15:00 判负。
- **95 项界面 / 中文检查**：HUD 顶部信息（倒计时、波次、拆塔数、解锁横幅）、塔 / 小兵 / 水晶的准星文案、
  暂停与结算遮罩、F4 面板读数与按钮、开局规则提示、小兵血条；以及中文化本身——
  主题默认字体是仓库内的 FontFile、`gui/theme/custom` 指向它、常用中文字符都有字形、旧英文标签不再出现。
- 冷启动验证步骤与日志见 `docs/logs/4.8_cold_start.txt`：干净目录（无 `.godot`）→ 按本文首次导入 → 主场景跑 60 帧 → 全过，零报错。

### 2.2 界面字体与中文文案

界面文案全部是简体中文，字体随工程走，不依赖运行机器：

| 项 | 位置 | 说明 |
| --- | --- | --- |
| 字体文件 | `assets/fonts/NotoSansSC-UI.otf` | Noto Sans CJK SC 的子集，986 个字形，约 170 KB |
| 许可证 | `assets/fonts/OFL.txt` | SIL Open Font License 1.1，随字体一起分发 |
| 主题 | `assets/fonts/ui_theme.tres` | Theme：`default_font` = 上面这个 FontFile，`default_font_size` = 16 |
| 全局挂载 | `project.godot` → `[gui] theme/custom` | 所有 Label / Button / Control 默认用这个主题，不用逐个设置 |
| 导入参数 | `assets/fonts/NotoSansSC-UI.otf.import` | `allow_system_fallback=false`：缺字不去找系统字体 |

- 来源：[notofonts/noto-cjk](https://github.com/notofonts/noto-cjk) 的 Noto Sans CJK Regular，
  ttc 第 2 面是简体中文（SC）；用 `fontTools` 子集化，字形轮廓没改。微软雅黑这类不可再分发的字体一概不用。
- 文件名里的 `-UI` 是提醒：这是给界面裁过的子集，不是完整字库。
- 新增中文文案后如果出现方块（说明子集里没这个字），按下面重新生成一次：

```bash
# 1) 装 fontTools：python3 -m pip install --break-system-packages fonttools
# 2) 收集工程里出现过的字符（脚本 / 场景 / 测试 / 本文档）+ ASCII + 常用中文标点
python3 - <<'PY'
import glob
paths = []
for pat in ("scripts/**/*.gd", "scenes/**/*.tscn", "tests/**/*.gd", "DEVELOPMENT.md"):
    paths += glob.glob(pat, recursive=True)
chars = set()
for p in paths:
    chars |= set(open(p, encoding="utf-8").read())
chars |= {chr(c) for c in range(0x20, 0x7F)}
chars |= set("×·—…“”‘’（）【】、，。：；！？￥《》〈〉「」『』")
open("/tmp/ui_chars.txt", "w", encoding="utf-8").write("".join(sorted(chars - set("\n\r\t"))))
PY
# 3) 子集化（--font-number=2 是 ttc 里的 SC 面；用单个 .otf 源文件时去掉这个参数）
python3 -m fontTools.subset NotoSansCJK-Regular.ttc --font-number=2 \
  --text-file=/tmp/ui_chars.txt --layout-features='' --no-hinting --desubroutinize \
  --name-IDs='*' --output-file=assets/fonts/NotoSansSC-UI.otf
# 4) 重新导入，再跑冒烟测试
godot --headless --path . --import
```

> 子集里没有的字不会回退系统字体（`allow_system_fallback=false`），只会显示方块。
> 所以改文案时别只靠"我本机装了 Noto"，照上面跑一遍才稳。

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
| `F3` | **调试开关**：枪械伤害 ×100（HUD 顶部出现 `伤害 ×100`），再按一次恢复 |
| `F4` | **调试面板**（仅 debug 构建）：一屏看内部状态 + 「重新开局」按钮；打开时暂停并放开鼠标 |

鼠标捕获：正常游玩时光标会被捕获/隐藏，移动鼠标转视角、左键开火。窗口失去焦点时会自动释放鼠标（光标恢复，不会锁死），
切回或点击游戏窗口后再自动捕获；`Esc` 暂停同样会释放鼠标，左键点一下继续。若窗口刚打开时还没拿到焦点，点一下窗口即可。

## 3.1 一局怎么打

- 你从己方基地（Z=4）出发，面前是己方水晶（Z=10），三条路各 2 座蓝塔、2 座红塔（Z=40/65 与 85/110）。
- **塔的阵营**：整座塔都染成阵营色（我方亮蓝、敌方亮红），塔顶和地面底座还带自发光，
  俯视或隔半张地图也能一眼分清；准星指到塔时屏幕中央会显示 `我方防御塔`（蓝）/`敌方防御塔`（红）和它的当前血量。
- 走进敌方塔 30m 内就会被塔打（150 伤害 / 1.2s），隔墙打不到；塔顶有血条，打光 5000 血塔就废（停火、留残骸、不复活）。
- **我方塔和水晶打不掉**：打上去不掉血，准星变蓝并提示 `无效伤害`。
- **任意一路的两座红塔都拆掉后，敌方水晶才解锁**；没解锁时打水晶不掉血，HUD 会提示先拆塔。
- 打爆敌方水晶 → `胜利`；己方水晶被拆 → `失败`；结算面板显示用时、拆塔数、死亡次数，回车重开。
- 兵线已经跑起来了：小兵会替你顶塔、和敌兵互砍，塔优先打小兵（详见 3.2）。
- 一局 15 分钟硬时限：到点还没拆掉敌方水晶直接 `失败`（HUD 顶部的比赛时间就是判据）。

靶场（4 个靶子）在**内环横廊**：X 43–53、Z 21–30，离出生点约 23–29 米，全在满伤射程内
（25 伤害一发，4 发击毁；2 秒自动复位）。靶子不在中路走廊里，压中路时不会挡枪。

死亡与复活：血量归零后屏幕变红并显示 `你已阵亡` 与倒计时，**8 秒后**在出生点满血复活（弹匣同时补满）；
死亡期间不能移动、不能开火。靶场里没有会反击的单位，所以想验证这条链路请按 `F2`。

## 3.2 兵线规则

| 项 | 数值 | 说明 |
| --- | --- | --- |
| 首波 | 0:15 | 给玩家 15 秒熟悉出生点 |
| 间隔 | 30 秒 | 三路同时出，双方同时出 |
| 每波构成 | 3 近战 + 1 远程 | 蓝方固定；红方每 3 波多 1 个近战 |
| 红方成长 | 每 3 波 +1 近战，最多 +3 | 第 10 波起封顶 6 近战 + 1 远程 = 7 兵 |
| 近战兵 | 300 血 / 20 伤 / 1.0s / 2m / 4 m/s | 顶在前面 |
| 远程兵 | 180 血 / 25 伤 / 1.25s / 14m / 4 m/s | 站后排 |
| 小兵打塔 | 面板伤害 ×0.5 | 塔有结构减伤；6 近战围塔约 60 DPS |

- 移动：沿本路中心线（X=30/60/90）直线走，**不用导航网格**；到敌方基地门口（Z=132 / 18）就停，不进基地平台。
- 目标优先级：**敌方小兵 > 敌方塔 > 玩家**；目标进了攻击距离就停下打，没目标就继续走。
- 小兵不撞任何东西（`collision_mask = 0`），所以不会和自家塔或彼此卡死；代价是它们会从塔身、玩家身上穿过。
- 死亡直接移除，不给金币/经验；塔优先打小兵（`TargetPicker` 里 `minions` 组优先）。
- 暂停或比赛结束后立刻停刷。

## §3.3 功能与可见性总表

| 系统/功能 | 入口（去哪找） | 预期（看到什么算正常） | 开发者怎么查 | 测试/验收 | 状态/备注 |
| --- | --- | --- | --- | --- | --- |
| 移动 · 前后左右与刹车 | `WASD` | 按住能走、松键立刻停住，画面不抖；顶部操作行写着 `WASD 移动` | `scripts/actors/player.gd` 的 `@export_group("移动")`；`scenes/ui/hud.tscn` 的 `HintLabel` | `_check_movement` / `_check_hud_visibility_p2` | 已可见 |
| 移动 · 跳跃 / 小跳 / 落地缓冲 | `Space` | 按住跳得高、轻点是小跳、落地立刻能再跳；顶部操作行写着 `空格 跳跃` | `player.gd` 的 `jump_velocity` / `jump_cut` / `coyote_time` / `jump_buffer` | `_check_jump` / `_check_hud_visibility_p2` | 已可见 |
| 移动 · 视角与鼠标捕获 | 移动鼠标；切走窗口再切回 | 鼠标能转视角；失焦后光标出现，点回窗口重新被捕获，不锁死 | `player.gd` 的 `_notification` / `_sync_mouse_capture` | 手测：切窗口往返 | 已可见 |
| 射击 · 开火 / 射速 / 弹药 | 鼠标左键；右下角弹药数字 | 每发一条弹道线，右下数字递减；连点 3 次只出去 1 发 | `scripts/combat/rifle.gd` 的 `try_fire`；`resources/weapons/rifle.tres` | `_check_shooting` | 已可见 |
| 射击 · 命中 / 击杀反馈 | 准星（屏幕中央） | 命中准星变黄、击杀变红加 X，随后自动恢复 | `scripts/ui/hud.gd` 的 `_on_hit_confirmed` / `_on_unit_died` / `_draw_crosshair` | `_check_shooting` | 已可见 |
| 射击 · 距离衰减 | 按 `F4` 看「上一发」行 | 面板显示上一发 `距离 / 伤害 / 命中`，打远靶数字变小 | `weapon_stats.gd` 的 `damage_at_distance()`；`rifle.gd` 的 `last_shot_distance` / `last_shot_damage` / `last_shot_hit` | `_check_shooting` / `_check_debug_p1` | 已可见（走 F4） |
| 射击 · 连射扩散 | 准星 | 连射时准星张开，停火自己收回 | `rifle.gd` 的 `_bloom`；`Events.spread_changed` | `_check_spread` | 已可见 |
| 射击 · 后坐力 | 视角 | 开火时视角上抬，停火自动回正 | `player.gd` 的 `@export_group("后坐力")` | `_check_recoil` | 已可见 |
| 换弹 / 沙漏 | 按 `R`，屏幕中央 | 出现 `换弹中` 百分比，走完自动收起，弹匣回满 | `scripts/components/hourglass.gd`；`hud.gd` 的 `_on_reload_started` | `_check_reload` / `_check_hourglass_component` / `_check_reload_race` | 已可见 |
| 受击 · 红晕与方向 | 被击中时的屏幕边缘 | 四周红晕 + 来源方向一道红弧（来源不明画整圈），约半秒淡出 | `hud.gd` 的 `_draw_damage`；`Events.player_damaged` | `_check_damage_and_death` | 已可见 |
| 受击 · 低血量提示 | 左下血条 / `生命` 数字 | 血量剩三成以下时血条闪烁、`生命` 数字变红闪动 | `hud.gd` 的 `LOW_HP_RATIO` / `is_low_health` / `_refresh_labels` | 手测：按 `F1` 自伤两次 | 已可见 |
| 死亡 / 复活 | 血量归零或按 `F2`，整屏 | 红屏 + `你已阵亡` + 复活倒计时 + `死亡次数 n`；之后在出生点满血、弹匣补满 | `player.gd` 的 `respawn_delay` / `_respawn`；`hud.gd` 的 `_on_player_died` | `_check_damage_and_death` | 已可见 |
| 塔 · 敌我辨识 | 场上塔本体；准星指塔 | 整座塔蓝或红、塔顶与底座自发光；准星显示 `敌方`/`我方防御塔` + 当前血量 | `scripts/world/tower.gd` 的 `BLUE_COLOR` / `RED_COLOR` / `_tint`；`hud.gd` 的 `_describe_target` | `_check_tower_readability` | 已可见 |
| 塔 · 攻击玩家 | 走进敌方塔射程内 | 开始挨打，红晕方向来自塔，能看到塔顶射过来的弹道线 | `tower.gd` 的 `attack_range` / `_shoot` | `_check_structures` | 已可见 |
| 塔 · 血条与摧毁 | 塔顶血条 | 血条随伤害缩短、低于三成变红；打光后血条消失、塔变灰停火、不复活 | `scripts/world/health_bar_3d.gd`；`tower.gd` 的 `_on_died` | `_check_structures` | 已可见；摧毁瞬间没有文字提示，靠视觉变化 |
| 塔 · 索敌优先级 | 按 `F4` 看塔的 target 行 | 面板每座塔显示 `-> 目标名`，目标死了立刻变成 `-` | `target_picker.gd`；`tower.gd` 的 `_cache_target` / `target_name` | `_check_structures` / `_check_debug_p1` | 已可见（走 F4） |
| 阵营 · 友军免伤 | 打自家塔 / 水晶时的准星 | 准星变蓝并追加 `无效伤害`，目标血条不动 | `scripts/components/damage_receiver.gd`；`hud.gd` 的 `_on_friendly_fire_blocked` | `_check_structures` | 已可见 |
| 水晶 · 护盾与解锁 | 水晶本体、准星、打上去；解锁时屏幕中央 | 护盾时颜色发暗、准星带 `护盾中`、打上去弹「先拆塔」提示；解锁瞬间中央弹 `水晶已解锁` 横幅 3 秒 | `scripts/world/crystal.gd` 的 `set_protected`；`hud.gd` 的 `_on_crystal_unlocked` / `_update_unlock` | `_check_structures` / `_check_hud_p0` | 已可见 |
| 水晶 · 胜负结算 | 打爆水晶后整屏 | `胜利` / `失败` + 用时 + 拆塔数 + 死亡数 + `按回车重开` | `scripts/autoload/game_state.gd` 的 `finish_match`；`hud.gd` 的 `_on_match_ended` | `_check_structures` | 已可见 |
| 一局 15:00 硬时限 | HUD 顶部正中常驻 `15:00` | 开局满值、每秒递减、`Esc` 停表、剩不足 1 分钟变红慢闪、归零判负、提前拆水晶停表、重开回满值 | `game_state.gd` 的 `MATCH_TIME_LIMIT` / `match_time`；`hud.gd` 的 `_update_clock` | `_check_hud_p0`（7 条）/ `_check_time_limit` | 已可见 |
| 兵线 · 小兵本体 | 三条路上；头顶血条；准星指着它 | 小兵成队推进、遇敌停下互打；头顶有按比例的血条（低于 30% 变红）；准星指过去显示 `敌方/我方小兵 180 / 180` | `scenes/actors/minion.tscn` 的 `HealthBar`；`scripts/actors/minion.gd` 的 `_on_health_changed`；`hud.gd` 的 `_describe_target` | `_check_minion_fight` / `_check_minion_walk` / `_check_hud_visibility_p2` | 已可见 |
| 兵线 · 波次节奏 | HUD 顶部（倒计时下方） | 首波前 `首波 00:15`，之后 `第 3 波   下一波 00:12`，读数每秒递减 | `minion_spawner.gd` 的 `publish()`；`game_state.gd` 的 `wave_number` / `next_wave_in`；`hud.gd` 的 `_update_wave` | `_check_minion_spawn` / `_check_hud_p0` | 已可见 |
| 兵线 · 每波构成与红方成长 | HUD 顶部的 `第 n 波`；场上数兵 | 波次可见；红方每 3 波多一个近战，只能自己数 | `minion_spawner.gd` 的 `melee_count` / `BASE_MELEE` / `MAX_EXTRA_MELEE`；`resources/minions/*.tres` | `_check_minion_spawn` | 部分可见（波次已可见，兵种数量不做界面） |
| 兵线 · 小兵目标优先级 | 按 `F4` 看小兵 target 行 | 面板列出前几个小兵 `-> 目标名`，没目标的显示 `-` | `minion.gd` 的 `target` / `target_name` / `_cache_target` | `_check_minion_fight` / `_check_debug_p1` | 已可见（走 F4） |
| 兵线 · 小兵不打水晶 / 到门口停 | 三条路尽头的敌方基地门口；开局规则提示第 2 行 | 小兵停在基地平台外，不进基地、不打水晶；开局提示写明水晶只在双塔全毁后解锁 | `minion_spawner.gd` 的 `GOAL_Z_*`；`minion.gd` 的 `_advance`；`hud.gd` 的 `_build_onboarding` | `_check_minion_walk` / `_check_hud_visibility_p2` | 已可见 |
| 兵线 · 暂停/结算后停刷 | 按 `F4` 看「刷兵」行 | 显示 `进行中` 或停刷原因（暂停 / 胜利 / 失败 / 已关闭） | `minion_spawner.gd` 的 `is_spawning` / `stop_reason` | `_check_minion_spawn` / `_check_debug_p1` | 已可见（走 F4） |
| 暂停 / 重开 | `Esc`；暂停面板 | 弹出 `已暂停 / 点击继续 \| 按回车重开`；左键继续、`Enter` 重开 | `game_state.gd` 的 `set_paused` / `restart_match` / `_unhandled_input` | `_run_all` 暂停两连（调 API，不模拟按键） | 已可见 |
| 训练键 `F1` / `F2` | HUD 顶部操作行；按键 | `F1` 掉血看到红晕与低血提示；`F2` 直接进死亡与复活流程 | `player.gd` 的 `training_hit_damage` / `_unhandled_input`；`project.godot` 输入动作 | 手测：`F1` 两次看低血，`F2` 看复活 | 已可见 |
| 调试键 `F3`（伤害 ×100） | 屏幕上方大号橙字 | `伤害 ×100` 出现，再按消失；打靶一发即毁 | `rifle.gd` 的 `toggle_damage_boost` / `damage_multiplier`；`hud.gd` 的 `_build_boost_label` | `_check_damage_boost`（15 项） | 已可见；发布版需关掉（规范规则 6） |
| 调试面板 `F4` | 按 `F4` 打开/关闭（只 debug 构建） | 一屏显示比赛时间/阶段/波次/小兵数/塔与目标/水晶/玩家/上一发/刷兵状态/帧率，右下「重新开局」按钮；打开即暂停并放开鼠标，发布构建里按了没反应 | `scripts/ui/debug_panel.gd`；match.tscn 的 `DebugPanel` | `_check_debug_p1` | 已可见 |
| HUD 整体 | 全屏叠加层 | 准星、血条、弹匣、提示行、换弹、受击、死亡遮罩、暂停、结算、护盾提示都在；删掉 `UI` 节点游戏照常跑 | `scripts/ui/hud.gd`（只订阅 `Events`）；`scenes/ui/hud.tscn` 的 10 个节点 | `_run_all` 的 HUD 断言 | 已可见 |
| 训练靶 | 内环横廊 4 个靶子 | 打中闪白、打光消失、短暂后满血复位；准星显示靶子类型与血量 | `scripts/actors/dummy_target.gd`；`hud.gd` 的 `_describe_target` | `_check_shooting` | 已可见 |
| 地图与三路 | 场上几何 | 灰盒地面、墙体、内环横廊；三条路一眼分得清 | `scripts/world/map.gd` 顶部常量表；`scenes/map/map.tscn` | `_check_assets_load` / 手测 | 已可见 |
| 弹道线 | 每次开火 | 相机右下方拉一条线到命中点或射程尽头；塔开火也有 | `scripts/combat/tracer.gd`；`Events.tracer_requested` | `_check_shooting`（间接：命中/未命中分支） | 已可见 |
| 拆塔数 / 死亡数 | HUD 右上角；结算面板、死亡遮罩 | 右上角常驻 `拆塔 2/6`，拆一座立刻 +1；结算与死亡遮罩口径相同 | `game_state.gd` 的 `towers_destroyed` / `enemy_tower_total` / `deaths`；`hud.gd` 的 `_update_towers` | `_check_hud_p0` / `_check_structures` / `_check_damage_and_death` | 已可见 |

统计：35 行数据；`已可见` 34 行、`部分可见` 1 行（每波构成只能在场上数，不另做界面）；11 条缺口已全部清零。
纯内部件（`Health` / `Hourglass` / `TargetPicker` / `DamageReceiver` / `team`）不占行，按规范归「例外」。

---

## §3.4 可见性缺口清单

排序原则：先补"看不懂局面就会骂人"的，再补"只有开发者难受"的。

### P0 · 直接影响判断局势（玩家可见）—— **4 条已全部完成**（见各条「已完成」）

**1. 比赛倒计时（15:00 硬时限没有屏幕表现）— ✅ 已完成**

现状：`GameState.match_time` 在走，到上限判负，屏幕上只有结算面板的时间。
注意：**判负规则不动**。设计稿已定"到点直接判负"，不改成比水晶血量或比拆塔数；这里只登记"倒计时可见"这一个缺口。

建议：HUD **顶部正中**常驻倒计时（`15:00` 递减），暂停时不走。

最小验收 7 条：

1. 开局显示满值（`15:00`）。
2. 一局进行中每秒递减，数字不走回头路。
3. `Esc` 暂停时停表，继续后接着走。
4. 剩不足 1 分钟时变色（红色或闪烁），提示"要超时"。
5. 归零只触发一次结算，不会连点出多个结算面板。
6. 提前打爆水晶则停表，结算用时不再增长。
7. `Enter` 重开后回到满值。

实现落点：`hud.gd` 的 `_update_clock()` 每帧读 `GameState.match_time`（走 autoload，不碰玩法节点）；数值仍只由 `MATCH_TIME_LIMIT` 决定，HUD 不存时间常量。
**已完成**：`ClockLabel` 顶部正中，7 条验收全部在 `_check_hud_p0` / `_check_time_limit` 里有对应断言。

**2. 水晶解锁 / "这一路打通了"没有反馈 — ✅ 已完成**

现状：`Events.crystal_unlocked` 有信号但全工程没人订阅；只有打水晶那一刻才弹"先拆塔"。

建议：`hud.gd` 订阅它，弹一次短横幅（例如 `MID LANE OPEN - CRYSTAL EXPOSED`），并在顶部留小标记表示哪几路已通。
验收：拆掉一路双塔 → 横幅出现；`_check_structures` 补一条断言。
**已完成**：`hud.gd` 订阅 `crystal_unlocked`，中央弹 `水晶已解锁` 3 秒（暂停不走），同一次解锁只弹一次；`_check_hud_p0` 验了“只弹一次”和文案。

**3. 兵线波次不可见 — ✅ 已完成**

现状：第一波和间隔都只在代码里，玩家毫无节奏感。
建议：HUD 顶部一行波次与下一波时间，数据由 `minion_spawner` 通过新信号或 `GameState` 字段播出去（不许 HUD 直接去 `get_node` 找刷兵器）。
验收：开局能看到倒数；`_check_minion_spawn` 补一条"首波前剩余时间在减少"。
**已完成**：`minion_spawner.publish()` 把 `wave_number` / `next_wave_in` 写进 `GameState`，HUD 只读；`_check_hud_p0` 验了 `首波 00:15` → `第 1 波   下一波 00:2x`。

**4. 局内没有拆塔数 / 死亡数 — ✅ 已完成**

建议：和倒计时同一行放敌方塔计数（`拆塔 2/6`）；死亡数放结算即可。
**已完成**：HUD 右上角常驻 `拆塔 n/6`（分母由 `GameState.enemy_tower_total` 统计，和结算同一个 `towers_destroyed` 口径）；死亡数仍在死亡遮罩与结算里。

### P1 · 调试效率（开发者可见）—— **4 条已全部完成**（见各条「已完成」）

**5. `F4` 调试面板 — ✅ 已完成**

第一版范围就三件事，别扩大：

- 一屏看内部状态：比赛阶段与时间、波次与下一波、双方塔存活、两个水晶是否护盾、玩家血量弹药、场上小兵数、当前目标、帧率。
- 一键重开（调 `GameState.restart_match()`，不另写一套重开逻辑）。
- 面板本身登记进系统表（它也是一个功能）。

硬要求：**直读真实状态**（`GameState` 字段、节点组计数、组件属性），不许塞模拟数据，不许自己维护一份平行数值；**发布版禁用**（`OS.is_debug_build()` 判断）；不做插件、不做控制台、不做属性编辑器。
验收：`F4` 打开能读数、再按关闭画面恢复；读数与场上实际一致（拆一座塔，计数立刻变）；导出构建里 `F4` 无反应。
**已完成**：`scripts/ui/debug_panel.gd`（CanvasLayer，`PROCESS_MODE_ALWAYS`，`OS.is_debug_build()` 为假时 `queue_free`）；顶栏 6 组读数 +「重新开局」按钮；`_check_debug_p1` 验了开关/暂停/真实数据/按钮接线。

**6. 索敌目标不可见（塔在打谁、小兵在打谁）— ✅ 已完成**

建议：F4 里两行汇总（几座塔在打、几个小兵在交战）；需要细节时列出单位与目标。
塔的 `selector.find_target()` 结果目前算完就丢，加一个只读属性缓存最近一次结果即可（纯新增，不改行为）。
**已完成**：`tower.gd` / `minion.gd` 各加 `target_name` / `target_team` 只读缓存（目标死或消失就清空），索敌逻辑一行没改；F4 各列 4 行。

**7. 兵线停刷条件没入口 — ✅ 已完成**

建议：F4 一行显示是否在刷兵（`minion_spawner.is_spawning()`）。
**已完成**：`minion_spawner.stop_reason()` 返回 `running` / `paused` / `victory` / `defeat` / `disabled`（面板上显示为 进行中 / 暂停 / 胜利 / 失败 / 已关闭），F4 的「刷兵」行直读；`_check_debug_p1` 逐个断言。

**8. 伤害数值与距离不可见（距离衰减只能靠感觉）— ✅ 已完成**

建议：F4 显示"上一发：距离 / 伤害"（`rifle.gd` 加只读的上一发记录）。只放调试面板，不进玩家 HUD。
**已完成**：`rifle.gd` 记 `last_shot_distance` / `last_shot_damage` / `last_shot_hit`（伤害公式没动），F4 的「上一发」行直读；玩家 HUD 没加。

### P2 · 体验与文档（补齐即可）—— **3 条已全部完成**

**9. HUD 顶部操作行缺键位 — ✅ 已完成**

现状：只写了开火、换弹、暂停、`F1`、`F2`，缺 `WASD`、`Space`、`F3`。
建议：补成两行（移动一行，战斗与调试一行）。
**已完成**：`HintLabel` 改为 `WASD 移动 | 空格 跳跃 | 鼠标左键 开火 | R 换弹 | Esc 暂停 | F1 受伤 | F2 死亡 | F3 伤害百倍 | F4 调试`；§3 操作表补了 `F4` 行；`_check_hud_visibility_p2` 用 FileAccess 读文档断言。

**10. 小兵没有血条，准星也不报它的血量 — ✅ 已完成**

建议：HUD 的目标识别加一个分支显示小兵血量（和塔一致）；世界空间血条可选。
**已完成**：`minion.tscn` 挂 `HealthBar`（复用塔的 `health_bar_3d.gd`，0.9m 宽、低于 30% 变红）；`hud.gd` 的 `_describe_target` 加 `minions` 分支 → `敌方/我方小兵 300 / 300`。血量与伤害数值没动。

**11. 规则只写在文档里 — ✅ 已完成**

现状：小兵不打水晶、塔优先打小兵、到点判负，只有 `DEVELOPMENT.md` §3.2 写了。
建议：开局那段空档（正好是首波倒计时）轮流显示三句规则，或写进暂停面板。文档已可查，此项优先级最低。
**已完成**：`hud.gd` 的 `_build_onboarding` 在开局显示 5 秒三行提示（15:00 拆水晶 / 三路每路两塔 / WASD·空格·鼠标左键·R），到点自动收起，暂停时不走。

---

## 4. 目录结构

```
project.godot                 4.8 工程设置：输入映射、碰撞层名、Autoload、窗口 1600x900、全局主题 `[gui] theme/custom`（中文字体）；物理引擎显式 Jolt；60Hz / Forward+ 用 4.8 默认值
export_presets.cfg            Linux / Windows 导出配置
icon.svg / icon.svg.import    工程图标（4.8 导入格式）
assets/materials/*.tres       灰盒材质（只调颜色，改这里即可）
assets/fonts/NotoSansSC-UI.otf    界面中文字体（Noto Sans CJK SC 子集，986 字形，约 170 KB）
assets/fonts/NotoSansSC-UI.otf.import  字体导入参数（`allow_system_fallback=false`，不依赖系统字体）
assets/fonts/ui_theme.tres        全局 Theme：默认字体就是上面这个子集
assets/fonts/OFL.txt              字体许可证（SIL OFL 1.1），随字体分发
resources/weapons/rifle.tres  步枪数值（改数值不改代码）
resources/minions/melee.tres  近战兵数值（300 血 / 20 伤 / 1.0s / 2m / 4 m/s）
resources/minions/ranged.tres 远程兵数值（180 血 / 25 伤 / 1.25s / 14m / 4 m/s）
scenes/main.tscn              入口场景，只做加载
scenes/match/match.tscn       一局：地图 + 玩家 + 靶子 + 弹道线 + HUD + 12 座塔 + 2 座水晶 + 刷兵器（`Structures` / `MinionSpawner`）
scenes/world/tower.tscn       防御塔：塔基/塔身/受击区/血量/索敌组件/血条
scenes/world/crystal.tscn     基地水晶：核心/受击区/血量/血条
scenes/map/map.tscn   地图壳（几何由脚本生成，见 scripts/world/map.gd）
scenes/actors/player.tscn     玩家：CharacterBody3D + Head + Camera3D + Rifle + Health
scenes/actors/dummy_target.tscn  靶子：StaticBody3D + Mesh + Health + DamageReceiver
scenes/combat/rifle.tscn      武器节点（挂在相机下）
scenes/actors/minion.tscn     小兵：CharacterBody3D + Mesh + Health + DamageReceiver
scenes/ui/hud.tscn            HUD：准星、生命、弹药、提示、暂停面板（文案全中文）
scripts/**/*.gd               19 个 GDScript 源文件（清单见下）
scripts/**/*.gd.uid           4.8 为每个脚本生成的 UID 侧车文件（提交入库）
scripts/autoload/events.gd    全局信号总线（HUD 与玩法唯一的连接点）
scripts/autoload/game_state.gd 比赛状态 / 计时 / 暂停 / 重开
scripts/components/team.gd          阵营常量（preload 引用，无 class_name）
scripts/components/health.gd        可挂载血量组件
scripts/components/damage_receiver.gd        受击判定区（阵营免伤、伤害倍率在这里）
scripts/components/target_picker.gd 索敌组件：5Hz 刷新、阵营过滤、小兵优先、视线判定
scripts/components/hourglass.gd     沙漏组件：只管一段固定时长的等待（换弹计时用它）
scripts/combat/weapon_stats.gd  武器数值 Resource（含连射扩散）
scripts/combat/rifle.gd 瞬时射线武器（射速、弹药、换弹、散布、连射扩散、准星探测）
scripts/combat/tracer.gd      弹道线可视化（零资产）
scripts/actors/player.gd 第一人称移动 / 跳跃 / 视角 / 开火 / 后坐力 / 受击 / 死亡复活
scripts/actors/dummy_target.gd 靶子：闪白、击毁、复位（加入 `dummies` 组供 HUD 识别）
scripts/actors/minion.gd     小兵：沿路推进、目标优先级（兵 > 塔 > 玩家）、攻击、死亡移除
scripts/actors/minion_stats.gd 小兵数值 Resource（兵种差异只写在 .tres 里）
scripts/world/minion_spawner.gd 三路刷兵：0:15 首波 / 30 秒一波 / 红方每 3 波 +1 近战（上限 7 兵）
scripts/world/map.gd  三路地图数据表 + 几何生成
scripts/world/tower.gd        防御塔行为：索敌、射程、开火、被摧毁
scripts/world/crystal.gd      水晶行为：无敌开关、被摧毁上报
scripts/world/health_bar_3d.gd 世界空间血条（面向相机、按比例缩放）
scripts/ui/hud.gd             自绘准星/血条 + 受击红晕 + 换弹进度 + 死亡遮罩 + 结算 + 目标标签
tests/smoke_test.tscn/.gd     无头冒烟测试（284 项，不参与导出）
docs/阶段0验收摘要.md          阶段 0 验收对照表与复现步骤（历史记录）
docs/阶段1验收摘要.md          阶段 1 验收清单、参数化清单与取舍记录（历史记录）
docs/阶段2验收摘要.md          阶段 2（4.3 时期）验收清单、塔/水晶参数与取舍记录（历史记录）
docs/4.8重写验收摘要.md        4.8 原生重写验收：分支/提交、测试、冷启动、构建、截图、旧版/新版对照、已知差异
docs/logs/                    4.8 冒烟测试与冷启动日志（纯文本）
docs/screenshots/             各阶段截图；`48_*.png` 是 4.8 重写实拍（出生点/三路/敌我塔/水晶/HUD/胜负/俯视）
```

## 5. 手感与数值调参位置

| 想改什么 | 改哪里 |
| --- | --- |
| 移动速度 / 地面加速 / 刹车 / 空中加速 / 跳跃 / 重力 / 鼠标灵敏度 / 俯仰上限 | `scenes/actors/player.tscn` → `Player` 检查器（`player.gd` 的 `@export`） |
| 土狼时间 / 跳跃缓冲 / 跳跃截断（短按小跳） | 同上 |
| 后坐力：每发上抬 / 左右随机 / 回正速度 | 同上 |
| 复活时间 / 训练自伤伤害 | 同上 |
| FOV、近裁面 | `scenes/actors/player.tscn` → `Head/Camera3D` |
| 伤害 / 射速 / 射程 / 基础散布 / 弹匣 / 换弹 | `resources/weapons/rifle.tres`（运行中改也即时生效） |
| 连射扩散：每发增量 / 上限 / 回收速度 | 同上（`bloom_per_shot` / `max_bloom_deg` / `bloom_recover_per_sec`） |
| 玩家血量 | `scenes/actors/player.tscn` → `Health.max_hp` |
| 靶子血量 / 复位时间 / 闪白时长 | `scenes/actors/dummy_target.tscn` → `Health.max_hp` / `DummyTarget` 检查器 |
| 地图尺寸、三条路位置、横廊与墙体 | `scripts/world/map.gd` 顶部的常量（纯数据，改数字即可） |
| 塔的位置 / 属于哪一路 / 属于哪方 | `scenes/match/match.tscn` 的 `Structures` 节点：每座塔的 `position`、`lane`、`team` |
| 塔的阵营色（蓝/红） | `scripts/world/tower.gd` 顶部的 `BLUE_COLOR` / `RED_COLOR`（整座塔染色，塔顶和底座自发光） |
| 准星敌我提示的刷新频率 / 文案 | `scripts/combat/rifle.gd` 的 `aim_probe_interval`（默认 0.1s）；文字在 `scripts/ui/hud.gd` 的 `_describe_target()` |
| 水晶位置 | 同上 `Crystal_Blue` / `Crystal_Red` |
| 塔血量 | `scenes/world/tower.tscn` → `Health.max_hp`（5000） |
| 塔伤害 / 攻击间隔 / 射程 | 塔节点的 `attack_damage`（150）/ `attack_interval`（1.2s）/ `attack_range`（30m） |
| 索敌刷新频率 / 视线层 | 塔底下 `TargetPicker` 节点 |
| 水晶血量 | `scenes/world/crystal.tscn` → `Health.max_hp`（6000） |
| 血条宽度与颜色 | 塔/水晶的 `HealthBar` 节点 |
| HUD 配色 / 尺寸 | `scripts/ui/hud.gd` 的 `_draw()`；文字在 `hud.tscn` |
| 低血量阈值 / 受击红晕时长 / 准星张开幅度 | `scripts/ui/hud.gd` 顶部的常量 |
| 小兵血量 / 伤害 / 攻击间隔 / 射程 / 移速 / 对塔减伤 | `resources/minions/melee.tres`、`ranged.tres` |
| 首波时间 / 波次间隔 / 每波数量 / 红方成长 | `scripts/world/minion_spawner.gd` 顶部常量（`FIRST_WAVE_DELAY` / `WAVE_INTERVAL` / `BASE_MELEE` / `MAX_EXTRA_MELEE`） |
| 小兵出生点与终点 Z | 同上（`SPAWN_Z_BLUE` / `SPAWN_Z_RED` / `GOAL_Z_*`） |
| 小兵索敌范围 / 刷新间隔 | `scripts/actors/minion.gd` 的 `SIGHT_RANGE`（15m）/ `SCAN_INTERVAL`（0.2s） |
| 一局硬时限 | `scripts/autoload/game_state.gd` 的 `MATCH_TIME_LIMIT`（900 秒） |
| 界面字体 / 字号 | `assets/fonts/ui_theme.tres`（`default_font` / `default_font_size`）；字体文件见 2.2 |
| 界面文案 | `scenes/ui/hud.tscn`（静态标签）、`scripts/ui/hud.gd`（动态文字、准星文案）、`scripts/ui/debug_panel.gd`（F4 面板） |

## 6. 读代码前需要知道的约定

1. **不用 `class_name`，一律 `preload`**：每个脚本要用别的脚本时写
   `const Team = preload("res://scripts/components/team.gd")`，类型标注也用这个常量（`var health: Health`）。
   这样第一次打开工程、全局类缓存还没生成时也不会出现 `Identifier "Team" not declared` 之类的解析错误。
2. **HUD 不认识具体脚本类型**：判断准星目标只用节点组和 `has_method()`——
   `towers`（塔）、`crystals`（水晶）、`dummies`（训练靶）、`get_team()`（敌我）、`is_protected()`（水晶护盾）；
   血量直接读目标子节点 `Health` 的 `current` / `max_hp`。想加新可瞄准单位，只要挂 `DamageReceiver` + `Health` 并进对应组。
3. **射线只查 `world` + `damage_receiver` 两层**（`hit_mask = 1 | 16`），命中后交给 `DamageReceiver` 组件判断阵营与倍率。
   好处：武器代码不认识任何单位类型；要加"爆头"，多挂一个 `DamageReceiver` 调倍率即可。
4. **射线起点是相机中心**（保证"准星指哪打哪"），弹道线起点比相机偏右下 0.6 m，只是为了让线可见。
5. **HUD 只订阅 `Events`**，不持有玩家/玩法对象引用；删掉 `UI` 节点游戏照常运行。
6. **地图是数据表生成的**：`map.gd` 里 `BLOCKED_X`（侧翼）与 `BLOCKED_Z`（基地/横廊之外）
   两组区间决定墙体，改地图不用在编辑器里拖节点。
7. **索敌用一个组接口**：任何想让塔打它的单位，只要 `add_to_group("units")` 并实现 `get_team()` / `is_alive()`；
   想被优先锁定就再加 `add_to_group("minions")`。塔本身不认识任何具体单位类型。
8. **胜负只认结构死亡**：塔/水晶的死亡都走 `Health.died` → `GameState`，塔被摧毁会重算「某路是否打通」，
   水晶被摧毁直接判胜负；`GameState.Result` 驱动 HUD 结算遮罩。
9. **友军免伤写在 `DamageReceiver` 里**：受击区会拿伤害来源的 `get_team()` 和自己的 `team` 比，
   同阵营直接忽略并广播 `friendly_fire_blocked`。所以"自己的塔不能拆"是一条通用规则。
10. **准星敌我信息是武器顺手打的射线**：`Rifle` 每 0.1 秒沿准星打一条只认 `world + damage_receiver` 层的射线，
    把指着的单位通过 `Events.aim_target_changed` 告诉 HUD。
11. **物理引擎显式写死为 Jolt Physics**：Godot 4.6 起新工程默认 Jolt，4.8 的 `DEFAULT` 也是它；本工程在 `project.godot` 里
    写死 `3d/physics_engine="Jolt Physics"`，避免换机器/换版本时行为漂移。塔的索敌、射线、CharacterBody3D 移动都按
    这个引擎回归过；同一套测试在 `GodotPhysics3D` 下除「引擎设置断言」外也全部通过（见验收摘要）。

12. **界面文案一律简体中文，字体走全局 Theme**：`project.godot` 的 `[gui] theme/custom` 指向 `assets/fonts/ui_theme.tres`，
    所以 `Label.new()` 这种运行时创建的文字也自动用中文字体；不要用 `SystemFont`、不要用引擎内置字体、也不要逐节点设字体。
    新增中文文案后按 2.2 重新生成一次子集，否则可能显示方块。

## 7. 调试手段

| 场景 | 手段 |
| --- | --- |
| 射线/碰撞不对 | 编辑器 `调试 → 可见碰撞形状`，直接看碰撞体与射线落点 |
| 逻辑不对 | 下断点，`F5` 启动后在调试器看局部变量 |
| 帧率/耗时 | `调试器 → 分析器 / 监视器` |
| 启动有报错 | 终端跑 `godot --path . 2>&1 \| tee run.log` 看 stderr |
| 回归验收 | `godot --headless --path . res://tests/smoke_test.tscn`（退出码 0 = 全过） |
| 冷启动检查 | 干净目录（无 `.godot`）→ `godot --headless --path . --import` → 跑主场景与冒烟测试；步骤与结果见 `docs/logs/4.8_cold_start.txt` |
| 想快速拆塔/看伤害 | 按 `F3` 切到伤害 ×100（30 发弹匣足够拆塔）；**F3 只是调试开关，正常数值仍在 `rifle.tres`**，代码里 `stats.damage` 不会被改 |
| 想看内部状态 | `F4` 调试面板（只 debug 构建）：直读 `GameState` / 节点组 / 组件属性，带「重新开局」，发布版禁用；`scripts/ui/debug_panel.gd` |

### 7.1 功能键位表

| 键 | 作用 | 状态 |
| --- | --- | --- |
| `F1` | 自伤 200（看受击红晕、低血量提示） | 已有 |
| `F2` | 直接死亡（看 8 秒复活流程） | 已有 |
| `F3` | 伤害 ×100（HUD 顶部出现 `伤害 ×100`） | 已有，发布版需关掉 |
| `F4` | 调试面板（直读真实状态 + 一键重开） | 已有，发布版禁用 |

## 8. 导出可执行文件

```bash
# 首次：编辑器 → 编辑器菜单 → 管理导出模板 → 下载并安装 4.8 stable 模板
# 或者把 Godot_v4.8-stable_export_templates.tpz 里的模板解压到 %APPDATA%\Godot\export_templates\4.8.stable\
godot --headless --path . --export-release "Linux/X11" build/linux/fps-moba.x86_64
godot --headless --path . --export-release "Windows Desktop" build/windows/fps-moba.exe
```

`export_presets.cfg` 已配置好两个预设（PCK 内嵌，产物是单文件）。
`build/` 已被 `.gitignore` 忽略，不进版本库；导出后产物在 `build/linux/fps-moba.x86_64`、`build/windows/fps-moba.exe`。

## 9. 阶段 2 范围与已知限制

**阶段 2 做的**：三路灰盒地图（沿用）、每路 2 座塔（共 12 座，Z=40/65 我方、85/110 敌方）、
双方基地水晶（(60,10) / (60,140)）、阵营配色、塔的索敌/射程/攻击/血条/被摧毁、
水晶「该路双塔全毁才解锁」、胜负判定与结算遮罩、回车重开。

**阶段 0/1 已有**：第一人称移动/跳跃/视角、hitscan 射击（连射扩散/后坐力/换弹）、距离衰减、
靶子、受击反馈、死亡与 8 秒复活、HUD、暂停与重开、无头冒烟测试。

**本阶段刻意没做**：野怪、经济、装备、英雄、敌方英雄 AI、攻城兵、小地图、基地回血、爆头。
（兵线 / 小兵 / 15 分钟超时判负已在「兵线阶段」补上，见 9.3。）

**其他限制**：

- **塔优先小兵**：小兵在 `units` + `minions` 组，塔的 `TargetPicker` 会先锁小兵，塔代码没改。
- 玩家出生点在 (60,0,4)：水晶占了 (60,10)，出生点后移避免卡进结构里。
- 受击方向指示需要来源坐标；塔开火时传的是塔的位置，所以被塔打时方向圈是对的。
- 复活是「满血 + 满弹匣」，泉水回血属于后续阶段。
- **界面文案全中文，字体是仓库内的子集**：`assets/fonts/NotoSansSC-UI.otf` 只收了工程里出现过的字符（986 字形），
  新增中文文案若不在子集里会显示方块；导入参数是 `allow_system_fallback=false`，缺字不会回退系统字体。补字见 2.2。
- 窗口标题取自 `project.godot` 的 `config/name`（`FPS-MOBA 阶段 2`）；`export_presets.cfg` 的 `application/product_name`
  还是旧值 `FPS-MOBA Stage 0`，只影响导出产物元信息，不影响游戏内界面，需要时自己改。
- 没有 Vulkan / D3D12 的虚拟机里，Forward+ 产物要加 `--rendering-method gl_compatibility`（或让 Godot 自动回退 OpenGL）才出画面；真机不需要。
- Windows 构建已在 4.8 下用 `--headless` 启动验证过；Linux 构建已导出但本机是 Windows，未实跑 Linux 二进制。

## 9.1 打塔没伤害修复（基线 17b0895，已包含在本次重写里）

基线复现的四个原因：我方塔没有免伤（`DamageReceiver` 不看阵营）；中路 4 个训练靶挡住弹道；没有可读反馈（塔血条太小、无阵营提示）；
出生点正前方 4.5m 就是自家水晶受击区。修法：`DamageReceiver` 先比阵营、同阵营免伤并广播 `friendly_fire_blocked`；
训练靶挪进内环横廊；塔整座染阵营色并带自发光，准星指塔显示 `我方/敌方防御塔` + 血量；冒烟测试补到 91 项（4.8 重写时再加 14 项启动检查 → 105 项）。

## 9.2 4.8 重写要点

- 工程、场景、资源、导入文件、`.uid` 侧车全部用 Godot 4.8 重新生成/保存，`project.godot` 的 `config/features` 为 `("4.8", "Forward Plus")`。
- 所有脚本去掉 `class_name`，改为 `preload` 显式引用；HUD 的目标识别改为节点组 + `has_method()`，不再出现 `target is Tower` 这类写法。
- 冒烟测试重写为 105 项（含启动/加载检查），并新增冷启动实测（干净目录 → 首次导入 → 主场景 → 测试，零报错）。
- 物理引擎显式设为 `Jolt Physics`（4.8 新工程默认值），射线/CharacterBody3D/Area3D 行为已回归；Linux 与 Windows 构建均已用 4.8 模板导出。
- 重写没有改动玩法、地图尺寸、塔位与数值；根 `README.md` 与 `wip/phase3` 均未改动。

## 9.3 兵线阶段的取舍与已知限制

- **小兵不做寻路**：只沿本路中心线直走，`collision_mask = 0`（不撞塔、不撞彼此、不撞玩家）。
  好处是永远不会卡死；代价是小兵会从塔身和玩家身上穿过去。要做「绕塔」得引入导航或转向逻辑，这版刻意不做。
- **不做「被玩家打了转火 5 秒」**：设计稿 4.3 的第 1 条优先级没实现，当前固定是「敌方小兵 > 塔 > 玩家」，
  玩家站在小兵旁边也不会把小兵拉过去。这是为了让小兵行为可预测、好测。
- **小兵不打水晶**：走到敌方基地门口就停。水晶只能玩家自己拆（设计稿里也是「玩家是唯一胜负手」）。
- **塔对玩家「3 秒内被打过就转火」也没做**：塔固定「小兵优先，其次玩家」，属于塔的特殊机制，不在本阶段范围。
- **近战/远程外观只差尺寸和阵营色**：没有动画、没有音效、没有血条。
- **单程时间比设计稿的 22 秒长**：地图水晶到水晶 130m，4 m/s 走完约 28 秒；设计稿 22 秒是按更短的路线估的。
- **兵线僵持点**：这版小兵不看血量、不撤退，双方数值相同时会在中路互相磨；没有做「兵线被推回去」的节奏。

## 10. 与两份设计文档的差异（取舍记录）

1. **阶段编号**：《MVP 玩法设计稿》按 P0–P5 分层（P1 是兵线），《技术方案与阶段 0 骨架》只写了阶段 0 与阶段 2 的粗略内容。
   本项目按负责人给的「阶段 2 = 三路塔 / 水晶 / 胜负，不做兵线」执行，差异与理由写在
   `docs/阶段2验收摘要.md` 第零节（阶段 1 见 `docs/阶段1验收摘要.md`）。
2. **数值**取《MVP 玩法设计稿》7.1 节：25 伤 / 600 RPM / 30 发 / 30 m 满伤、30–60 m 半伤；
   塔 5000 血 / 150 伤 / 1.2s / 30m；水晶 6000 血。
   技术方案 3.5 节的 18 伤 / 400 RPM 是更早的占位值，未采用。
3. **复活时间 8 秒**：MVP 设计稿 7.1 / P4 是 8 秒，技术方案早稿写过 5 秒，采用 8 秒。
4. **碰撞层**：技术方案正文把受击层（层名 `damage_receiver`）列为第 5 层，但示例代码写的是 `1 | 32`（第 6 层）。
   本项目统一为**第 5 层（值 16）**，`trigger` 为第 6 层。
5. 塔的「玩家打塔后被转火」规则（设计稿 P2 第 3 条）没做：现在塔的目标永远按「小兵优先、其次玩家」选，还没有仇恨记忆。
