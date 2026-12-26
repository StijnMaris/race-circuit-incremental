extends Node

const RUN_SECONDS: float = 230.0
const KART_COUNT: int = 4


func _ready() -> void:
	get_tree().create_timer(150.0, true, false, true).timeout.connect(func() -> void:
		print("PITQ WATCHDOG TIMEOUT karts=", (get_tree().root.find_children("*", "Kart", true, false)).size())
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var menu: Node = _find_by_script(main, "MainMenu.gd")
	if menu != null and menu is CanvasItem:
		(menu as CanvasItem).visible = false
	var track: Node = _find_by_script(main, "Track.gd")
	var simulator: Node = track.get("simulator")
	simulator.call("set_mistakes_enabled", false)
	if OS.get_cmdline_user_args().has("old_mugello"):
		simulator.call("set_pit_geometry", {"pit_entry_distance": 170.0, "pit_lane_offset": 82.0, "pit_merge_distance": 250.0, "pit_box_distance": 140.0, "pit_box_offset": 120.0, "pit_entry_ramp_length": 80.0, "pit_exit_ramp_length": 150.0})
	var track_node: Node = track
	while (simulator.get("karts") as Array).size() < KART_COUNT:
		track_node.call("_queue_pit_spawn", &"")
		await get_tree().create_timer(1.0).timeout
	var karts: Array = (simulator.get("karts") as Array).slice(0, KART_COUNT)
	if not OS.get_cmdline_user_args().has("keep_fuel"):
		for kart in karts:
			kart.set("fuel", 12.0)
	var keep_fuel: bool = OS.get_cmdline_user_args().has("keep_fuel")
	Engine.time_scale = 8.0 if keep_fuel else 4.0
	var run_seconds: float = 400.0 if keep_fuel else RUN_SECONDS
	var box: float = float(simulator.get("pit_box_distance"))
	var seen_service: Dictionary = {}
	var start_offsets: Array = []
	var min_gap: float = 9999.0
	var stops_done: int = 0
	var min_fuel: float = 100.0
	var max_in_pit: int = 0
	var min_target: float = 99999.0
	var label_samples: Dictionary = {}
	var min_gap_info: Array = []
	var was_stop: Dictionary = {}
	var elapsed: float = 0.0
	while elapsed < run_seconds:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		if int(elapsed * 10.0) % 600 == 0:
			var summary: Array = []
			for kart in karts:
				summary.append([int(kart.get("state")), snappedf(float(kart.get("fuel")), 0.1), snappedf(float(kart.get("distance_along_track")), 1.0)])
			print("PITQ t=", snappedf(elapsed, 0.1), " ", summary)
		var probe_slice: Object = simulator.call("_lookahead_slice", karts[0])
		if probe_slice != null:
			min_target = minf(min_target, float(probe_slice.get("target_speed")))
		for kart in karts:
			min_fuel = minf(min_fuel, float(kart.get("fuel")))
			var servicing: bool = bool(simulator.call("is_pit_service_active", kart, RaceSimulator.PIT_SERVICE_FUEL)) or bool(simulator.call("is_pit_service_active", kart, RaceSimulator.PIT_SERVICE_TYRES))
			if servicing and not seen_service.has(kart):
				seen_service[kart] = true
				var lane: float = float(simulator.call("lane_d", float(kart.get("body_distance_along_track"))))
				start_offsets.append(snappedf(lane - box, 0.1))
				var pit: Object = simulator.get("_pit")
				var slot: int = int(pit.call("_pit_slot", kart))
				print("PITQ service_start box=", slot + 1, " box_offers=", pit.call("box_services", slot), " doing_fuel=", simulator.call("is_pit_service_active", kart, RaceSimulator.PIT_SERVICE_FUEL), " doing_tyres=", simulator.call("is_pit_service_active", kart, RaceSimulator.PIT_SERVICE_TYRES))
			if not servicing:
				seen_service.erase(kart)
			var state: int = int(kart.get("state"))
			var in_stop: bool = state == int(GameEnums.GuideState.PIT_STOP)
			if was_stop.get(kart, false) and state == int(GameEnums.GuideState.PIT_EXIT):
				stops_done += 1
			was_stop[kart] = in_stop
		var pit_karts: Array = karts.filter(func(k: Node) -> bool:
			var st: int = int(k.get("state"))
			return st == int(GameEnums.GuideState.PIT_ENTRY) or st == int(GameEnums.GuideState.PIT_STOP))
		max_in_pit = maxi(max_in_pit, pit_karts.size())
		var drawer: Node = track.get("debug_drawer")
		if drawer != null:
			for pit_kart in pit_karts:
				var label: String = drawer.call("_pit_status_label", pit_kart)
				var key: String = label.split(" ")[0]
				if not label_samples.has(key):
					label_samples[key] = label
		for i in range(pit_karts.size()):
			for j in range(i + 1, pit_karts.size()):
				var a: Vector2 = pit_karts[i].get("position")
				var b: Vector2 = pit_karts[j].get("position")
				if a.distance_to(b) < min_gap:
					min_gap = a.distance_to(b)
					var ka: Node = pit_karts[i]
					var kb: Node = pit_karts[j]
					min_gap_info = [snappedf(elapsed, 0.1), int(ka.get("state")), int(kb.get("state")), snappedf(float(simulator.call("lane_d", float(ka.get("body_distance_along_track")))), 1.0), snappedf(float(simulator.call("lane_d", float(kb.get("body_distance_along_track")))), 1.0), snappedf(float(ka.get("lateral_offset")), 1.0), snappedf(float(kb.get("lateral_offset")), 1.0)]
	print("PITQ box=", box, " service_start_body_minus_box=", start_offsets)
	print("PITQ min_gap_between_pit_karts=", snappedf(min_gap, 0.1), " stops_done=", stops_done)
	print("PITQ max_karts_in_pit_at_once=", max_in_pit, " min_gap_at[t,stateA,stateB,laneA,laneB,latA,latB]=", min_gap_info)
	var fuels: Array = []
	for kart in karts:
		fuels.append(snappedf(float(kart.get("fuel")), 0.1))
	print("PITQ min_slice_target_speed=", snappedf(min_target, 0.1), " top_speed=", karts[0].get("top_speed"), " corner_factor=", karts[0].get("corner_speed_factor"), " confidence=", karts[0].get("corner_confidence"), " grip=", karts[0].get("grip"))
	print("PITQ label_samples=", label_samples)
	var stints: Array = []
	for kart in karts:
		stints.append([snappedf(float(kart.get("last_lap_top_speed")), 1.0), snappedf(float(kart.get("stint_best_top_speed")), 1.0), snappedf(float(kart.get("last_lap_corner_speed")), 1.0), snappedf(float(kart.get("stint_best_corner_speed")), 1.0)])
	print("PITQ laps_completed=", karts.map(func(k: Node) -> int: return int(k.get("laps_completed"))), " lap_top_now=", karts.map(func(k: Node) -> float: return snappedf(float(k.get("lap_top_speed")), 1.0)))
	print("PITQ laps[last_top,best_top,last_corner,best_corner]=", stints)
	print("PITQ final_fuel=", fuels, " min_fuel_seen=", snappedf(min_fuel, 0.1))
	print("PITQ ALL DONE")
	Engine.time_scale = 1.0
	get_tree().quit()


func _find_by_script(node: Node, script_name: String) -> Node:
	var script: Script = node.get_script() as Script
	if script != null and script.resource_path.ends_with(script_name):
		return node
	for child in node.get_children():
		var found: Node = _find_by_script(child, script_name)
		if found != null:
			return found
	return null
