extends Node

const RUN_SECONDS: float = 700.0
const STUCK_SECONDS: float = 60.0
const UPGRADE_INTERVAL: float = 150.0


func _ready() -> void:
	get_tree().create_timer(580.0, true, false, true).timeout.connect(func() -> void:
		print("STUCK WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	seed(int(args[0]) if args.size() > 0 else 1)
	var karts_per_track: int = int(args[1]) if args.size() > 1 else 8
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	main.find_child("Track", true, false).set("force_nested_tracks", true)
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var menu: Node = main.find_child("MainMenu", true, false)
	if menu is CanvasItem:
		(menu as CanvasItem).visible = false
	var track: Node = main.find_child("Track", true, false)
	var sims: Array = track.call("_simulators")
	track.set("_open_level", 2)
	track.set("_field_capacity", karts_per_track)
	for sim: RaceSimulator in sims:
		var classes: Array = []
		for class_data in track.vehicle_classes:
			if track.call("_simulator_for_class", class_data.class_id) == sim:
				classes.append(class_data.class_id)
		for index in range(karts_per_track):
			track.call("_queue_pit_spawn", classes[index % classes.size()])
	Engine.time_scale = 6.0
	var purchases: Array = [[1], [2], [1], [3], [2]]
	var elapsed: float = 0.0
	var since: Dictionary = {}
	var reported: Dictionary = {}
	var stops: int = 0
	var was_stop: Dictionary = {}
	while elapsed < RUN_SECONDS:
		await get_tree().process_frame
		var step: float = minf(get_process_delta_time(), RaceSimulator.MAX_STEPS_PER_FRAME * RaceSimulator.FIXED_DT)
		if int(elapsed / 100.0) != int((elapsed + step) / 100.0):
			print("STUCK progress t=%.0f stops=%d stuck=%d" % [elapsed, stops, reported.size()])
		elapsed += step
		if not purchases.is_empty() and elapsed > UPGRADE_INTERVAL * float(6 - purchases.size()):
			var bought: int = purchases.pop_front()[0]
			for sim: RaceSimulator in sims:
				if bought == 3:
					sim.add_multi_bays(1)
				else:
					sim.add_pit_bays(bought, 1)
			print("STUCK t=%.0f bought %d" % [elapsed, bought])
		for sim: RaceSimulator in sims:
			for kart in sim.karts:
				if randf() < step / 45.0:
					if randf() < 0.6:
						kart.fuel = minf(kart.fuel, 20.0)
					if randf() < 0.6:
						kart.tyre_condition = minf(kart.tyre_condition, 30.0)
		for i in range(sims.size()):
			var sim: RaceSimulator = sims[i]
			for kart in sim.karts:
				var in_pit: bool = kart.state == GameEnums.GuideState.PIT_ENTRY or kart.state == GameEnums.GuideState.PIT_STOP or kart.state == GameEnums.GuideState.PIT_EXIT
				if was_stop.get(kart, false) and kart.state == GameEnums.GuideState.PIT_EXIT:
					stops += 1
				was_stop[kart] = kart.state == GameEnums.GuideState.PIT_STOP
				var signature: Array = [kart.state, sim._pit_slot_of.get(kart, -1), kart.pit_services_done]
				if not in_pit or since.get(kart, [null])[0] != signature:
					since[kart] = [signature, elapsed]
					continue
				if elapsed - float(since[kart][1]) > STUCK_SECONDS and not reported.has(kart):
					reported[kart] = true
					_report(sim, i, kart, elapsed)
	Engine.time_scale = 1.0
	print("STUCK done stops=%d stuck=%d" % [stops, reported.size()])
	get_tree().quit()


func _report(sim: RaceSimulator, index: int, kart: Kart, elapsed: float) -> void:
	var slot: int = int(sim._pit_slot_of.get(kart, -1))
	print("STUCK t=%.0f track%d state=%d slot=%d order=%d need=%d done=%d job=%s stop=%.1f guide=%.1f body=%.1f speed=%.1f lat=%.1f" % [elapsed, index, kart.state, slot, sim._pit_order.find(kart), kart.pit_services_needed, kart.pit_services_done, str(sim._pit_jobs.get(kart, {})), sim._pit.pit_stop_lane(kart), sim.lane_d(kart.distance_along_track), sim.lane_d(kart.body_distance_along_track), kart.velocity.length(), kart.lateral_offset])
	var boxes: Array = []
	for box in range(sim._pit.boxes_per_service() * 2):
		var holder: String = "-"
		for other in sim._pit_slot_of.keys():
			if int(sim._pit_slot_of[other]) == box:
				holder = "state%d" % other.state
		boxes.append("%d:%d:%s" % [box, sim._pit.box_services(box), holder])
	print("STUCK    boxes[slot:offers:holder]=", boxes)
	for other in sim._pit_slot_of.keys():
		print("STUCK    kart=%d state=%d slot=%d order=%d need=%d done=%d job=%s guide=%.0f body=%.0f speed=%.1f lat=%.0f fuel=%.0f" % [sim.karts.find(other), other.state, sim._pit_slot_of[other], sim._pit_order.find(other), other.pit_services_needed, other.pit_services_done, str(sim._pit_jobs.get(other, {})), sim.lane_d(other.distance_along_track), sim.lane_d(other.body_distance_along_track), other.velocity.length(), other.lateral_offset, other.fuel])
