# 《Launchpader》Stage Effects 演出系统技术规范

本版只控制判定面 16 格的半透明填色。玩家演奏的是一段预先编排的灯光，音乐始终完整播放。演出只读游戏时间、谱面和判定结果，不改音符材质、运动或判定窗口。

## 1. 第一次运行

用 Godot 4.7.1 打开 `launchpader/project.godot`，等导入结束。双击以下任一场景，按 **F6 运行当前场景**。F5 仍运行原 Gameplay 和第 11 号谱面。默认手动演奏，倒数预备时间为 3 秒，Esc 暂停或继续。重试时停止后再按 F6。演出部分结束后音乐继续，完整音轨约 66.92 秒。

| 入口 | 演奏方式 |
| --- | --- |
| [Demo A](../../scenes/gameplay/stage_demo_a.tscn) | 0.575 秒按 R，2.075 秒双押 T + Y，3.45 秒按 U。先出现左蓝列，再向右铺满，最后变红淡出。故意漏 Y，检查扩散是否撤回。 |
| [Demo B](../../scenes/gameplay/stage_demo_b.tscn) | 约 16 秒，25 个音符，共 4 句。音乐第一下就按 R，预备段可看见音符接近。 |

网格行优先，从玩家视角左上角起。4 也可触发 00，I 也可触发 07。

```text
00 01 02 03      5 6 7 8
04 05 06 07      R T Y U
08 09 10 11      F G H J
12 13 14 15      V B N M
```

Demo B 按键速查，括号内同时按。位置用音乐秒数，不含预备时间。

| 乐句 | 按键 | 观察点 |
| --- | --- | --- |
| 0–4 秒 | R T Y U | 每次多一列蓝色，漏一键保留缺口 |
| 4–8 秒 | F J (G H) T Y (R U) | 两侧聚拢、中心十字、外圈 |
| 8–12 秒 | 8.075 秒按住 F，右手依次点 J U Y H，保持 F 到 11.45 秒 | 持续底色和内外圈随 Hold，横行由 Tap 分别触发。提前松开 F，横行仍能添加 |
| 12–16 秒 | 5 8 T Y G H (V M) | 四角和中心组成 X，末双押触发白色中心、青紫波和红色外圈 |

用 Godot 解码 `res://assets/audios/Megalovania-60.mp3`，以约 5 毫秒一窗比较开头振幅上升沿。前几个强起音约在 0.075、0.200、0.326、0.576、0.952 秒，前 16 秒的起音序列自相关在 2.0 秒处有强峰。按 120 BPM、4/4、8 小节处理，保留旋律切分。旧谱的约 0.11 秒起点和整个项目的 Chart Offset 都未改。实际听感仍要结合设备延迟复核。

## 2. 节点及数据流

```text
Gameplay
├─ MusicPlayer / GameplayClock
├─ ChartPlayer / NoteSpawner / NoteJudge / NoteMotionController
├─ Tunnel
│  ├─ Notes
│  └─ JudgmentSurface
│     ├─ Cells / Cell00 … Cell15
│     ├─ CellInputController
│     └─ AutomaticCellInputController
└─ StageEffects
   ├─ GridLightController
   ├─ StageEffectPlayer
   ├─ StageEffectTestController
   └─ PerformanceController
```

- `chart/chart_player.gd` 编译游戏谱，分配 ID，发送 chart_changed。NoteSpawner 在 setup 前把 ID 和结果信号接入两个音符类型，换谱、停止、结束和重开时移除旧音符。
- `player/cell_input_controller.gd` 保留原输入映射和按下、松开通知，仅向网格提交按压状态。自动按键仍走这条路径。
- `note/note_judge.gd` 统一发出 judged。Tap 成功由 Judge 记录，Tap 超时由音符通知 Judge，Hold 由状态机通知 Judge。
- `stage_effects/grid_light_controller.gd` 是判定格材质的唯一写入者。启动时复制 Cell00 的 StandardMaterial3D 给每一格，事件不创建新材质。
- `stage_effects/stage_effect_player.gd` 维护延迟中及播放中的灯光，按组停止或弱化，并单独管理即时判定确认。
- `stage_effects/stage_effect_library.gd` 将模板展开成单格事件。`stage_effects/performance_chart.gd` 在加载时检查乐句、查找音符并预编译模板。两者均不需要场景节点。
- `stage_effects/performance_controller.gd` 维护 ID 到节点的索引、Hold 资格、分组和乐句边界。
- `../development/stage_effect_test_controller.gd` 只播放 preview 组，不发送按键或判定。

## 3. Inspector、图层与合成

在两个测试场景中均可选中继承的节点，建议在运行前选好模式。

| 节点 | 字段 | 作用 |
| --- | --- | --- |
| StageEffects/PerformanceController | Mode | Gameplay Only 关闭正式灯光。Automatic Performance 在谱定时刻播放完整演出，玩家照常判定。Player Driven Performance 默认由真实判定驱动 |
| 同上 | Performance Chart | 与游戏谱配对的 GDScript，无脚本则仅保留基础反馈与预览 |
| StageEffects/GridLightController | Stage Effects Enabled | 总显示开关，包括预览。关闭时输入和判定仍有效，时间继续 |
| 同上 | Global Effect Brightness / Opacity | RGB 倍率 0–2，透明度倍率 0–1，默认均为 1 |
| 同上 | Maximum Effect Alpha | 默认 0.35，限制舞台层与底色合成后的透明度，不压低原底色 |
| 同上 | Input Feedback Enabled / Judgment Feedback Enabled | 独立开关，默认均开启 |
| 同上 | Inactive Color / Active Color | 从输入控制器迁来的原始底色与按住色 |
| StageEffects/StageEffectTestController | Shortcuts Enabled / Origin / Color / Duration / Direction | 开关预览按键，选择起点、主色、单格时长、扫描方向 |
| ChartPlayer | Test Chart Script / Chart Offset | 游戏谱脚本与全谱偏移，秒。替换游戏谱时同步指定对应演出谱 |
| Tunnel/JudgmentSurface/AutomaticCellInputController | Automatic Input Enabled / Disable Manual Cell Input | 默认不自动按键。要测试真实自动命中，可启用自动输入并禁用手动输入。三模式比较时保持自动按键关闭 |

演出内部按照启动顺序用 Godot Color.blend 做 source-over，后启动的在上。单格可用 `set_light(5, Color.BLUE, 1.0, 0.3, true)`，最后一项传 false 关闭该格静态光。动画叠在静态光上，组合后乘全局亮度并钳制 RGB、限制 alpha，再叠到底色上。按住时使用原 Active Color，松开即显示当时的演出进度。最上层是 0.12 秒衰减的判定确认，成功偏白青，Bad/Miss 为弱红色。所有演出清除后恢复原色，仍按住的输入不会被清除。

## 4. Light Event 与模板

```gdscript
var light := {
    "cell": 5, "color": Color("318aff"), "brightness": 1.0, "alpha": 0.3,
    "delay": 0.0, "fade_in": 0.03, "hold": 0.12, "fade_out": 0.25
}
player.play([light], player.gameplay_clock.get_gameplay_time(), "example")
```

这里 player 是 StageEffectPlayer。上述低层接口接收已校验事件，cell 必须为 0–15，color 必须为 Color。时长均用秒，渐入为 0 即刻点亮。可用 `player.stop_group("example")` 停止同组，也可用 `set_group_gain` 修改强度。不要用正式节点的 `node/` 前缀或开发组 `preview` 命名自定义组。

模板参数用 Dictionary。默认 color 为 #318aff，brightness 为 1，alpha 为 0.3，duration 为 0.5，fade_in 为 0.025，fade_out 为 0.25，interval 为 0.09，delay 为 0。duration 含渐入和渐出，不含延迟。先分配渐入，再从剩余时长分配渐出，余下时间保持。end_color 可让颜色随单格进度线性变化。cells 为可选格号数组，用于过滤模板覆盖范围。origin 默认 5，可用 cell 指定。调试时让游戏窗口获得焦点，按物理键，勿加修饰键。

| 键 | effect | 范围和参数 |
| --- | --- | --- |
| Q | flash_cell | origin 指定单格 |
| W | flash_row | row 取 0–3，缺省用起点所在行 |
| E | flash_column | column 取 0–3，缺省用起点所在列 |
| A | flash_all | 全部或 cells 子集 |
| S | cross_burst | 沿起点行列按距离扩散 |
| D | radial_wave | 到起点的欧氏距离乘 interval |
| Z | scan | direction 取 down、up、right 或 left，表示行进方向 |
| X | inner_ring | 5、6、9、10 |
| C | outer_ring | 其余 12 格 |
| 1 | inner_outer_alternation | 内、外各两次，间隔 interval |
| 2 | custom_pattern | 16 项 pattern 同时显示 |
| 3 | pattern_build | 按行依次添加非零格，先亮的格延长保持至共同渐出 |
| 9 | color_wave | 沿 direction 错时渐变至 end_color，默认紫色 |
| 0 | 清除预览 | 只停止 preview，不清除正式组 |

自定义图案按格号依次填写 16 个 0–1 的亮度权重。零跳过，0.5 只乘一半 RGB，不改变时长。下面是中心较亮的 X。

```gdscript
var pattern := [
    0.5, 0,   0,   0.5,
    0,   1,   1,   0,
    0,   1,   1,   0,
    0.5, 0,   0,   0.5
]
var lights := StageEffectLibrary.build("pattern_build", {
    "pattern": pattern, "interval": 0.08, "duration": 0.65, "color": Color("43dcff")
})
player.play(lights, player.gameplay_clock.get_gameplay_time(), "example")
```

## 5. 谱面与绑定

从 [Demo A 游戏谱](../development/test_charts/stage_demo_a.gd) 和 [Demo A 演出谱](../development/test_charts/stage_demo_a_performance.gd) 复制一对新脚本。复制 Demo A 场景，在 ChartPlayer/Test Chart Script 和 StageEffects/PerformanceController/Performance Chart 换上这两个文件，保存并按 F6。只改演出时可复用原游戏谱。更复杂的示例见 [Demo B 游戏谱](../development/test_charts/stage_demo_b.gd) 和 [Demo B 演出谱](../development/test_charts/stage_demo_b_performance.gd)。

一对可以直接使用的最小脚本如下。游戏谱文件只描述音符，省略 Motion Plan 时沿用默认匀速运动。

```gdscript
extends RefCounted

static func get_chart_events() -> Array[Dictionary]:
    return [
        {"note_id": "tap", "lane": 4, "chart_time": 0.575},
        {"note_id": "bass", "note_type": "hold", "lane": 8,
            "chart_time": 2.075, "end_chart_time": 3.45}
    ]
```

对应演出谱文件如下。Tap 点亮一列，Hold 的中段叠加内圈，成功收尾后撤掉蓝列并向外扩散。

```gdscript
extends RefCounted

static func get_phrases() -> Array[Dictionary]:
    return [{
        "phrase_id": "intro", "start": 0.0, "end": 4.5,
        "nodes": [
            {"node_id": "blue", "note_ids": ["tap"],
                "effects": [{"effect": "flash_column", "params": {
                    "column": 0, "duration": 3.2, "color": Color("238aff")}}]},
            {"node_id": "center", "note_ids": ["bass"], "trigger": "sustain",
                "offset": 0.5, "end_offset": 1.35,
                "effects": [{"effect": "inner_ring", "params": {"duration": 0.85}}]},
            {"node_id": "out", "note_ids": ["bass"], "trigger": "complete",
                "clear": ["blue"],
                "effects": [{"effect": "radial_wave", "params": {
                    "origin": 8, "interval": 0.08, "color": Color("38eaff")}}]}
        ]
    }]
```

- Note ID 可以是非空字符串或整数，统一转字符串，整数 1 和字符串 "1" 等价。@ 开头保留。未填写时用原始数组的零基下标，如 @0，与运行时排序、生成顺序和 Lane 无关。无效和重复的显式 ID 会警告并回退到下标。重排、插入旧谱面音符会改变下标，长期绑定应写显式 ID。
- Performance Phrase 的 phrase_id 全谱唯一。start、end 是谱面秒数，范围左闭右开。节点时间从音符推导，计划触发点须在句内。玩家可以在原判定窗口内提前击中首拍。句末强制清理该句所有组。建议预留尾音的最晚命中和淡出时长。
- Performance Node 的 node_id 全谱唯一。note_ids 指向一个音符或同一时刻的多音符。effects 可含多个模板，按数组顺序进入同一组。clear 可列出同句前面已定义的节点 ID，启动时停止那些组。让前一个模板的 duration 延续到下一次操作即可叠加，想替换时用 clear。已经执行的 clear 不回滚。
- trigger 默认 hit，可绑定 Tap 或 Hold 头。sustain、complete 只能绑定一个 Hold。offset、end_offset 相对理想头部时间，默认从 0 到整段持续时长，要求落在 Hold 范围内。sustain 仅在成功按住后有资格，正常完成和失败都会停止持续组。complete 只在成功时播放。按节拍推进可以为同一 Hold 写多个 offset 或用 interval，沿用当前规范，不新增 Sustain Tick 判定。
- 错误节点会跳过并在 Output 输出乐句 ID、节点 ID 与原因，包含不存在的 ID、重复 ID、不同步组合、非法 Hold 区间、未知模板、格号、持续时间和图案错误。演出谱仍是可执行 GDScript，语法错误需先由 Godot 修正。

## 6. 判定、同步与生命周期

`NoteJudge.judged(result)` 的字段为 note_id、lane、note_type、event_type、judgment、judgment_time 和 timing_error。时间单位为秒。Tap 和 Hold 头相对 hit_time，尾部相对 end_time，负值表示提前。hold_released_early 在容错耗尽才确认，保留首次松手时刻。

| 事件 | 行为 |
| --- | --- |
| tap_hit / tap_miss | Perfect、Accurate、Excellent 全量，Bad 乘 0.22，Miss 停组。空按没有事件 |
| hold_started | 一条事件同时代表头部成功和进入持续状态 |
| hold_failed | 头部 Bad 或 Miss 不启动持续演出 |
| hold_released_early | 沿用 0.01 秒断触容错，超过后撤掉该 Hold 的绑定组并取消后续节点 |
| hold_completed | 按至尾点或在允许的 0.07 秒内提前松开。尾点已过但本帧还未更新时松手也只完成一次 |

双押的首个结果立即启动节点，后续结果只降低当前组强度。任意 Miss 撤销本组，其他节点独立推进。已消逝的画面不会重放。失败策略统一在 PerformanceController 中定义。

正式时间源唯一为 GameplayClock。预备段为负数，ChartPlayer 已将 chart_offset 加入 chart_time 和 end_chart_time。演出直接使用编译后的 hit_time 和 end_time，只向乐句边界另加一次偏移。旧 Tap 的显式 hit_time 仍按原规则视为运行时秒数。

每帧先处理游戏与原自动输入，再推进演出节点和灯光，处理优先级依次为 100、110、120。动画用当前时间减启动时间和 delay 计算渐入、保持、渐出。自动演出直接使用计划时刻，掉帧后采样正确进度。暂停冻结动画。时钟重新启动、停止、自然结束和谱面更换会清除活动组和即时判定。重开会重置节点资格、移除旧音符并重建自动按键计划。切模式时清除正式组，建议从头运行进行公平对照。

## 7. 扩展和回归

已有模板的组合优先写进 effects。增加新模板时，在 StageEffectLibrary.NAMES 末尾加名称，在 validate 校验参数，在 build 的 match 内选择格子、step 和 weight，复用公共灯光事件构造与时间轴。需要预览时同步在开发控制器 KEYS 末尾加入未占用按键，更新 tests/stage_effects_test.gd 的覆盖范围与数量断言。

在包含 project.godot 的目录执行以下 PowerShell 命令。新克隆先导入，整曲回放每段约 70 秒，使用 Dummy 音频输出。

```powershell
$godot = 'D:\Godot_v4.7.1-stable_mono_win64\Godot_v4.7.1-stable_mono_win64_console.exe'
& $godot --headless --import
& $godot --headless --script res://tests/stage_effects_test.gd
& $godot --headless --script res://tests/stage_effects_playback.gd -- a
& $godot --headless --script res://tests/stage_effects_playback.gd -- b
```

检查失败计数、SCRIPT ERROR 与整曲的 success、pause、remaining、results。旧谱回归以当前第 11 号谱的 278 个音符为基线。Demo A 预期 4 个结果，Demo B 预期 26 个结果，含 Hold 头、尾各一次。

## 8. 已知边界

- 只实现 4×4 半透明填色，强光叠加可能降低中心音符与远处双押的对比度。先降低 Global Effect Opacity 再做三模式对照，保留原中心格参数 -0.25、基础速度 30、相机和关闭的引导线。
- 原工程使用键盘 Input Map，本版未增加触屏映射。桌面截图、自动判定和静音时钟回放无法验证实体键盘冲突、iPad 多指触控、听感延迟与长期阅谱疲劳。
- 预览依赖正在运行的游戏时钟。中途换谱建议重启游戏时钟，玩家模式无法从任意跳转位置还原此前的命中历史。
- 全谱加载时预编译，运行时遍历节点和活动事件。更长、更密的演出应先在目标设备测帧耗，再考虑按乐句分段调度。当前没有独立谱面编辑器、额外光晕或边框通道。
