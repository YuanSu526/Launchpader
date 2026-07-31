extends RefCounted

# Structure 2:
# At gameplay time 0.0, the note is already inside the visible lane.
# It then moves at the player's normal speed and reaches the judgment
# surface at chart_time = 2.0.
#
# The anchor places the note 2 base-speed-seconds behind the judgment
# surface at time 0.0. The Compiler may therefore calculate a spawn_time
# earlier than 0.0. ChartPlayer / NoteSpawner must support pre-spawning
# overdue-but-still-valid notes at their evaluated current position.
#
# Visibility at time 0.0 assumes the lane's normal travel duration is
# greater than 2 base-speed-seconds.

const CHART_EVENTS: Array[Dictionary] = [
    {
        "lane": 1,
        "chart_time": 2.0,
        "note_type": "tap",
        "motion_plan": {
            "anchors": [
                {"time": 0.0, "base_speed_seconds": -2.0}
            ],
            "teleports": [],
            "segments": [
                {"start_time": 0.0, "end_time": 2.0, "speed_scale": 1.0}
            ]
        }
    }
]


static func get_chart_events() -> Array[Dictionary]:
    return CHART_EVENTS.duplicate(true)
