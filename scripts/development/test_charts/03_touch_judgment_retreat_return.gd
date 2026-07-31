extends RefCounted

# Structure 3:
# The note reaches the judgment surface before its Hit Time,
# waits, retreats at 2x speed, then returns at 1.5x speed.
#
# Timeline:
# 4.00: reaches judgment surface
# 4.00-4.50: stopped
# 4.50-5.25: retreats at -2.0 for 0.75 s => -1.5 base-speed-seconds
# 5.25-6.25: advances at +1.5 for 1.00 s => returns exactly to 0.0
# 6.25: Hit Time / judgment surface

const CHART_EVENTS: Array[Dictionary] = [
    {
        "lane": 2,
        "chart_time": 6.25,
        "note_type": "tap",
        "motion_plan": {
            "anchors": [
                {"time": 4.0, "base_speed_seconds": 0.0},
                {"time": 4.5, "base_speed_seconds": 0.0},
                {"time": 5.25, "base_speed_seconds": -1.5}
            ],
            "teleports": [],
            "segments": [
                {"start_time": 2.0, "end_time": 4.0, "speed_scale": 1.0},
                {"start_time": 4.0, "end_time": 4.5, "speed_scale": 0.0},
                {"start_time": 4.5, "end_time": 5.25, "speed_scale": -2.0},
                {"start_time": 5.25, "end_time": 6.25, "speed_scale": 1.5}
            ]
        }
    }
]


static func get_chart_events() -> Array[Dictionary]:
    return CHART_EVENTS.duplicate(true)
