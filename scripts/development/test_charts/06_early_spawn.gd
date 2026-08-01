extends RefCounted

const CHART_EVENTS: Array[Dictionary] = [
	{
		"lane": 0,
		"chart_time": 0.0,
		"note_type": "tap"
	},
	{
		"lane": 0,
		"chart_time": 0.25,
		"note_type": "tap"
	},
	{
		"lane": 0,
		"chart_time": 0.5,
		"note_type": "tap"
	},
	{
		"lane": 0,
		"chart_time": 0.75,
		"note_type": "tap"
	}
]


static func get_chart_events() -> Array[Dictionary]:
	return CHART_EVENTS.duplicate(true)
