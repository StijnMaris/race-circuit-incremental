extends Node

const KART_COUNT: int = 6
const ROUND_SECONDS: float = 200.0

var _sims: Array = []
var _wrong: int = 0
var _services: Dictionary = {}


func _ready() -> void:
	get_tree().create_timer(280.0, true, false, true).timeout.connect(func() -> void:
		print("PITBOX WATCHDOG TIMEOUT")
		get_tree().quit()
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	main.find_child("Track", true, false).set("force_nested_tracks", true)
	add_child(main)
	await get_tree().process_frame
	get_tree().paused = false
	var menu: Node = main.find_child("MainMenu", true, false)
	if menu is CanvasItem:
		(menu as CanvasItem).visible = false
	var track: Node = main.find_child("Track", true, false)
	_sims = track.call("_simulators")
	track.set("_open_level", 2)
	track.set("_field_capacity", KART_COUNT)
	for sim: RaceSimulator in _sims:
		sim.set_mistakes_enabled(false)
	await _round(track, "start_bays")
	for sim: RaceSimulator in _sims:
		sim.add_pit_bays(RaceSimulator.PIT_SERVICE_FUEL, 2)
		sim.add_pit_bays(RaceSimulator.PIT_SERVICE_TYRES, 2)
		sim.add_multi_bays(1)
	await _round(track, "all_bays")
	print("PITBOX wrong_box_services=", _wrong)
	get_tree().quit()


func _round(track: Node, label: String) -> void:
	for sim: RaceSimulator in _sims:
		for kart in sim.karts:
			kart.fuel = 12.0
			kart.tyre_condition = 20.0
	var classes: Array = [&""]
	for class_data in track.vehicle_classes:
		classes.append(class_data.class_id)
	for sim: RaceSimulator in _sims:
		var wanted: int = KART_COUNT - sim.karts.size()
		for class_id in classes:
			if wanted > 0 and track.call("_simulator_for_class", class_id) == sim:
				for index in range(wanted):
					track.call("_queue_pit_spawn", class_id)
				wanted = 0
	Engine.time_scale = 6.0
	var elapsed: float = 0.0
	var forced: bool = false
	var was_busy: Dictionary = {}
	var stops: Dictionary = {}
	var states: Dictionary = {}
	while elapsed < ROUND_SECONDS:
		await get_tree().physics_frame
		elapsed += get_physics_process_delta_time()
		if not forced and elapsed > 30.0:
			forced = true
			for sim: RaceSimulator in _sims:
				for kart in sim.karts:
					kart.fuel = 12.0
					kart.tyre_condition = 20.0
		for i in range(_sims.size()):
			var sim: RaceSimulator = _sims[i]
			for kart in sim.karts:
				var busy: int = 0
				for bit in [RaceSimulator.PIT_SERVICE_FUEL, RaceSimulator.PIT_SERVICE_TYRES]:
					if sim.is_pit_service_active(kart, bit):
						busy |= bit
				if busy != 0 and int(was_busy.get(kart, 0)) == 0:
					var slot: int = sim._pit._pit_slot(kart)
					var offered: int = sim._pit.box_services(slot)
					if (busy & offered) != busy:
						_wrong += 1
					var key: String = "track%d box%d does%d" % [i, slot + 1, busy]
					_services[key] = int(_services.get(key, 0)) + 1
				was_busy[kart] = busy
				if states.get(kart, 0) == GameEnums.GuideState.PIT_STOP and kart.state == GameEnums.GuideState.PIT_EXIT:
					stops[i] = int(stops.get(i, 0)) + 1
				states[kart] = kart.state
	Engine.time_scale = 1.0
	for i in range(_sims.size()):
		var sim: RaceSimulator = _sims[i]
		var stuck: int = 0
		for kart in sim.karts:
			if kart.fuel < 5.0:
				stuck += 1
		print("PITBOX %s track%d per_service=%d capacity=%d karts=%d stops=%d in_pit_now=%d empty_karts=%d" % [label, i, sim._pit.boxes_per_service(), sim._pit.pit_capacity(), sim.karts.size(), int(stops.get(i, 0)), sim._pit_order.size(), stuck])
	var keys: Array = _services.keys()
	keys.sort()
	for key in keys:
		print("PITBOX %s %s x%d" % [label, key, _services[key]])
	_services.clear()
