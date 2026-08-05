# 《Launchpader》Hold Note 谱面格式、运行规则与合法性规范

**文档状态：** 第一版设计准则，供 Hold Note 研发与谱面格式实现使用。当前规则尚未全部写入游戏代码。  
**依赖规范：** 《Launchpader》Motion Plan 谱面格式与合法性规范。Head 与 Tail 的 Segment、Anchor、Teleport、Chart Offset、数值合法性和边界归属，除本文另有说明外，均沿用该规范。  
**文档范围：** 本文定义单轨 Hold Note 的数据结构、共同生命周期、Head/Tail 运动关系、Body 渲染、起始判定、持续按住要求、松手容错、结束和失败播放。得分权重、连击增减、演出资产绑定等不在本文范围内。

---

## 1. 基本概念与术语

### 1.1 Hold Note 的组成

一颗 **Hold Note（长按音符）**是一个统一的音符实例，由以下三个部分组成：

- **Hold Head（头）**：负责接近判定面，并接受长按音符的起始按下判定。
- **Hold Tail（尾）**：负责表现长按持续长度，并在 Hold End Time 抵达判定面。
- **Hold Body（身躯）**：实时连接 Head 与 Tail 的渲染几何体，也可称为 Hold 柱体或 Hold 墙面。

Head 与 Tail 分别拥有自己的 Motion Plan。Body 没有 Motion Plan，不保存独立速度或位移，只根据当前 Head 与 Tail 的位置实时生成。

Hold Note 不是三个分别生成和销毁的音符。Head、Tail 与 Body 共享同一个 Hold Note 实例、同一个生成时间和同一个消失时间。

### 1.2 Head Chart Time、Hit Time、End Chart Time 与 End Time

`chart_time` 是谱师填写的 Head 原始判定时间。它与 Tap Note 的 `chart_time` 含义相同。

`hit_time` 是应用 `chart_offset` 后的 Head 运行时判定时间：

```text
hit_time = chart_time + chart_offset
```

`end_chart_time` 是谱师填写的 Hold 原始结束时间，表示 Tail 应在谱面时间轴上的哪个时刻抵达判定面。

`end_time` 是应用 `chart_offset` 后的运行时结束时间：

```text
end_time = end_chart_time + chart_offset
```

必须满足：

```text
end_chart_time > chart_time
end_time > hit_time
```

### 1.3 Hold Spawn Time 与 Hold Despawn Time

`hold_spawn_time` 是整个 Hold Note 实例的运行时生成时间。它由系统计算，谱师不应手写。

当前规则中：

> `hold_spawn_time` 由 Head 第一次进入可见轨道的时间决定。

在 `hold_spawn_time`：

- Head、Tail 和 Body 所属的 Hold Note 实例同时生成；
- Head 与 Tail 的 Runtime Motion Plan 在同一帧启用，并从同一个 Gameplay Time 开始求值；
- Tail 即使仍处于 `progress < 0.0`，也已经在数学上存在；
- Tail 位于负 progress 的部分不渲染，但其真实 displacement 仍必须可以被计算。

共同启用不要求 Head 与 Tail 的首个 Authored Segment 具有相同的 `start_time`。如果 `hold_spawn_time` 早于某一端的首个 Authored Segment，该端使用默认 `speed_scale = 1.0` 的前置延伸轨迹求值，直到进入首个 Authored Segment。

`hold_despawn_time` 固定等于 `end_time`。Tail 在 `end_time` 抵达判定面后，Head、Tail 和 Body 一同消失。

Head 不会在自己的 `hit_time` 单独消失。

### 1.4 持续按住与 Sustain Tick 的当前范围

当前第一版不使用 **Sustain Tick（持续判定点）**。系统不生成周期性判定时间、不逐 Tick 判定，也不要求谱师提供 `tick_interval`。

移除 Sustain Tick 不代表 Hold 可以只按一次。Head 成功启动后，玩家必须持续按住对应判定格（lane），直到发生以下任一情况：

1. 到达 `end_time`，Hold 正常完成并消失；
2. 玩家在允许的提前松手窗口内第一次松开，Hold 提前自然完成，视觉继续播放到 `end_time`；
3. 玩家在允许窗口外松开且超过设备断触容错，Hold 失败并进入 Failed Playback。

因此，当前版本只维护 Hold 的连续输入状态与最终成功或失败结果，不设置持续阶段的周期性判定点、独立判定等级或逐 Tick 得分。

---

## 2. Hold Note Event 基本格式

### 2.1 默认运动 Hold Note

```gdscript
{
	"lane": 5,
	"chart_time": 4.0,
	"end_chart_time": 7.0,
	"note_type": "hold"
}
```

字段含义：

- `lane`：Head、Tail 与 Body 共同所属的轨道。
- `chart_time`：Head 的 authored 判定时间。
- `end_chart_time`：Tail 的 authored 结束时间。
- `note_type`：固定为 `"hold"`。

未提供自定义 Motion Plan 时：

- Head 按 `speed_scale = 1.0` 的默认运动，在 `hit_time` 抵达判定面；
- Tail 按 `speed_scale = 1.0` 的默认运动，在 `end_time` 抵达判定面；
- Head 与 Tail 在 Head 判定前保持恒定距离；
- Head 判定前的完整数学距离为 `base_note_speed × (end_time - hit_time)`；
- 该距离随玩家 `base_note_speed` 成比例变化，因此高速度设置下 Hold 看起来更长，低速度设置下看起来更短。

### 2.2 自定义运动 Hold Note

推荐格式：

```gdscript
{
	"lane": 5,
	"chart_time": 5.0,
	"end_chart_time": 8.0,
	"note_type": "hold",

	"head_motion_plan": {
		"anchors": [],
		"teleports": [],
		"segments": [
			{
				"start_time": 2.0,
				"end_time": 5.0,
				"speed_scale": 1.0
			}
		]
	},

	"tail_motion_plan": {
		"anchors": [],
		"teleports": [],
		"segments": [
			{
				"start_time": 2.0,
				"end_time": 4.0,
				"speed_scale": 1.0
			},
			{
				"start_time": 4.0,
				"end_time": 5.0,
				"speed_scale": 0.0
			},
			{
				"start_time": 5.0,
				"end_time": 6.0,
				"speed_scale": 1.0
			},
			{
				"start_time": 6.0,
				"end_time": 7.0,
				"speed_scale": 0.0
			},
			{
				"start_time": 7.0,
				"end_time": 8.0,
				"speed_scale": 2.0
			}
		]
	}
}
```

在这个示例中：

- Head 正常前进并在 5.0 抵达判定面；
- Tail 在 Head 抵达前停顿一次；
- Head 抵达后，Tail 继续前进、再次停顿，最后加速抵达判定面；
- Body 长度会根据两端实时位置自动改变。

`head_motion_plan` 与 `tail_motion_plan` 均可省略。省略的一方使用默认 `speed_scale = 1.0` 运动。

### 2.3 谱师可以填写与不应填写的字段

谱师可以填写：

- `lane`；
- `chart_time`；
- `end_chart_time`；
- `note_type`；
- Head Authored Motion Plan；
- Tail Authored Motion Plan。

谱师不应手写：

- `hit_time`；
- `end_time`；
- `hold_spawn_time`；
- `hold_despawn_time`；
- Head 或 Tail 的 Runtime Segment；
- Head 或 Tail 的 `start_displacement`、`velocity`、`resolved_displacement` 或 `resolved_progress`；
- Body 的长度、位置、速度或 Motion Plan；
- 独立的 `initial_hold_length`；
- `tick_interval`、`tick_times` 或其他 Sustain Tick 字段。

---

## 3. Hold Note 的统一生命周期

### 3.1 单一实例原则

Head、Tail 与 Body 必须作为同一 Hold Note 实例的一部分生成和销毁。

系统不能：

- 等 Tail 到达自己的普通 Motion Plan `spawn_time` 后再单独生成 Tail；
- 在 Head 获得判定后删除 Head；
- 让 Head、Tail 与 Body 使用互不关联的生命周期。

### 3.2 共同生成时间

系统先编译 Head Motion Plan，并根据 Head 第一次进入可见轨道的时间得到：

```text
hold_spawn_time
```

整个 Hold Note 在该时间实例化。

Tail 必须能够从 `hold_spawn_time` 开始返回真实 displacement，即使该 displacement 为负数。

现有 Tap Note 运动求值在普通 `spawn_time` 之前可能把 displacement 固定为 `0.0`。该行为不能直接用于 Hold Tail，否则 Tail 会错误地停在 Spawn Point。Hold Tail 的求值必须允许：

```text
tail_displacement < 0.0
```

直到其实际进入可见范围。

Head 与 Tail 的 Runtime Motion Plan 必须在生成的同一帧启用，并使用相同的当前 Gameplay Time 求值。共同生成不应把两端强制放在同一个位置，也不应改写两份 Authored Motion Plan 的时间边界。

生成帧的位置和初始完整数学长度按以下方式计算：

```text
head_spawn_displacement
= evaluate(head_runtime_motion_plan, hold_spawn_time)

tail_spawn_displacement
= evaluate(tail_runtime_motion_plan, hold_spawn_time)

initial_hold_length
= head_spawn_displacement - tail_spawn_displacement
```

通常，在没有提前生成、停止、后退或 Teleport 的默认情形下，Head 会位于 Spawn Point，而 Tail 会位于 Spawn Point 后方的负 displacement；但这只是常见结果，不是硬编码要求。

若 `hold_spawn_time` 早于某一端的首个 Authored Segment，该端必须以默认 `speed_scale = 1.0` 向更早时间连续延伸数学轨迹。系统不得把该端的位置夹到 `displacement = 0.0`。

谱面不保存独立的 `initial_hold_length`。初始长度以及之后每一时刻的长度都由两端在同一 Gameplay Time 的实时位置差得到。

### 3.3 共同消失时间

整个 Hold Note 只在 `end_time` 消失。

在以下状态中，Tail 与 Body 都仍需播放到 `end_time`：

- Hold 正常持续中；
- Head 获得 Bad；
- Head Miss；
- 玩家持续阶段提前松手并导致 Hold 失败；
- 玩家已在允许的提前松手窗口内自然完成 Hold。

正常完成或提前自然完成只改变判定状态，不提前改变 Tail 原定运动和统一消失时间。

---

## 4. Head Motion Plan 规范

### 4.1 与 Tap Note 相同的接近运动

在 Head 尚未获得判定且当前时间早于 `hit_time` 时，Head 按自己的 Motion Plan 求值。

Head 可以使用：

- 正向运动；
- 减速或加速；
- `speed_scale = 0.0` 停止；
- 负 `speed_scale` 后退；
- 合法的 Teleport；
- 合法的 Anchor。

所有 Segment、Anchor 与 Teleport 规则沿用 Motion Plan 规范。

### 4.2 Head Motion Plan 的结束要求

Head 最后一个 Authored Segment 必须满足：

```text
last_head_segment.end_time == chart_time
```

应用 `chart_offset` 后：

```text
last_runtime_head_segment.end_time == hit_time
```

若 Head 在 `hit_time` 存在 Teleport，则 Head 在该时间的最终 **post-Teleport** 位置必须是 Judgment Point。

Teleport 可以不存在，因此不要求“最后一个 Teleport 时间必须等于 `hit_time`”。

### 4.3 Hit Time 后不得继续 authored movement

Head 不允许存在任何晚于 `chart_time` 的 authored Segment 或 Teleport。

Head 抵达 `hit_time` 后的行为由 Hold 状态机管理，而不是由 post-hit Motion Plan 管理。

### 4.4 Head 成功判定后的系统位置修正

所有被系统视为成功启动 Hold 的 Head 判定等级，都会使 Head 立即位于准确的 Judgment Point。

- 若玩家提前成功按下，Head 从当前运动位置立即修正到 Judgment Point；
- 若玩家在 `hit_time` 或之后成功按下，Head 已经停在 Judgment Point；
- 该位置修正是判定系统行为，不是 authored Teleport；
- 修正后 Head 不再执行任何 Motion Segment，也不能再次获得 Head 判定。

### 4.5 Hit Time 后尚未判定

若 Head 已到达 `hit_time`，但玩家尚未输入：

- Head 固定在 Judgment Point；
- Head 不继续向 `progress > 1.0` 移动；
- Head 等待玩家在剩余晚判窗口内输入；
- 成功输入后进入 Active Hold；
- Bad 输入后进入 Failed Playback；
- 晚判窗口结束仍未输入时，Head Miss，并进入 Failed Playback。

---

## 5. Tail Motion Plan 规范

### 5.1 Tail 的最终时间

Tail 最后一个 Authored Segment 必须满足：

```text
last_tail_segment.end_time == end_chart_time
```

应用 `chart_offset` 后：

```text
last_runtime_tail_segment.end_time == end_time
```

Tail 在 `end_time` 的最终 post-Teleport 位置必须是 Judgment Point。

### 5.2 Head 判定后 Tail 继续运动

无论 Head 的判定结果如何，Tail 都继续按照自己的 Runtime Motion Plan 运动到 `end_time`。

Tail 可以在持续阶段使用：

- 正向运动；
- 停止；
- 后退；
- 变速；
- Teleport；
- Anchor。

Head 成功、Bad、Miss 或持续阶段失败，都不会改写 Tail 的 authored 运动计划。

### 5.3 Tail 可以提前到达判定面

Tail 允许在 `end_time` 前抵达或触碰 Judgment Point，也允许之后后退并再次展开 Body，只要不违反 Head/Tail 顺序规则。

但这种行为非常容易让玩家误以为 Hold 已经结束，因此：

> 若 Tail 在任意 `t < end_time` 的时刻满足 `tail_progress >= 1.0`，Compiler 或 Validator 应产生 Warning。

该情况是合法谱面，不是编译错误。

### 5.4 Tail 不因提前抵达而完成 Hold

Tail 是否提前触碰 Judgment Point，不会改变 Hold 的正式结束时间。

除玩家在允许的提前松手窗口内松手外，Hold 仍以 `end_time` 作为自然完成时刻。

---

## 6. Head 与 Tail 的位置顺序

### 6.1 核心约束

在整个 Hold 生命周期中必须始终满足：

```text
head_displacement(t) >= tail_displacement(t)
```

等价地，在两端使用相同 `travel_displacement` 时：

```text
head_progress(t) >= tail_progress(t)
```

Head 与 Tail 允许重叠：

```text
head_displacement(t) == tail_displacement(t)
```

但 Tail 不得移动到 Head 前方。

### 6.2 检查范围

顺序合法性不能只检查 authored Segment 的起点和终点。Compiler 或 Validator 必须检查：

- 每个连续运动区间内部；
- Head 或 Tail 的 Teleport 前；
- Head 或 Tail 的 Teleport 后；
- Head 与 Tail 在不同时间发生 Teleport 的边界；
- `hit_time` 后 Head 固定于 Judgment Point期间；
- Failed Playback 期间；
- Tail 在 `end_time` 抵达 Judgment Point之前的全部时刻。

若两端在任意时刻交叉，Hold Note 非法。

### 6.3 Head 判定后的顺序

Head 在成功、Bad 或 Miss 后固定于：

```text
head_progress = 1.0
```

因此在其后的生命周期中，Tail 不能超过 Judgment Point：

```text
tail_progress <= 1.0
```

Tail 可以提前与 Head 在 `progress = 1.0` 重叠，随后后退，再于 `end_time` 返回。

如果玩家可以在早判窗口内成功启动 Hold，并使 Head 立即修正到 Judgment Point，则顺序检查必须从最早可成功输入的时刻开始，使用修正后的 Head 位置检查 Tail。Validator 不能只检查两条 authored 轨迹在该时刻是否交叉。

---

## 7. Hold Body 渲染规则

### 7.1 Body 没有 Motion Plan

Body 不具有：

- Segment；
- Anchor；
- Teleport；
- 独立 displacement；
- 独立 speed；
- 独立 spawn 或 despawn。

Body 的几何长度和位置每帧根据 Head 与 Tail 当前 displacement 计算。

### 7.2 可见范围

可见轨道的下边界包含 `progress = 0.0`：

```text
progress >= 0.0
```

需要裁掉的只有负 progress 部分。

- `progress = 0.0`：可见；
- `progress = 1.0`：可见；
- `progress < 0.0`：不渲染；
- `progress > 1.0`：不因本规则自动隐藏，保留给特殊运动与演出效果使用。

Body 的可见部分可表示为：

```text
Head 与 Tail 之间的区间
与 [progress >= 0.0] 的交集
```

例如：

```text
head_progress = 0.4
tail_progress = -0.5
```

则只渲染：

```text
progress 0.0 到 0.4
```

### 7.3 Body 长度变化

Body 长度允许随时间变化，包括：

- 逐渐伸长；
- 逐渐缩短；
- Head 与 Tail 重叠时缩短为零；
- 重叠后重新展开；
- 因 Tail 的 Teleport 瞬间改变长度。

Body 的变化只反映两端实时位置，不反向影响 Head 或 Tail 的运动。

在 Head 尚未被固定到判定面时：

```text
body_length(t)
= head_displacement(t) - tail_displacement(t)
```

在 Head 成功、Bad、Miss 或到达 `hit_time` 后被固定到 Judgment Point 时：

```text
body_length(t)
= judgment_displacement - tail_displacement(t)
```

上述结果始终必须大于或等于零。

---

## 8. Head 起始判定

### 8.1 成功启动 Hold

玩家必须在 Head 的有效判定窗口内按下对应 lane。

除 Bad 和 Miss 外，所有当前系统认定为成功的 Head 判定等级都会：

1. 记录一次 Head 判定；
2. 把 Head 修正到 Judgment Point；
3. 锁定 Head，使其不能再次判定；
4. 使 Hold 进入 Active Hold 状态；
5. 要求玩家从此持续按住对应 lane。

### 8.2 Bad

若 Head 获得 Bad：

- 整颗 Hold 进入 Failed Playback；
- Head 修正到 Judgment Point；
- Head、Tail 与 Body 变得更加透明；
- 整颗 Hold 不再能够重新判定；
- Tail 和 Body 继续播放到 `end_time`；
- 持续输入状态不再具有成功资格。

### 8.3 Miss

若 Head 在最晚判定期限前未被成功判定：

- Head 记为 Miss；
- 整颗 Hold 进入 Failed Playback；
- Head 固定在 Judgment Point；
- Head、Tail 与 Body 变得更加透明；
- 整颗 Hold 不再能够重新判定；
- Tail 和 Body 继续播放到 `end_time`。

---

## 9. 持续按住规则（无 Sustain Tick）

### 9.1 不生成周期性判定点

当前版本的 Compiler 与 Runtime 均不生成 Sustain Tick。谱面不包含 `tick_interval`，运行时不包含 `tick_times`，也不设置逐 Tick 的判定、分数、连击或演出反馈。

### 9.2 持续输入区间

Head 成功启动 Hold 后，持续输入区间从实际成功按下时刻开始，直到：

- `end_time`；或
- 玩家在 `[end_time - ACCURATE_WINDOW, end_time]` 内第一次松手。

在此之前，玩家必须保持对应判定格（lane）处于按下状态。提前松手且未在 Release Grace Window 内恢复，会使整颗 Hold 失败。

### 9.3 实现边界

实现不需要单独的 Tick 列表、Tick 调度器或周期性持续判定节点。Hold 状态机只需要持续维护对应 lane 的按下、松开与恢复状态，并在状态变化及 `end_time` 到达时决定 Hold 是否完成或失败。

---

## 10. 持续按住与设备断触容错

### 10.1 持续按住要求

Hold 成功启动后，系统需要连续检查对应 lane 是否仍被玩家按住。

该要求与 Sustain Tick 无关。玩家不能在持续阶段长时间松开后重新按下以继续 Hold。

### 10.2 Release Grace Window

为降低触摸设备极短断触导致误判的概率，系统提供极小的松手容错：

```text
RELEASE_GRACE_WINDOW = 0.01 seconds
```

该数值是一次触摸中断允许持续的最大时长，不是围绕某个判定时刻的正负时间窗。

规则如下：

- 触摸中断持续时间 `<= 0.01` 秒，并在窗口内恢复：视为持续按住；
- 触摸中断超过 `0.01` 秒：Hold 失败；
- Hold 一旦因此失败，重新按下不能恢复判定资格。

该窗口应作为系统常量，而不是谱师可以调整的谱面字段。

### 10.3 Pending Release

检测到不在自然结束窗口内的松手时，Hold 进入短暂的 Pending Release 状态。

- 若在 Grace Window 内恢复触摸，返回 Active Hold；
- 若未恢复，进入 Failed Playback；
- Pending 期间 Hold 尚未被判定为完成或失败；窗口结束后再根据是否恢复触摸确定状态。

---

## 11. 提前松手与自然完成

### 11.1 允许提前松手的区间

玩家不需要在 `end_time` 精确松手。

若玩家第一次松手发生在：

```text
end_time - ACCURATE_WINDOW <= release_time <= end_time
```

则 Hold 自然完成，不进入 Failed Playback。

当前：

```text
ACCURATE_WINDOW = 0.07 seconds
```

### 11.2 自然完成后的播放

玩家在允许窗口内提前松手后：

- Hold 判定状态视为自然完成；
- 不再要求玩家重新按住；
- Tail 继续执行原定 Motion Plan；
- Head 保持在 Judgment Point；
- Body 正常渲染；
- 整个实例仍在 `end_time` 一同消失。

### 11.3 Grace Window 与结束窗口的优先级

是否属于自然完成，应以**第一次松手发生的时间**判断。

若第一次松手早于：

```text
end_time - ACCURATE_WINDOW
```

则该次松手不能因为 0.01 秒 Grace Window 的结束时刻进入了 Accurate Window 而被视为自然完成。

换言之：

- 松手起点在结束窗口内：自然完成；
- 松手起点在结束窗口外：进入 Grace 检查，超时则失败。

该规则防止两个窗口交叠产生额外的可利用判定范围。

---

## 12. 持续阶段失败与 Failed Playback

### 12.1 提前松手失败

Hold 已成功启动后，若玩家在允许的自然结束窗口之前松手，并且未在 Release Grace Window 内恢复：

- Hold 进入 Failed Playback；
- 整颗 Hold 使用 Miss 判定样式；
- Head、Tail 与 Body 变得更加透明；
- Head 保持在 Judgment Point；
- Tail 与 Body 继续播放到 `end_time`；
- 整颗 Hold 不可重新判定；
- 玩家再次按下不能恢复该 Hold。

### 12.2 Failed Playback 的统一入口

以下情况均进入同一种 Failed Playback 状态：

- Head Bad；
- Head Miss；
- 持续阶段松手超出 Grace Window；
- 未来其他被定义为整颗 Hold 失败的条件。

### 12.3 本文不定义的得分细节

本文只定义 Hold 的运动、状态与可判定资格，不决定：

- Head 已获得的成功分数是否在后续失败时保留；
- 整颗 Hold 的最终成绩如何聚合；
- Failed Playback 是否立刻断连击，或由哪个具体事件断连击。

这些内容应由独立的评分与连击规范定义。

---

## 13. 正常完成

Hold 在以下任一条件下进入 Completed 状态：

1. 玩家持续按住到 `end_time`；
2. 玩家在 `[end_time - ACCURATE_WINDOW, end_time]` 内松手。

正常完成时：

- 不要求松手动作获得独立时间等级；
- Tail 仍必须在 `end_time` 的最终 post-Teleport 状态抵达 Judgment Point；
- Head、Tail 与 Body 在 `end_time` 一同消失；
- 玩家可以在 `end_time` 后继续按住该 lane，不影响该 Hold 的完成结果。

---

## 14. Chart Offset

Compiler 应统一对以下 authored 时间应用 `chart_offset`：

- `chart_time`；
- `end_chart_time`；
- Head Anchor 时间；
- Head Teleport 时间；
- Head Segment 的开始与结束时间；
- Tail Anchor 时间；
- Tail Teleport 时间；
- Tail Segment 的开始与结束时间。

谱师不应把 `chart_offset` 手动重复加入任何 Hold 字段。

---

## 15. Runtime 状态建议

研发实现可以使用等价的状态结构：

```text
APPROACHING
	Head 与 Tail 按 Motion Plan 运动，等待 Head 判定窗口。

AWAITING_HEAD_INPUT
	Head 已到 Hit Time 并固定在 Judgment Point，等待晚判输入。

ACTIVE_HOLD
	Head 已成功判定并固定，玩家持续按住，Tail 继续运动。

PENDING_RELEASE
	检测到结束窗口外的松手，等待 0.01 秒设备断触容错。

COMPLETED
	已持续到 End Time，或已在 Accurate Window 内提前自然完成。
	视觉仍可继续到 End Time。

FAILED_PLAYBACK
	Head Bad、Head Miss 或持续阶段失败。不可恢复，透明播放到 End Time。

DESPAWNED
	End Time 到达，整个 Hold Note 实例已销毁。
```

状态名不是谱面格式的一部分，研发可以使用不同命名，但行为应保持一致。

---

## 16. Compiler 与 Validator 责任

### 16.1 必须视为 Error 的情况

以下情况应导致 Hold Note 编译或验证失败：

- `note_type` 不是受支持的 Hold 类型；
- `end_chart_time <= chart_time`；
- Head Motion Plan 不符合通用 Motion Plan 规范；
- Tail Motion Plan 不符合通用 Motion Plan 规范；
- Head 最后一个 authored Segment 未结束于 `chart_time`；
- Tail 最后一个 authored Segment 未结束于 `end_chart_time`；
- Head 在 `hit_time` 的最终 post-Teleport 位置不是 Judgment Point；
- Tail 在 `end_time` 的最终 post-Teleport 位置不是 Judgment Point；
- Head 存在晚于 `chart_time` 的 authored movement；
- Head 与 Tail 在任意时刻发生交叉；
- Tail 无法从共同 `hold_spawn_time` 开始获得连续、有限的数学位置；
- 数值中出现 `NAN`、`INF`、字符串数字或其他通用非法值。

### 16.2 必须产生 Warning 但仍合法的情况

以下情况应保留谱面并产生 Warning：

- Tail 在 `end_time` 前抵达或越过 Judgment Point；
- Note Event 仍包含当前版本已弃用的 `tick_interval`、`tick_times` 或其他 Sustain Tick 字段；
- 特殊 Head/Tail 运动导致 Body 长时间缩短为零，但没有发生位置交叉。

Warning 应尽可能包含：

- Note Event 的索引或 ID；
- lane；
- 相关 authored 时间；
- 触发 Warning 的具体规则；
- Compiler 自动采取的处理。

### 16.3 不应由 Validator 自动修正的错误

Validator 不应通过以下方式让非法谱面变得合法：

- 自动交换 Head 与 Tail；
- 自动移动 Head/Tail Anchor；
- 自动更改 Teleport delta；
- 自动修改 `speed_scale`；
- 自动把交叉后的 Tail 限制在 Head 位置；
- 自动延长 `end_chart_time`；
- 根据旧 `tick_interval` 自动恢复或生成 Sustain Tick。

---

## 17. 常见非法或高风险写法

### 17.1 End Time 不晚于 Head Time

```gdscript
"chart_time": 5.0,
"end_chart_time": 5.0
```

非法。Hold 必须有正持续时间。

### 17.2 Head 的运动晚于 Chart Time

```text
Head last segment: 4.0–5.5
chart_time: 5.0
```

非法。Head 的 authored movement 必须在 Head Chart Time 结束。

### 17.3 Tail 未在 End Time 到达判定面

Tail 的最终 post-Teleport 位置不等于 Judgment Point。

非法。

### 17.4 Tail 超过 Head

任意时间出现：

```text
tail_displacement > head_displacement
```

非法，即使两端在后续时间重新恢复正确顺序。

### 17.5 把 Body 写成第三份 Motion Plan

```gdscript
"body_motion_plan": { ... }
```

不属于当前正式格式。Body 只根据 Head 与 Tail 实时渲染。

### 17.6 Tail 在共同 Spawn Time 被错误夹到 Spawn Point

若 Tail 在 `hold_spawn_time` 的真实位置为负 displacement，却被运行时求值强制返回 `0.0`，属于实现错误，会造成错误长度和视觉跳变。

### 17.7 用连续快速点击恢复 Hold

持续阶段失败后重新点击不能恢复。0.01 秒窗口只用于极短设备断触，不是续接玩法。

### 17.8 在当前格式中继续填写 Sustain Tick 字段

`tick_interval`、`tick_times` 或其他 Sustain Tick 字段不属于当前正式格式。Compiler 应忽略这些字段并产生 Warning，不得据此生成周期性判定。

### 17.9 Tail 提前触碰判定面

合法但高风险。必须 Warning，因为玩家可能误认为 Hold 已结束并提前松手。

---

## 18. 研发实现检查清单

- [ ] Hold Note 使用单一实例管理 Head、Tail 与 Body；
- [ ] `chart_time` 编译为 `hit_time`；
- [ ] `end_chart_time` 编译为 `end_time`；
- [ ] `hold_spawn_time` 由 Head 第一次进入可见轨道的时间决定；
- [ ] Head 与 Tail 的 Runtime Motion Plan 在同一生成帧启用，并使用同一个 Gameplay Time 求值；
- [ ] Tail 能从共同 `hold_spawn_time` 返回真实负 displacement；
- [ ] 共同生成时间早于首个 Authored Segment 时，使用默认 `speed_scale = 1.0` 前置延伸；
- [ ] 初始 Hold 长度由两端在 `hold_spawn_time` 的实时位置差计算，而非独立字段；
- [ ] Head 最后一个 authored Segment 结束于 `chart_time`；
- [ ] Tail 最后一个 authored Segment 结束于 `end_chart_time`；
- [ ] Head 在 `hit_time` 的最终位置为 Judgment Point；
- [ ] Tail 在 `end_time` 的最终位置为 Judgment Point；
- [ ] Head 在 Hit Time 后未判定时停在判定面；
- [ ] Head 成功判定后修正并锁定在判定面；
- [ ] Head Bad 或 Miss 后进入统一 Failed Playback；
- [ ] Tail 在任何 Head 结果下都继续原定 Motion Plan；
- [ ] 全生命周期满足 `head_displacement >= tail_displacement`；
- [ ] Body 没有独立 Motion Plan；
- [ ] Body 每帧依照 Head/Tail displacement 更新；
- [ ] Body 只裁掉 `progress < 0.0` 的部分；
- [ ] `progress > 1.0` 不因可见性规则自动隐藏；
- [ ] Compiler 与 Runtime 不生成 Sustain Tick；
- [ ] 不存在 `tick_interval`、`tick_times` 或逐 Tick 判定逻辑；
- [ ] Head 成功后持续维护对应 lane 的按下状态；
- [ ] 0.01 秒 Release Grace 仅容忍极短中断；
- [ ] Grace 超时后 Hold 不可恢复；
- [ ] 结束前 0.07 秒内松手可自然完成；
- [ ] 自然完成的判断使用第一次松手时间；
- [ ] Tail 提前抵达判定面会产生 Warning；
- [ ] 整个实例只在 `end_time` 销毁；
- [ ] 评分、连击和节点演出没有被错误耦合进 Motion Compiler。

---

## 19. 谱面制作检查清单

- [ ] Note Event 包含 `lane`、`chart_time`、`end_chart_time` 与 `note_type`；
- [ ] `note_type` 为 `"hold"`；
- [ ] `end_chart_time > chart_time`；
- [ ] Head 与 Tail 使用同一 lane；
- [ ] Head 与 Tail 使用同一 Chart Time 时间轴和 Chart Offset；
- [ ] Head Motion Plan 最终在 `chart_time` 抵达判定面；
- [ ] Tail Motion Plan 最终在 `end_chart_time` 抵达判定面；
- [ ] Head 与 Tail 的 Segment、Anchor 和 Teleport 各自合法；
- [ ] Head 在任何时刻都没有落到 Tail 后方；
- [ ] Tail 的提前抵达效果不会无意误导玩家；
- [ ] 特殊运动在不同 `base_note_speed` 下均经过测试；
- [ ] 高速度下 Hold 长度不会意外遮挡过多内容；
- [ ] 低速度下 Hold 长度仍然清晰可读；
- [ ] 没有填写 `tick_interval`、`tick_times` 或其他 Sustain Tick 字段；
- [ ] 未手写 Runtime 字段或 Body Motion Plan。

---

## 20. 当前仍需由其他规范决定的内容

以下内容在本版中有意不作最终决定：

1. Head 成功后又中途失败时，已获得的 Head 分数是否保留；
2. Hold 的总分、连击和最终判定如何聚合；
3. Hold 与演出节点、持续视觉效果及失败效果之间的具体数据绑定格式。

在这些规则完成前，Motion 与 Hold 状态实现不应自行假设评分结果。

---

## 21. 一句话规则

> Hold Note 是一个统一生成和消失的实例：Head 与 Tail 分别依照自己的 Motion Plan 在 `hit_time` 和 `end_time` 抵达判定面，整个生命周期中 Head 不得落后于 Tail；Head 判定后固定于判定面，Tail 继续运动，Body 只实时连接两端；当前版本不设置 Sustain Tick，玩家必须持续按住到音符在 `end_time` 消失，或在结束前 0.07 秒内自然松手，其他超过 0.01 秒的中断会使整颗 Hold 进入不可恢复的透明失败播放状态，直到 `end_time` 一同消失。
