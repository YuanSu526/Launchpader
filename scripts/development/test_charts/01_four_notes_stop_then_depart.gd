extends RefCounted

# Four notes travel along the same lane.
#
# Tunnel length: 25 Godot units
# Player base speed: 12 Godot units per second
#
# The notes stop at a position 1/4 of the tunnel length away
# from the judgment surface:
#
# 25.0 / 4.0 = 6.25 Godot units
#
# base_speed_seconds:
# -6.25 / 12.0 = -0.520833333
#
# All moving segments use speed_scale = 1.0.
# Only stopped segments use speed_scale = 0.0.
#
# Stop times:
# Note 1: 3.00
# Note 2: 3.25
# Note 3: 3.50
# Note 4: 3.75
#
# After the fourth note stops, all notes wait for one second.
#
# Departure times:
# Note 1: 4.75
# Note 2: 5.00
# Note 3: 5.25
# Note 4: 5.50
#
# Travel time from the stopping position to the judgment surface:
#
# 6.25 / 12.0 = 0.520833333 seconds


const QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS: float = -0.520833333
const QUARTER_TUNNEL_TRAVEL_TIME: float = 0.520833333


const CHART_EVENTS: Array[Dictionary] = [
	{
		"lane": 0,
		"chart_time": 5.270833333,
		"note_type": "tap",
		"motion_plan": {
			"anchors": [
				{
					"time": 3.0,
					"base_speed_seconds":
						QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS
				},
				{
					"time": 4.75,
					"base_speed_seconds":
						QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS
				}
			],
			"teleports": [],
			"segments": [
				{
					"start_time": 2.0,
					"end_time": 3.0,
					"speed_scale": 1.0
				},
				{
					"start_time": 3.0,
					"end_time": 4.75,
					"speed_scale": 0.0
				},
				{
					"start_time": 4.75,
					"end_time": 5.270833333,
					"speed_scale": 1.0
				}
			]
		}
	},
	{
		"lane": 0,
		"chart_time": 5.520833333,
		"note_type": "tap",
		"motion_plan": {
			"anchors": [
				{
					"time": 3.25,
					"base_speed_seconds":
						QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS
				},
				{
					"time": 5.0,
					"base_speed_seconds":
						QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS
				}
			],
			"teleports": [],
			"segments": [
				{
					"start_time": 2.25,
					"end_time": 3.25,
					"speed_scale": 1.0
				},
				{
					"start_time": 3.25,
					"end_time": 5.0,
					"speed_scale": 0.0
				},
				{
					"start_time": 5.0,
					"end_time": 5.520833333,
					"speed_scale": 1.0
				}
			]
		}
	},
	{
		"lane": 0,
		"chart_time": 5.770833333,
		"note_type": "tap",
		"motion_plan": {
			"anchors": [
				{
					"time": 3.5,
					"base_speed_seconds":
						QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS
				},
				{
					"time": 5.25,
					"base_speed_seconds":
						QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS
				}
			],
			"teleports": [],
			"segments": [
				{
					"start_time": 2.5,
					"end_time": 3.5,
					"speed_scale": 1.0
				},
				{
					"start_time": 3.5,
					"end_time": 5.25,
					"speed_scale": 0.0
				},
				{
					"start_time": 5.25,
					"end_time": 5.770833333,
					"speed_scale": 1.0
				}
			]
		}
	},
	{
		"lane": 0,
		"chart_time": 6.020833333,
		"note_type": "tap",
		"motion_plan": {
			"anchors": [
				{
					"time": 3.75,
					"base_speed_seconds":
						QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS
				},
				{
					"time": 5.5,
					"base_speed_seconds":
						QUARTER_FROM_SURFACE_BASE_SPEED_SECONDS
				}
			],
			"teleports": [],
			"segments": [
				{
					"start_time": 2.75,
					"end_time": 3.75,
					"speed_scale": 1.0
				},
				{
					"start_time": 3.75,
					"end_time": 5.5,
					"speed_scale": 0.0
				},
				{
					"start_time": 5.5,
					"end_time": 6.020833333,
					"speed_scale": 1.0
				}
			]
		}
	}
]


static func get_chart_events() -> Array[Dictionary]:
	return CHART_EVENTS.duplicate(true)
