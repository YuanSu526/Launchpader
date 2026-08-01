extends RefCounted

const CHART_EVENTS: Array[Dictionary] = [
	{
		"lane": 0,
		"chart_time": 9.0,
		"note_type": "tap",
		"motion_plan": {
			"anchors": [
				{
					"time": 4.222222,
					"base_speed_seconds": -2.777778
				},
				{
					"time": 4.472222,
					"base_speed_seconds": -2.527778
				},
				{
					"time": 4.972222,
					"base_speed_seconds": -3.027778
				},
				{
					"time": 5.972222,
					"base_speed_seconds": -3.027778
				}
			],
			"teleports": [],
			"segments": [
				{
					"start_time": 4.222222,
					"end_time": 4.472222,
					"speed_scale": 1.0
				},
				{
					"start_time": 4.472222,
					"end_time": 4.972222,
					"speed_scale": -1.0
				},
				{
					"start_time": 4.972222,
					"end_time": 5.972222,
					"speed_scale": 0.0
				},
				{
					"start_time": 5.972222,
					"end_time": 9.0,
					"speed_scale": 1.0
				}
			]
		}
	}
]


static func get_chart_events() -> Array[Dictionary]:
	return CHART_EVENTS.duplicate(true)
