extends RefCounted


# Negative loading test. Tail reaches the fixed Head at 5.0, crosses it until
# 6.0, then returns to the Judgment Point at End Time. ChartPlayer must reject
# this chart; it must not clamp Tail or silently replace the authored plan.


const CHART_EVENTS: Array[Dictionary] = [
	{
		"lane": 0,
		"chart_time": 4.0,
		"end_chart_time": 6.0,
		"note_type": "hold",
		"tail_motion_plan": {
			"anchors": [],
			"teleports": [],
			"segments": [
				{
					"start_time": 2.0,
					"end_time": 5.0,
					"speed_scale": 1.0
				},
				{
					"start_time": 5.0,
					"end_time": 5.5,
					"speed_scale": 1.0
				},
				{
					"start_time": 5.5,
					"end_time": 6.0,
					"speed_scale": -1.0
				}
			]
		}
	}
]


static func get_chart_events() -> Array[Dictionary]:
	return CHART_EVENTS.duplicate(true)
