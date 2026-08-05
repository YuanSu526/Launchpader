extends RefCounted


# Manual full Hold test chart.
#
# Input map:
# lane 0-3: 5, 6, 7, 8
# lane 4-7: R, T, Y, U
# lane 8-9: F, G
#
# Test actions:
# 1. Lane 0: default motion. Press near 4.0 and hold through 6.0.
# 2. Lane 1: custom Head/Tail stop, reverse, and Teleport. Press near 10.0.
# 3. Lane 2: Tail touches Judgment at 17.0, retreats, returns at 20.0.
#    Keep holding; loading should produce a warning but remain legal.
# 4. Lane 3: press at about 23.90. Head should snap early and complete at 26.0.
# 5. Lane 4: press at about 28.86 for an early Bad. It should fade until 31.0.
# 6. Lane 5: do not press. Miss should fade and remain until 36.0.
# 7. Lane 6: press near 39.0; briefly release at 40.0 and restore within
#    0.01 seconds. It should return from PENDING_RELEASE to ACTIVE_HOLD.
# 8. Lane 7: press near 45.0; release at 46.0 without restoring. It should
#    enter FAILED_PLAYBACK after 0.01 seconds and remain until 48.0.
# 9. Lane 8: press near 51.0; first release at 53.94. This is inside the
#    [53.93, 54.0] natural completion window. Visuals remain until 54.0.
# 10. Lane 9: press near 57.0; release around 58.0 and do not restore.
#     Confirm all three meshes fade together and disappear only at 60.0.


const CHART_EVENTS: Array[Dictionary] = [
	{
		"lane": 0,
		"chart_time": 4.0,
		"end_chart_time": 6.0,
		"note_type": "hold"
	},
	{
		"lane": 1,
		"chart_time": 10.0,
		"end_chart_time": 13.0,
		"note_type": "hold",
		"head_motion_plan": {
			"anchors": [],
			"teleports": [
				{
					"time": 9.0,
					"delta_base_speed_seconds": 0.5
				}
			],
			"segments": [
				{
					"start_time": 6.0,
					"end_time": 7.0,
					"speed_scale": 1.0
				},
				{
					"start_time": 7.0,
					"end_time": 8.0,
					"speed_scale": 0.0
				},
				{
					"start_time": 8.0,
					"end_time": 9.0,
					"speed_scale": -0.5
				},
				{
					"start_time": 9.0,
					"end_time": 10.0,
					"speed_scale": 1.0
				}
			]
		},
		"tail_motion_plan": {
			"anchors": [],
			"teleports": [
				{
					"time": 10.0,
					"delta_base_speed_seconds": 0.5
				}
			],
			"segments": [
				{
					"start_time": 6.0,
					"end_time": 8.0,
					"speed_scale": 1.0
				},
				{
					"start_time": 8.0,
					"end_time": 9.0,
					"speed_scale": 0.0
				},
				{
					"start_time": 9.0,
					"end_time": 10.0,
					"speed_scale": -0.5
				},
				{
					"start_time": 10.0,
					"end_time": 11.0,
					"speed_scale": 1.0
				},
				{
					"start_time": 11.0,
					"end_time": 12.0,
					"speed_scale": 0.0
				},
				{
					"start_time": 12.0,
					"end_time": 13.0,
					"speed_scale": 2.0
				}
			]
		}
	},
	{
		"lane": 2,
		"chart_time": 16.0,
		"end_chart_time": 20.0,
		"note_type": "hold",
		"tail_motion_plan": {
			"anchors": [],
			"teleports": [],
			"segments": [
				{
					"start_time": 12.0,
					"end_time": 17.0,
					"speed_scale": 1.0
				},
				{
					"start_time": 17.0,
					"end_time": 18.0,
					"speed_scale": -1.0
				},
				{
					"start_time": 18.0,
					"end_time": 20.0,
					"speed_scale": 0.5
				}
			]
		}
	},
	{
		"lane": 3,
		"chart_time": 24.0,
		"end_chart_time": 26.0,
		"note_type": "hold"
	},
	{
		"lane": 4,
		"chart_time": 29.0,
		"end_chart_time": 31.0,
		"note_type": "hold"
	},
	{
		"lane": 5,
		"chart_time": 34.0,
		"end_chart_time": 36.0,
		"note_type": "hold"
	},
	{
		"lane": 6,
		"chart_time": 39.0,
		"end_chart_time": 42.0,
		"note_type": "hold"
	},
	{
		"lane": 7,
		"chart_time": 45.0,
		"end_chart_time": 48.0,
		"note_type": "hold"
	},
	{
		"lane": 8,
		"chart_time": 51.0,
		"end_chart_time": 54.0,
		"note_type": "hold"
	},
	{
		"lane": 9,
		"chart_time": 57.0,
		"end_chart_time": 60.0,
		"note_type": "hold"
	}
]


static func get_chart_events() -> Array[Dictionary]:
	return CHART_EVENTS.duplicate(true)
