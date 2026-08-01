extends RefCounted

# Structure 4:
# A Teleport occurs exactly at the first Authored Segment boundary.
# The post-Teleport segment has speed_scale = 0.0, so the note appears
# inside the lane and waits for two seconds before moving normally.
#
# At time 4.0:
# pre-Teleport position  = -3.0 base-speed-seconds
# Teleport delta         = +1.0
# post-Teleport position = -2.0
#
# Whether -3.0 is behind Spawn Point and -2.0 is visibly inside the lane
# depends on the lane geometry and the player's base_note_speed.
# The Motion Plan itself is mathematically legal; test this assumption
# with the actual lane travel duration used by the scene.

const CHART_EVENTS: Array[Dictionary] = [
	{
		"lane": 3,
		"chart_time": 8.0,
		"note_type": "tap",
		"motion_plan": {
			"anchors": [
				{"time": 4.0, "base_speed_seconds": -2.0},
				{"time": 6.0, "base_speed_seconds": -2.0}
			],
			"teleports": [
				{
					"time": 4.0,
					"delta_base_speed_seconds": 1.0
				}
			],
			"segments": [
				{"start_time": 4.0, "end_time": 6.0, "speed_scale": 0.0},
				{"start_time": 6.0, "end_time": 8.0, "speed_scale": 1.0}
			]
		}
	}
]


static func get_chart_events() -> Array[Dictionary]:
	return CHART_EVENTS.duplicate(true)
