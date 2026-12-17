extends RefCounted


# Megalovania-60, eight bars. The intro repeats every 2 s.
static func get_chart_events() -> Array[Dictionary]:
	return [
		{"note_id": 1, "lane": 4, "chart_time": 0.075},
		{"note_id": 2, "lane": 5, "chart_time": 0.95},
		{"note_id": 3, "lane": 6, "chart_time": 2.075},
		{"note_id": 4, "lane": 7, "chart_time": 2.95},

		{"note_id": 5, "lane": 8, "chart_time": 4.075},
		{"note_id": 6, "lane": 11, "chart_time": 4.575},
		{"note_id": 7, "lane": 9, "chart_time": 5.45},
		{"note_id": 8, "lane": 10, "chart_time": 5.45},
		{"note_id": 9, "lane": 5, "chart_time": 6.075},
		{"note_id": 10, "lane": 6, "chart_time": 6.95},
		{"note_id": 11, "lane": 4, "chart_time": 7.45},
		{"note_id": 12, "lane": 7, "chart_time": 7.45},

		{"note_id": 13, "lane": 8, "note_type": "hold",
			"chart_time": 8.075, "end_chart_time": 11.45},
		{"note_id": 14, "lane": 11, "chart_time": 8.95},
		{"note_id": 15, "lane": 7, "chart_time": 9.45},
		{"note_id": 16, "lane": 6, "chart_time": 10.075},
		{"note_id": 17, "lane": 10, "chart_time": 10.95},

		{"note_id": 18, "lane": 0, "chart_time": 12.075},
		{"note_id": 19, "lane": 3, "chart_time": 12.575},
		{"note_id": 20, "lane": 5, "chart_time": 13.2},
		{"note_id": 21, "lane": 6, "chart_time": 13.7},
		{"note_id": 22, "lane": 9, "chart_time": 14.075},
		{"note_id": 23, "lane": 10, "chart_time": 14.575},
		{"note_id": 24, "lane": 12, "chart_time": 15.45},
		{"note_id": 25, "lane": 15, "chart_time": 15.45}
	]
