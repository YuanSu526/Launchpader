# 《Launchpader》Motion Plan 谱面格式与合法性规范

**适用版本：** 当前拆分后的 `NoteMotionController`、`NoteMotionCompiler`、`NoteMotionValidator`，包含 `base_speed_seconds` Anchor 与显式 Teleport。  
**文档范围：** 本文主要定义单个音符的运动谱面格式。`lane` 是否存在、lane 是否超出轨道数量、`note_type` 是否受支持等，仍由 `ChartPlayer`、`NoteSpawner` 或其他谱面层模块负责。

---

## 1. 基本概念与术语

### 1.1 Note Event 与 Motion Plan

**Note Event（音符事件）**是谱面中描述一颗音符的最外层数据。它至少说明音符属于哪条轨道、在谱面时间轴上的判定时刻，以及音符类型。例如：

```gdscript
{
    "lane": 0,
    "chart_time": 3.0,
    "note_type": "tap"
}
```

其中：

- `lane`：音符所属的轨道编号。当前 Motion Plan 系统只使用 lane 对应的轨道长度；lane 是否存在、是否超出轨道数量，由 `ChartPlayer`、`NoteSpawner` 或更高层谱面验证负责。
- `note_type`：音符类型，例如 `"tap"`。当前文档只规定运动格式，不规定所有可用音符类型。
- `motion_plan`：可选的自定义运动计划。省略时，系统为该音符生成默认匀速运动。

**Motion Plan（运动计划）**描述音符从生成到判定期间如何移动。它由 Segment、Anchor 和 Teleport 组成。Motion Plan 分为两个阶段：

1. **Authored Motion Plan（谱面输入运动计划）**：谱师写入谱面的数据，表达运动设计意图。
2. **Runtime Motion Plan（运行时运动计划）**：系统结合玩家速度、轨道长度和时间偏移后编译出的数据，供 `MovingNote` 实际计算位置。

本文中的 **authored** 表示“谱师输入、尚未经过运行时编译”；**runtime** 表示“已经由系统计算完成、可直接用于游戏运行”。

### 1.2 Chart Time、Hit Time 与 Chart Offset

`chart_time` 是谱师填写的**谱面原始判定时间**。它表示音符应在谱面时间轴的哪个时刻接受判定。Authored Segment、Anchor 和 Teleport 中的所有时间也都使用这条谱面时间轴。

`hit_time` 是系统生成的**运行时判定时间**，供 `NoteJudge`、`MovingNote` 和 Runtime Motion Plan 使用。正式谱面中，谱师应填写 `chart_time`，不应手写 `hit_time`。

两者关系为：

```text
hit_time = chart_time + chart_offset
```

`chart_offset` 是整张谱面相对于 Gameplay Clock 的统一时间偏移。Compiler 应同时平移：

- `chart_time` 对应的最终 Hit Time；
- Anchor `time`；
- Teleport `time`；
- Segment `start_time`；
- Segment `end_time`。

因此 Offset 只改变整套运动在游戏时间轴上的位置，不改变各事件之间的相对时间。谱师不应把 Offset 手动重复加入谱面字段。

### 1.3 Authored Segment 与 Runtime Segment

**Segment（运动段）**是“音符在一段连续时间内以某种速度移动”的定义。单独使用 Segment 一词时，它可以泛指谱面输入阶段或运行时阶段的运动段。

**Authored Segment** 是谱师写入 Motion Plan 的 Segment：

```gdscript
{
    "start_time": 4.0,
    "end_time": 5.0,
    "speed_scale": -1.0
}
```

它只保存：

- 谱面时间范围；
- 相对于玩家基础速度的倍率 `speed_scale`。

它不保存实际世界速度，也不保存该段开始时的实际位置。

**Runtime Segment** 是 Compiler 根据 Authored Segment 编译后的运动段，可能包含：

```gdscript
{
    "start_time": 4.2,
    "end_time": 5.2,
    "start_displacement": 25.0,
    "velocity": -12.0,
    "speed_scale": -1.0
}
```

其中时间已经应用 `chart_offset`，`velocity` 已结合玩家的 `base_note_speed`，`start_displacement` 也已经由 Hit Time、Anchor、Teleport 和轨道长度共同计算完成。

因此：

> Authored Segment 表达“这一段应该怎样移动”；Runtime Segment 表达“这一段实际上从哪里、在什么运行时间、以多快速度移动”。

### 1.4 位置与速度相关术语

`base_note_speed` 是玩家选择的基础音符速度。当前约定中，1 speed 表示每秒移动 1 个 Godot world unit。

`speed_scale` 是 Authored Segment 对基础速度的倍率：

```text
velocity = base_note_speed × speed_scale
```

`travel_displacement` 是从 Spawn Point 到 Judgment Point 的有向轨道长度，由场景中该 lane 的生成点和判定点决定。

- **Spawn Point（生成点）**：音符正常进入可见轨道的位置，对应运行时 `displacement = 0.0`。
- **Judgment Point / Judgment Surface（判定点 / 判定面）**：音符在 Hit Time 接受判定的位置，对应 `displacement = travel_displacement`。
- `displacement`：音符相对于 Spawn Point 的有向位移。
- `progress`：把 displacement 除以 travel displacement 得到的运行时比例：

```text
progress = displacement / travel_displacement
```

`progress = 0.0` 表示 Spawn Point，`progress = 1.0` 表示 Judgment Point。当前正式谱面不允许用 authored `progress` 固定 Anchor；progress 只作为运行时计算结果存在。

`spawn_time` 是音符在运行时应被实例化的时间，由系统根据玩家速度、轨道长度和完整运动轨迹计算，谱师不应手写。

### 1.5 Anchor、Teleport 与编译

**Anchor（位置约束点）**声明音符在某个时间应满足怎样的 `base_speed_seconds` 位置关系。Anchor 是验证条件，不是移动命令。

**Teleport（瞬移事件）**声明音符在 Segment 边界上发生一次瞬时位置变化。Teleport 是明确的位移断层，不占用持续时间。

**Compiler（编译器）**把 Authored Motion Plan 转换为 Runtime Motion Plan；**Validator（验证器）**检查输入与编译结果是否合法；**Controller（控制器）**向 `ChartPlayer` 和 `MovingNote` 提供统一接口，并负责运行时位置求值。

`base_speed_seconds` 是相对于 Judgment Point、并随玩家基础速度缩放的位置单位：

```text
resolved_displacement
= travel_displacement
+ base_note_speed × base_speed_seconds
```

因此：

- `base_speed_seconds = 0.0`：位于 Judgment Point；
- 负数：位于 Judgment Point 后方、朝隧道深处；
- 正数：位于 Judgment Point 前方、即越过判定面后的方向。

谱师只负责写：

- Note Event 的 `lane`、`chart_time` 与 `note_type`；
- Authored Segment 的时间范围与 `speed_scale`；
- Anchor 的 `time` 与 `base_speed_seconds`；
- Teleport 的 `time` 与 `delta_base_speed_seconds`。

谱师不应手写：

- `hit_time`；
- `spawn_time`；
- `travel_displacement`；
- `start_displacement`；
- `velocity`；
- `resolved_displacement`；
- `resolved_progress`；
- authored `progress`。

这些字段由系统在加载、编译或运行时计算。

---

## 2. 单个 Note Event 的基本格式

普通音符可以不提供 `motion_plan`。此时 Note Event 只描述轨道、谱面判定时间与音符类型：

```gdscript
{
    "lane": 0,
    "chart_time": 3.0,
    "note_type": "tap"
}
```

没有 `motion_plan` 时，系统先根据 `chart_time + chart_offset` 得到 `hit_time`，再生成默认匀速 Runtime Motion Plan：

```text
实际速度 = base_note_speed
spawn_time = hit_time - travel_displacement / base_note_speed
```

自定义运动音符的完整推荐格式为：

```gdscript
{
    "lane": 5,
    "chart_time": 9.0,
    "note_type": "tap",
    "motion_plan": {
        "anchors": [
            {
                "time": 4.0,
                "base_speed_seconds": 0.0
            }
        ],
        "teleports": [
            {
                "time": 5.0,
                "delta_base_speed_seconds": -0.5
            }
        ],
        "segments": [
            {
                "start_time": 4.0,
                "end_time": 5.0,
                "speed_scale": -1.0
            },
            {
                "start_time": 5.0,
                "end_time": 9.0,
                "speed_scale": 0.375
            }
        ]
    }
}
```

`segments` 是必需字段，且至少包含一个 Segment。`anchors` 和 `teleports` 在输入阶段可以省略，Compiler 会补成空数组；为了提高可读性和方便未来外部谱面格式统一，推荐始终明确写出：

```gdscript
"anchors": [],
"teleports": []
```

空的 `motion_plan` 不合法，因为其中没有 Segment。

---

## 3. 通用数值要求

所有时间、速度倍率和 `base_speed_seconds` 相关字段必须是有限的 `int` 或 `float`。

合法：

```gdscript
"time": 5.0
"speed_scale": -0.5
```

不合法：

```gdscript
"time": "5.0"      # String
"speed_scale": NAN
"speed_scale": INF
```

当前系统不接受数字字符串，也不接受 `NAN`、`INF` 或 `-INF`。

`base_note_speed` 必须有限且大于 0。`travel_displacement` 必须有限且大于 0。Hit Time 必须有限且不能为负数。

---

## 4. Segment 规范

本节中的输入格式均指 **Authored Segment**。Compiler 会把它们转换为 Runtime Segment；谱师只编辑 Authored Segment。

### 4.1 格式

每个 Segment 必须包含：

```gdscript
{
    "start_time": float,
    "end_time": float,
    "speed_scale": float
}
```

实际运行速度为：

```text
velocity = base_note_speed × speed_scale
```

含义：

- `speed_scale > 0`：朝判定面前进；
- `speed_scale = 0`：停止；
- `speed_scale < 0`：朝隧道深处后退。

Validator 当前没有为 `speed_scale` 设置最大或最小倍率，只要求它是有限数值。设计层仍应自行限制过大的倍率。

### 4.2 时间要求

Segment 必须按照时间先后顺序排列，并满足：

1. 每段必须具有正持续时间：

```text
end_time > start_time
```

2. 相邻 Segment 必须时间连续：

```text
current.end_time == next.start_time
```

不能有间隙，也不能重叠。

3. 最后一个 Authored Segment 必须结束于该音符的 `chart_time`。编译并应用 `chart_offset` 后，对应的最后一个 Runtime Segment 必须结束于 `hit_time`。

`chart_time`、Authored Anchor 时间、Authored Teleport 时间和 Authored Segment 时间使用同一条谱面时间轴。因此，未偏移数据中的最后一个：

```text
segment.end_time == note.chart_time
```

### 4.3 Segment 边界归属

运行时采用右连续的边界规则：

```text
[start_time, end_time)
```

前一段不包含自己的 `end_time`，后一段包含自己的 `start_time`。只有最后一个 Segment 包含最终 `end_time`。

因此在公共边界的精确时间点，系统读取后一段的 `start_displacement`。Teleport 也利用这一规则产生瞬移。

---

## 5. Anchor 规范

### 5.1 格式

Authored Anchor 只能写成：

```gdscript
{
    "time": float,
    "base_speed_seconds": float
}
```

Authored Anchor 禁止包含：

```gdscript
"progress"
```

Anchor 的实际位置由系统计算：

```text
resolved_displacement
= travel_displacement
+ base_note_speed × base_speed_seconds
```

因此：

- `base_speed_seconds = 0.0`：判定面；
- `base_speed_seconds < 0.0`：判定面后方，即隧道深处；
- `base_speed_seconds > 0.0`：越过判定面后的方向。

`resolved_progress` 只在运行时计算：

```text
resolved_progress
= resolved_displacement / travel_displacement
```

它不是谱师输入字段。

### 5.2 Anchor 的作用

Anchor 是**验证约束**，不是移动命令。它不会把音符强制拉到指定位置，也不会自动制造瞬移。

系统先根据 Segment 与 Teleport 编译完整轨迹，再检查该轨迹在 Anchor 时间是否满足 Anchor 声明的位置。若不满足，Motion Plan 编译失败。

### 5.3 Anchor 时间要求

Anchor 必须：

1. 按时间严格递增排列；
2. 不得早于第一个 authored Segment；
3. 不得晚于 Hit Time；
4. 可以位于 Segment 内部，也可以位于 Segment 边界；
5. 同一时间不能有两个 Anchor。

Anchor 不要求位于 Segment 边界。

### 5.4 Hit Time Anchor

系统把运行时 `hit_time` 视为一个隐含的 Judgment Point Anchor：

```gdscript
{
    "time": hit_time,
    "base_speed_seconds": 0.0
}
```

谱师可以不写，Compiler 会自动补上。

若谱师显式写 Hit Time Anchor，则其 `base_speed_seconds` 必须为 `0.0`。

---

## 6. Teleport 规范

### 6.1 格式

每个 Teleport 必须写成：

```gdscript
{
    "time": float,
    "delta_base_speed_seconds": float
}
```

Teleport 的实际瞬移距离为：

```text
resolved_displacement_delta
= base_note_speed × delta_base_speed_seconds
```

方向含义：

- `delta_base_speed_seconds > 0`：朝判定面方向瞬移；
- `delta_base_speed_seconds < 0`：朝隧道深处瞬移；
- `delta_base_speed_seconds = 0`：非法。

Teleport 禁止包含 authored `progress`。

### 6.2 Teleport 时间要求

Teleport 必须：

1. 按时间严格递增排列；
2. 不得早于第一个 authored Segment；
3. 不得晚于 Hit Time；
4. 必须位于 authored Segment 边界；
5. 同一时间只能有一个 Teleport；
6. `delta_base_speed_seconds` 必须非零。

当前“Authored Segment 边界”指：

- 任意 Segment 的 `start_time`；
- 或最终 `hit_time`。

由于相邻 Segment 必须连续，内部边界同时也是前一段的 `end_time` 和后一段的 `start_time`。

### 6.3 在 Segment 中途瞬移

Teleport 不能直接写在一个 Segment 的内部。

错误：

```gdscript
"teleports": [
    {
        "time": 5.0,
        "delta_base_speed_seconds": 0.5
    }
],
"segments": [
    {
        "start_time": 4.0,
        "end_time": 8.0,
        "speed_scale": 1.0
    }
]
```

因为 `5.0` 不是 Segment 边界。

必须把 Segment 拆开：

```gdscript
"segments": [
    {
        "start_time": 4.0,
        "end_time": 5.0,
        "speed_scale": 1.0
    },
    {
        "start_time": 5.0,
        "end_time": 8.0,
        "speed_scale": 1.0
    }
]
```

即使瞬移前后速度倍率相同，也仍然必须拆段。

### 6.4 Teleport 不替代 Segment

Teleport 只描述某个边界发生的位置跳变。Segment 仍然必须完整覆盖从 authored start 到 Hit Time 的全部时间。

不能用 Teleport 代替一段时间，也不能因为存在 Teleport 而留下 Segment 时间间隙。

### 6.5 Teleport 的位置关系

在时间 `t`：

```text
post_teleport_displacement
= pre_teleport_displacement
+ base_note_speed × delta_base_speed_seconds
```

系统会验证相邻 Runtime Segment 的位移断层是否与声明的 Teleport 完全一致。没有声明 Teleport 时，相邻 Segment 的位置必须连续。

---

## 7. Anchor 与 Teleport 发生在同一时间

Anchor 与 Teleport 可以合法地发生在同一时间。

这里把瞬移前的位置称为 **pre-Teleport position**，把瞬移完成后的同一时间位置称为 **post-Teleport position**。

判断规则是：

> Anchor 读取 Teleport 发生后的 post-Teleport 位置。

例如：

```gdscript
"anchors": [
    {
        "time": 4.0,
        "base_speed_seconds": 0.0
    },
    {
        "time": 5.0,
        "base_speed_seconds": -1.5
    }
],
"teleports": [
    {
        "time": 5.0,
        "delta_base_speed_seconds": -0.5
    }
],
"segments": [
    {
        "start_time": 4.0,
        "end_time": 5.0,
        "speed_scale": -1.0
    },
    {
        "start_time": 5.0,
        "end_time": 9.0,
        "speed_scale": 0.375
    }
]
```

计算过程：

```text
4.0 时：Anchor = 0.0，位于判定面
4.0–5.0：-1.0 × 1 秒 = -1.0 Base-Speed-Seconds
5.0 瞬移前：-1.0
5.0 Teleport：再增加 -0.5
5.0 瞬移后：-1.5
```

因此 5.0 的 Anchor 必须写：

```gdscript
"base_speed_seconds": -1.5
```

写成 `-1.0` 会失败，因为那是瞬移前的位置。

Anchor 和 Teleport 在数组中的先后书写顺序不会改变这一规则；它们按照时间解析，Anchor 固定读取 post-Teleport 状态。

---

## 8. Hit Time Teleport

Teleport 可以发生在 Hit Time。

系统要求：

```text
最后一个 Segment 的瞬移前终点
+ Hit Time Teleport delta
= Judgment Point
```

例如最后一段在 Hit Time 前只到达判定面后方 `-0.5 Base-Speed-Seconds`，可以在 Hit Time 使用：

```gdscript
{
    "time": hit_time,
    "delta_base_speed_seconds": 0.5
}
```

把音符瞬移到判定面。

无论是否有 Hit Time Teleport，Hit Time 的最终 post-Teleport 状态必须是：

```text
base_speed_seconds = 0.0
progress = 1.0
```

若 Hit Time 同时存在 Anchor，该 Anchor 仍必须写 `0.0`。

---

## 9. 第一个 Segment 与实际 Spawn Time

第一个 Authored Segment 的 `start_time` 不一定等于最终 Runtime Motion Plan 的 `spawn_time`。

Compiler 会从 Hit Time 反向计算完整数学轨迹，再决定音符第一次进入可见隧道的时间。

可能出现三种情况：

### 9.1 第一个 authored Segment 开始时，音符已经在可见区域内

系统会在其前面自动补一段：

```text
speed_scale = 1.0
```

的默认前进运动，并反推出更早的 `spawn_time`。

### 9.2 完整轨迹开始于 Spawn Point 后方

系统会找到音符第一次连续穿过 Spawn Point的时间，并从那里生成。

### 9.3 Teleport 从 Spawn Point 后方跳入可见隧道

系统允许把该 Teleport 时间作为实际 `spawn_time`，音符生成后直接位于瞬移后的可见位置。

但是，音符不能第一次在精确 Hit Time 才进入可见区域。若完整轨迹在 Hit Time 前从未进入可见隧道，编译失败。

Runtime Plan 的第一段通常从 displacement `0.0` 开始。若第一段以非零 displacement 开始，则必须存在同一 Spawn Time 的 Teleport，并且该 Teleport 必须从 Spawn Point 或 Spawn Point 后方进入可见隧道。

---

## 10. 允许离开标准轨道范围

当前 Motion Validator 不会把运动限制在：

```text
0.0 <= progress <= 1.0
```

因此以下状态在数学上可以是合法的：

- `progress < 0.0`：音符位于 Spawn Point 后方；
- `progress > 1.0`：音符越过判定面；
- 已生成的音符再次退回 Spawn Point 后方；
- 音符提前越过判定面，之后再返回 Hit Time 判定。

Anchor 的 `base_speed_seconds` 也没有范围限制。

这属于当前运动系统允许的表现空间。视觉场景、剔除逻辑和谱面设计规则是否允许这些效果，需要在更高层另行限制。

---

## 11. 停止、后退和组合运动

停止使用：

```gdscript
"speed_scale": 0.0
```

后退使用负值：

```gdscript
"speed_scale": -0.5
```

Teleport、停止和反向可以组合，但必须保持：

1. Segment 时间连续；
2. Teleport 只在边界；
3. Anchor 与 post-Teleport 实际位置一致；
4. 最终在 Hit Time 到达判定面。

合法组合示例：

```gdscript
"motion_plan": {
    "anchors": [
        {
            "time": 4.0,
            "base_speed_seconds": -2.0
        },
        {
            "time": 6.0,
            "base_speed_seconds": -0.5
        },
        {
            "time": 7.0,
            "base_speed_seconds": -1.0
        },
        {
            "time": 8.0,
            "base_speed_seconds": -1.0
        }
    ],
    "teleports": [
        {
            "time": 6.0,
            "delta_base_speed_seconds": 0.5
        }
    ],
    "segments": [
        {
            "start_time": 4.0,
            "end_time": 6.0,
            "speed_scale": 0.5
        },
        {
            "start_time": 6.0,
            "end_time": 7.0,
            "speed_scale": -0.5
        },
        {
            "start_time": 7.0,
            "end_time": 8.0,
            "speed_scale": 0.0
        },
        {
            "start_time": 8.0,
            "end_time": 10.0,
            "speed_scale": 0.5
        }
    ]
}
```

这里各时间点的数值仍需满足完整积分关系；Anchor 不是用来修正错误运动的。

---

## 12. Chart Offset

`chart_offset` 是 ChartPlayer 层使用的统一谱面偏移；传入 Motion Compiler 时对应参数通常称为 `time_offset`。Compiler 会对 Authored Motion Plan 的以下时间统一加上该偏移：

- Anchor `time`；
- Teleport `time`；
- Segment `start_time`；
- Segment `end_time`。

原始 Dictionary 会先被深拷贝，不会被直接修改。

正常 ChartPlayer 流程先用 `chart_time + chart_offset` 生成 `hit_time`，再让 Compiler 同步平移 Motion Plan 中的所有 authored 时间。调用方必须保证传入的 `hit_time` 与应用 Offset 后的最终 Runtime Segment `end_time` 位于同一时间轴。谱师不应手动把 Offset 重复加入任何字段。

---

## 13. 运行时边界行为

### 13.1 Spawn Time 之前

```text
displacement = 0.0
```

### 13.2 Segment 边界

精确边界使用后一段的位置，因此 Teleport 在该时间已经完成。

### 13.3 Hit Time 及以后

当前 Stage 2 的临时行为是：

```text
displacement
= travel_displacement
+ base_note_speed × (current_time - hit_time)
```

即音符在 Hit Time 之后统一以 `+1.0 × base_note_speed` 继续前进。它不会延续最后一个 Segment 的 `speed_scale`。

这是临时的 post-hit 规则，之后实现“判定面后的独立运动”时可能调整。

---

## 14. 浮点容差

系统使用近似时间比较处理 Segment 边界和事件重合，并使用：

```text
POSITION_EPSILON = 0.001
```

验证位移关系。

谱面不应依赖极小浮点差异来制造不同事件顺序。建议使用清晰、可复算的时间和倍率，例如：

```text
0.25
0.5
0.75
1.0
```

而不是依赖大量无法准确复核的小数。

---

## 15. 未定义字段

Validator 通常不会拒绝所有未知字段，但未知字段不属于当前正式格式，不保证会被保留或产生任何效果。

以下做法不推荐：

```gdscript
{
    "start_time": 4.0,
    "end_time": 5.0,
    "speed_scale": 1.0,
    "custom_value": 123
}
```

Anchor 和 Teleport 中的 authored `progress` 会被明确拒绝。

---

## 16. 常见非法写法

### 16.1 没有 Segment

```gdscript
"motion_plan": {
    "anchors": [],
    "teleports": [],
    "segments": []
}
```

非法：自定义 Motion Plan 至少需要一个 Segment。

### 16.2 Segment 有间隙

```text
Segment A: 4.0–5.0
Segment B: 5.5–8.0
```

非法：5.0–5.5 没有运动定义。

### 16.3 Segment 重叠

```text
Segment A: 4.0–6.0
Segment B: 5.0–8.0
```

非法。

### 16.4 最后一段未结束于 Hit Time

```text
chart_time = 9.0
last_segment.end_time = 8.5
```

非法。

### 16.5 Anchor 使用 progress

```gdscript
{
    "time": 5.0,
    "progress": 0.5
}
```

非法。

### 16.6 Anchor 与运动结果不符

Segment 在 5.0 的 post-Teleport 位置为 `-1.5`，但 Anchor 写 `-1.0`。

非法。Anchor 不会让音符瞬移到 `-1.0`。

### 16.7 Teleport 在 Segment 内部

Teleport 时间不是 Segment start 或 Hit Time。

非法。必须先拆分 Segment。

### 16.8 零距离 Teleport

```gdscript
"delta_base_speed_seconds": 0.0
```

非法。

### 16.9 未声明 Teleport 的位移断层

Runtime 相邻 Segment 的位置不连续，但该边界没有 Teleport。

非法。

### 16.10 首次可见发生在 Hit Time

非法。玩家必须在 Hit Time 前看到音符进入可见区域。

---

## 17. 谱面制作检查清单

在提交一条自定义运动音符前，确认：

- [ ] Note Event 包含合法的 `lane`、`chart_time` 与 `note_type`，且 authored event 没有手写 `hit_time`；
- [ ] `motion_plan.segments` 存在且非空；
- [ ] 所有数值为有限的 int 或 float；
- [ ] Segment 按时间排序；
- [ ] 每个 Segment 的 `end_time > start_time`；
- [ ] 相邻 Segment 时间完全连续；
- [ ] 最后一个 Authored Segment 结束于 `chart_time`，编译后的 Runtime Segment 结束于 `hit_time`；
- [ ] `speed_scale` 的正负方向符合预期；
- [ ] Anchor 只使用 `time + base_speed_seconds`；
- [ ] Anchor 按时间严格递增；
- [ ] Hit Time Anchor 若显式存在，值为 `0.0`；
- [ ] Teleport 只使用 `time + delta_base_speed_seconds`；
- [ ] Teleport delta 非零；
- [ ] Teleport 按时间严格递增；
- [ ] 每个 Teleport 都位于 Segment 边界或 Hit Time；
- [ ] Segment 中途 Teleport 已通过拆段形成边界；
- [ ] Anchor 与 Teleport 同时发生时，Anchor 写的是瞬移后位置；
- [ ] 最终运动与 Hit Time Teleport 合计后抵达判定面；
- [ ] 音符在 Hit Time 前进入可见隧道；
- [ ] 没有手写 progress、spawn_time、velocity 或 start_displacement；
- [ ] 使用不同 `base_note_speed` 编译测试后仍符合设计意图。

---

## 18. 一句话规则

> Authored Segment 定义一段谱面时间内怎样移动；Teleport 定义 Authored Segment 边界上的瞬时位置变化；Anchor 验证某个时间的 post-Teleport 位置；系统将这些数据编译为 Runtime Segment，并要求最终在 `hit_time` 的 post-Teleport 状态位于判定面。
