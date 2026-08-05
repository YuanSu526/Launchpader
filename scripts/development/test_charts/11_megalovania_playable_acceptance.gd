extends RefCounted


# Playable acceptance chart for Megalovania-60.mp3.
#
# Audio analysis:
# - Approximate tempo: 120 BPM.
# - First musical grid point: about 0.11 seconds.
# - Major section changes: about 16.11, 32.11, 48.11, and 64.11.
#
# Recommended initial setup:
# - ChartPlayer.chart_offset = 0.0
# - Use the player's normal Base Note Speed. This chart does not assume a
#   fixed tunnel length or a fixed Base Note Speed.
#
# Design outline:
# - 0.11-16.11: small note packets gather at one checkpoint, then leave the
#   checkpoint together at different legal speed scales.
# - 16.11-32.11: denser rhythm with same-row and same-column doubles.
# - 32.11-48.11: high-register phrases, including four entrance Teleports.
# - 48.11-66.86: final dense section, including two Holds whose Tails wait and
#   then accelerate during the last 0.25 seconds.


const CHECKPOINT_BASE_SPEED_SECONDS: float = -0.75
const CHECKPOINT_APPROACH_DURATION: float = 1.0

const TELEPORT_POST_POSITION: float = -1.5
const TELEPORT_DELTA: float = 1.0
const TELEPORT_WAIT_DURATION: float = 0.5
const TELEPORT_FINAL_SPEED_SCALE: float = 1.5

const FAST_TAIL_LENGTH_BASE_SPEED_SECONDS: float = 1.0
const FAST_TAIL_FINAL_DURATION: float = 0.25


static func get_chart_events() -> Array[Dictionary]:
    var events: Array[Dictionary] = []

    _add_intro(events)
    _add_explosive_section(events)
    _add_high_register_section(events)
    _add_final_section(events)

    return events


static func _add_intro(events: Array[Dictionary]) -> void:
    # Opening five-note phrase: three gathered notes, one Tap, one Hold.
    _add_staged_tap_packet(
        events,
        [0, 1, 2],
        [0.11, 0.61, 0.985],
        -0.64
    )
    _add_tap(events, 5, 1.235)
    _add_hold(events, 7, 1.485, 2.36)

    # The following phrases share the same rhythm and therefore use the same
    # note-state pattern: two staged Taps, one normal Tap, then one Hold.
    _add_intro_response_phrase(events, 2.61, [4, 7], 10, 13, 4.36)
    _add_intro_response_phrase(events, 4.61, [8, 11], 6, 1, 6.36)
    _add_intro_response_phrase(events, 6.61, [12, 15], 9, 4, 8.36)
    _add_intro_response_phrase(events, 8.61, [3, 0], 5, 10, 10.36)
    _add_intro_response_phrase(events, 10.61, [7, 4], 14, 9, 12.36)
    _add_intro_response_phrase(events, 12.61, [11, 8], 2, 5, 14.36)
    _add_intro_response_phrase(events, 14.61, [15, 12], 6, 1, 16.0)


static func _add_intro_response_phrase(
    events: Array[Dictionary],
    phrase_time: float,
    staged_lanes: Array,
    tap_lane: int,
    hold_lane: int,
    hold_end_time: float
) -> void:
    _add_staged_tap_packet(
        events,
        staged_lanes,
        [phrase_time, phrase_time + 0.375],
        phrase_time - 0.75
    )
    _add_tap(events, tap_lane, phrase_time + 0.625)
    _add_hold(
        events,
        hold_lane,
        phrase_time + 0.875,
        hold_end_time
    )


static func _add_staged_tap_packet(
    events: Array[Dictionary],
    lanes: Array,
    hit_times: Array,
    common_release_time: float
) -> void:
    var note_count: int = mini(lanes.size(), hit_times.size())
    var first_arrival_time: float = (
        common_release_time - 0.25 * float(note_count)
    )

    for index: int in range(note_count):
        var lane: int = int(lanes[index])
        var hit_time: float = float(hit_times[index])
        var arrival_time: float = first_arrival_time + 0.25 * float(index)
        var final_duration: float = hit_time - common_release_time
        var final_speed_scale: float = (
            -CHECKPOINT_BASE_SPEED_SECONDS / final_duration
        )

        events.append(
            {
                "lane": lane,
                "chart_time": hit_time,
                "note_type": "tap",
                "motion_plan": {
                    "anchors": [
                        {
                            "time": arrival_time,
                            "base_speed_seconds":
                                CHECKPOINT_BASE_SPEED_SECONDS
                        },
                        {
                            "time": common_release_time,
                            "base_speed_seconds":
                                CHECKPOINT_BASE_SPEED_SECONDS
                        }
                    ],
                    "teleports": [],
                    "segments": [
                        {
                            "start_time": (
                                arrival_time
                                - CHECKPOINT_APPROACH_DURATION
                            ),
                            "end_time": arrival_time,
                            "speed_scale": 1.0
                        },
                        {
                            "start_time": arrival_time,
                            "end_time": common_release_time,
                            "speed_scale": 0.0
                        },
                        {
                            "start_time": common_release_time,
                            "end_time": hit_time,
                            "speed_scale": final_speed_scale
                        }
                    ]
                }
            }
        )


static func _add_explosive_section(events: Array[Dictionary]) -> void:
    var phrase_times: Array[float] = [
        16.11,
        18.11,
        20.11,
        22.11,
        24.11,
        26.11,
        28.11,
        30.11
    ]

    for index: int in range(phrase_times.size()):
        _add_explosive_phrase(events, phrase_times[index], index % 2)


static func _add_explosive_phrase(
    events: Array[Dictionary],
    phrase_time: float,
    variant: int
) -> void:
    if variant == 0:
        _add_double(events, 0, 3, phrase_time)
        _add_tap(events, 5, phrase_time + 0.25)
        _add_tap(events, 10, phrase_time + 0.5)
        _add_double(events, 12, 15, phrase_time + 0.75)
        _add_hold(events, 4, phrase_time + 1.0, phrase_time + 1.75)
        _add_tap(events, 9, phrase_time + 1.25)
        _add_tap(events, 14, phrase_time + 1.5)
        return

    _add_double(events, 4, 7, phrase_time)
    _add_tap(events, 14, phrase_time + 0.25)
    _add_tap(events, 9, phrase_time + 0.5)
    _add_double(events, 3, 15, phrase_time + 0.75)
    _add_hold(events, 11, phrase_time + 1.0, phrase_time + 1.75)
    _add_tap(events, 6, phrase_time + 1.25)
    _add_tap(events, 1, phrase_time + 1.5)


static func _add_high_register_section(events: Array[Dictionary]) -> void:
    var phrase_times: Array[float] = [
        32.11,
        34.11,
        36.11,
        38.11,
        40.11,
        42.11,
        44.11,
        46.11
    ]
    var entrance_index: int = 0

    for phrase_index: int in range(phrase_times.size()):
        if phrase_index % 2 == 0:
            _add_teleport_high_phrase(
                events,
                phrase_times[phrase_index],
                entrance_index
            )
            entrance_index += 1
        else:
            _add_normal_high_phrase(
                events,
                phrase_times[phrase_index],
                int(phrase_index / 2)
            )


static func _add_teleport_high_phrase(
    events: Array[Dictionary],
    phrase_time: float,
    variant: int
) -> void:
    var teleport_lanes: Array[int] = [2, 6, 10, 14]
    var row_doubles: Array = [
        [0, 3],
        [4, 7],
        [8, 11],
        [12, 15]
    ]
    var hold_lanes: Array[int] = [12, 0, 4, 8]
    var teleport_lane: int = teleport_lanes[variant]
    var row_double: Array = row_doubles[variant]
    var hold_lane: int = hold_lanes[variant]
    var column: int = (variant + 1) % 4

    _add_teleport_entrance_tap(events, teleport_lane, phrase_time)
    _add_tap(events, (teleport_lane + 4) % 16, phrase_time + 0.25)
    _add_double(
        events,
        int(row_double[0]),
        int(row_double[1]),
        phrase_time + 0.5
    )
    _add_hold(events, hold_lane, phrase_time + 0.75, phrase_time + 1.75)
    _add_tap(events, (hold_lane + 1) % 16, phrase_time + 1.0)
    _add_tap(events, (hold_lane + 2) % 16, phrase_time + 1.25)
    _add_double(
        events,
        4 + column,
        12 + column,
        phrase_time + 1.5
    )


static func _add_normal_high_phrase(
    events: Array[Dictionary],
    phrase_time: float,
    variant: int
) -> void:
    var first_lanes: Array[int] = [13, 9, 5, 1]
    var hold_lanes: Array[int] = [7, 11, 15, 3]
    var first_lane: int = first_lanes[variant]
    var hold_lane: int = hold_lanes[variant]
    var column: int = variant % 4
    var row_start: int = 4 * variant

    _add_tap(events, first_lane, phrase_time)
    _add_tap(events, (first_lane + 1) % 16, phrase_time + 0.25)
    _add_double(events, column, 12 + column, phrase_time + 0.5)
    _add_hold(events, hold_lane, phrase_time + 0.75, phrase_time + 1.75)
    _add_tap(events, (hold_lane + 3) % 16, phrase_time + 1.0)
    _add_tap(events, (hold_lane + 7) % 16, phrase_time + 1.25)
    _add_double(
        events,
        row_start,
        row_start + 3,
        phrase_time + 1.5
    )


static func _add_teleport_entrance_tap(
    events: Array[Dictionary],
    lane: int,
    hit_time: float
) -> void:
    var teleport_time: float = hit_time - 1.5
    var resume_time: float = teleport_time + TELEPORT_WAIT_DURATION

    events.append(
        {
            "lane": lane,
            "chart_time": hit_time,
            "note_type": "tap",
            "motion_plan": {
                "anchors": [
                    {
                        "time": teleport_time,
                        "base_speed_seconds": TELEPORT_POST_POSITION
                    },
                    {
                        "time": resume_time,
                        "base_speed_seconds": TELEPORT_POST_POSITION
                    }
                ],
                "teleports": [
                    {
                        "time": teleport_time,
                        "delta_base_speed_seconds": TELEPORT_DELTA
                    }
                ],
                "segments": [
                    {
                        "start_time": teleport_time,
                        "end_time": resume_time,
                        "speed_scale": 0.0
                    },
                    {
                        "start_time": resume_time,
                        "end_time": hit_time,
                        "speed_scale": TELEPORT_FINAL_SPEED_SCALE
                    }
                ]
            }
        }
    )


static func _add_final_section(events: Array[Dictionary]) -> void:
    _add_double(events, 0, 3, 48.11)
    _add_tap(events, 5, 48.36)
    _add_double(events, 2, 6, 48.61)
    # The first sound of the dense 48.86-49.86 run starts the Hold. The Tail
    # stays one Base Speed second behind the Head, waits, then travels that
    # distance at 4x during the last 0.25 seconds before 50.11.
    _add_accelerating_tail_hold(events, 0, 48.86, 50.11)
    _add_tap(events, 3, 48.86)
    _add_dense_hold_taps(
        events,
        48.86,
        [4, 8, 12, 9, 5, 1, 13, 14]
    )

    var phrase_times: Array[float] = [
        50.11,
        52.11,
        54.11,
        56.11,
        58.11,
        60.11,
        62.11
    ]

    for phrase_index: int in range(phrase_times.size()):
        _add_final_phrase(
            events,
            phrase_times[phrase_index],
            phrase_index + 1
        )

    _add_accelerating_tail_hold(events, 15, 64.11, 65.11)
    _add_tap(events, 12, 64.11)
    _add_dense_hold_taps(
        events,
        64.11,
        [11, 7, 3, 2, 6, 10, 14]
    )

    _add_double(events, 4, 7, 65.11)
    _add_double(events, 1, 5, 65.36)
    _add_double(events, 8, 11, 65.61)
    _add_tap(events, 14, 65.86)
    _add_double(events, 2, 14, 66.11)
    _add_tap(events, 7, 66.36)
    _add_double(events, 12, 15, 66.61)
    _add_double(events, 0, 3, 66.86)


static func _add_final_phrase(
    events: Array[Dictionary],
    phrase_time: float,
    variant: int
) -> void:
    var row: int = variant % 4
    var next_row: int = (row + 1) % 4
    var column: int = (variant + 2) % 4
    var row_start: int = row * 4
    var next_row_start: int = next_row * 4
    var hold_lane: int = next_row_start + ((column + 1) % 4)

    _add_double(events, row_start, row_start + 3, phrase_time)
    _add_tap(events, next_row_start + column, phrase_time + 0.25)
    _add_double(events, column, 8 + column, phrase_time + 0.5)
    _add_tap(events, row_start + ((column + 1) % 4), phrase_time + 0.75)
    _add_hold(events, hold_lane, phrase_time + 1.0, phrase_time + 1.75)
    _add_tap(events, row_start + ((column + 2) % 4), phrase_time + 1.25)
    _add_tap(events, row_start + ((column + 3) % 4), phrase_time + 1.5)


static func _add_dense_hold_taps(
    events: Array[Dictionary],
    hold_start_time: float,
    lanes: Array
) -> void:
    for index: int in range(lanes.size()):
        _add_tap(
            events,
            int(lanes[index]),
            hold_start_time + 0.125 * float(index + 1)
        )


static func _add_accelerating_tail_hold(
    events: Array[Dictionary],
    lane: int,
    head_time: float,
    end_time: float
) -> void:
    var fast_tail_start_time: float = (
        end_time - FAST_TAIL_FINAL_DURATION
    )
    var fast_tail_speed_scale: float = (
        FAST_TAIL_LENGTH_BASE_SPEED_SECONDS
        / FAST_TAIL_FINAL_DURATION
    )

    events.append(
        {
            "lane": lane,
            "chart_time": head_time,
            "end_chart_time": end_time,
            "note_type": "hold",
            "tail_motion_plan": {
                "anchors": [],
                "teleports": [],
                "segments": [
                    {
                        "start_time": head_time - 2.0,
                        "end_time": head_time,
                        "speed_scale": 1.0
                    },
                    {
                        "start_time": head_time,
                        "end_time": fast_tail_start_time,
                        "speed_scale": 0.0
                    },
                    {
                        "start_time": fast_tail_start_time,
                        "end_time": end_time,
                        "speed_scale": fast_tail_speed_scale
                    }
                ]
            }
        }
    )


static func _add_double(
    events: Array[Dictionary],
    first_lane: int,
    second_lane: int,
    chart_time: float
) -> void:
    _add_tap(events, first_lane, chart_time)
    _add_tap(events, second_lane, chart_time)


static func _add_tap(
    events: Array[Dictionary],
    lane: int,
    chart_time: float
) -> void:
    events.append(
        {
            "lane": lane,
            "chart_time": chart_time,
            "note_type": "tap"
        }
    )


static func _add_hold(
    events: Array[Dictionary],
    lane: int,
    chart_time: float,
    end_chart_time: float
) -> void:
    events.append(
        {
            "lane": lane,
            "chart_time": chart_time,
            "end_chart_time": end_chart_time,
            "note_type": "hold"
        }
    )
