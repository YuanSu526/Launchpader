extends RefCounted

# Structure 5:
# Note A moves at 0.5x speed and repeatedly teleports forward/backward
# to match noisy musical accents. It never crosses the judgment surface.
# Note B is a normal 1.0x-speed note in another lane and shares the same
# chart_time, creating a readable double hit.
#
# Special-note position check:
# t=2.00: -4.00
# t=4.00 before TP: -3.00; after +0.25 => -2.75
# t=4.50 before TP: -2.50; after -0.40 => -2.90
# t=5.00 before TP: -2.65; after +0.20 => -2.45
# t=5.50 before TP: -2.20; after -0.05 => -2.25
# t=10.0: -2.25 + 0.5 * 4.5 = 0.0
#
# All post-Teleport positions stay <= 0.0, so the note does not move
# beyond the judgment surface before Hit Time.

const CHART_EVENTS: Array[Dictionary] = [
    {
        "lane": 4,
        "chart_time": 10.0,
        "note_type": "tap",
        "motion_plan": {
            "anchors": [
                {"time": 2.0, "base_speed_seconds": -4.0},
                {"time": 4.0, "base_speed_seconds": -2.75},
                {"time": 4.5, "base_speed_seconds": -2.9},
                {"time": 5.0, "base_speed_seconds": -2.45},
                {"time": 5.5, "base_speed_seconds": -2.25}
            ],
            "teleports": [
                {"time": 4.0, "delta_base_speed_seconds": 0.25},
                {"time": 4.5, "delta_base_speed_seconds": -0.4},
                {"time": 5.0, "delta_base_speed_seconds": 0.2},
                {"time": 5.5, "delta_base_speed_seconds": -0.05}
            ],
            "segments": [
                {"start_time": 2.0, "end_time": 4.0, "speed_scale": 0.5},
                {"start_time": 4.0, "end_time": 4.5, "speed_scale": 0.5},
                {"start_time": 4.5, "end_time": 5.0, "speed_scale": 0.5},
                {"start_time": 5.0, "end_time": 5.5, "speed_scale": 0.5},
                {"start_time": 5.5, "end_time": 10.0, "speed_scale": 0.5}
            ]
        }
    },
    {
        "lane": 8,
        "chart_time": 10.0,
        "note_type": "tap"
    }
]


static func get_chart_events() -> Array[Dictionary]:
    return CHART_EVENTS.duplicate(true)
