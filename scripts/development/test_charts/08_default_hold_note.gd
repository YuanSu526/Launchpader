extends RefCounted


# Default-motion Hold regression test:
# - one HoldNote instance is spawned from the Head spawn_time;
# - Head and Tail use default speed_scale = 1.0 movement;
# - Tail is mathematically behind progress 0 when the Hold spawns;
# - Head reaches the Judgment Point at 4.0 and waits there;
# - Tail reaches the Judgment Point at 5.5;
# - Head, Tail, and Body are removed together at 5.5.


const CHART_EVENTS: Array[Dictionary] = [
	{
		"lane": 4,
		"chart_time": 4.0,
		"end_chart_time": 5.5,
		"note_type": "hold"
	}
]


static func get_chart_events() -> Array[Dictionary]:
	return CHART_EVENTS.duplicate(true)
