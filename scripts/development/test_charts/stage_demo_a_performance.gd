extends RefCounted


static func get_phrases() -> Array[Dictionary]:
	return [{
		"phrase_id": "appendix_2", "start": 0.0, "end": 4.6,
		"nodes": [
			{
				"node_id": "column", "note_ids": [101],
				"effects": [{"effect": "flash_column", "params": {
					"column": 0, "color": Color("238cff"), "duration": 3.5, "fade_out": 0.5
				}}]
			},
			{
				"node_id": "spread", "note_ids": [102, 103],
				"effects": [{"effect": "scan", "params": {
					"direction": "right", "color": Color("238cff"), "interval": 0.095,
					"cells": [1, 2, 3, 5, 6, 7, 9, 10, 11, 13, 14, 15],
					"duration": 1.8, "fade_out": 0.35
				}}]
			},
			{
				"node_id": "red", "note_ids": [104], "clear": ["column", "spread"],
				"effects": [{"effect": "flash_all", "params": {
					"color": Color("ff3049"), "duration": 0.9, "fade_in": 0.0, "fade_out": 0.74
				}}]
			}
		]
	}]
