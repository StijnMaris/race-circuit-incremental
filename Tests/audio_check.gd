extends Node

const WATCHDOG_SECONDS: float = 150.0
const RACE_SECONDS: float = 60.0
const KART_COUNT: int = 20
const CUE_NAMES: Array[String] = ["ui_hover", "ui_click", "upgrade_bought", "lap_payout", "overtake", "perfect_pit", "bump", "spin", "off_track"]

var _event_counts: Dictionary[String, int] = {}
var _played_counts: Dictionary[String, int] = {}
var _audio: AudioManager


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().create_timer(WATCHDOG_SECONDS, true, false, true).timeout.connect(func() -> void:
		print("AUDIO FAIL: watchdog timeout")
		get_tree().quit(1)
	)
	call_deferred("_run")


func _run() -> void:
	var main: Node = (load("res://Scenes/main.tscn") as PackedScene).instantiate()
	add_child(main)
	await get_tree().process_frame
	_audio = main.get_node("AudioManager") as AudioManager
	_audio.CuePlayed.connect(_on_cue_played)
	var music: AudioStreamPlayer = _audio.music_player
	print("AUDIO setup music_playing=%s music_bus=%s music_file=%s music_loop=%s sfx_bus_index=%d" % [music.playing, music.bus, music.stream.resource_path.get_file(), music.stream.get("loop"), AudioServer.get_bus_index("SFX")])

	var settings_button: Button = main.get_node("MainViewUI/SettingsButton") as Button
	settings_button.mouse_entered.emit()
	settings_button.pressed.emit()
	var boost_button: BaseButton = main.get_node("Track/TextureButton") as BaseButton
	await get_tree().create_timer(0.2).timeout
	boost_button.pressed.emit()
	print("AUDIO buttons played=%s (expect one hover, one click)" % [_played_counts])

	(main.get_node("SettingsMenu") as CanvasItem).visible = false
	(main.get_node("MainMenu") as CanvasItem).visible = false
	get_tree().paused = false
	_check_all_cues_have_streams()
	_check_garage_mutes_race()
	_check_rare_cues()

	GameEvents.LapCompleted.connect(func(_kart: Node2D) -> void: _count("lap_payout"))
	GameEvents.PassBonusPaid.connect(func(_a: Node2D, _b: Node2D, _amount: int) -> void: _count("overtake"))
	GameEvents.VehicleBumped.connect(func(_a: Node2D, _b: Node2D) -> void: _count("bump"))
	GameEvents.VehicleSpun.connect(func(_kart: Node2D, _chain: bool) -> void: _count("spin"))
	GameEvents.VehicleWentOffTrack.connect(func(_kart: Node2D) -> void: _count("off_track"))
	GameEvents.IncreaseFieldCapacity.emit(KART_COUNT)
	GameEvents.IncreaseCarAmount.emit(KART_COUNT)
	main.get_node("Track").get("simulator").set("time_scale", 4.0)
	await get_tree().create_timer(30.0).timeout
	_event_counts.clear()
	_played_counts.clear()
	await get_tree().create_timer(RACE_SECONDS).timeout
	var simulator: Node = main.get_node("Track").get("simulator")
	print("AUDIO race karts=%d seconds=%d events=%s played=%s" % [(simulator.get("karts") as Array).size(), int(RACE_SECONDS), _event_counts, _played_counts])
	print("AUDIO music_still_playing=%s" % music.playing)
	get_tree().quit()


func _check_all_cues_have_streams() -> void:
	for cue_name in CUE_NAMES:
		var cue: SoundCue = _audio.get(cue_name) as SoundCue
		if cue == null or cue.stream == null:
			print("AUDIO FAIL: no sound file on cue %s" % cue_name)


func _check_garage_mutes_race() -> void:
	_played_counts.clear()
	GameEvents.UpgradesMenuVisibilityChanged.emit(true)
	GameEvents.VehicleBumped.emit(null, null)
	GameEvents.UpgradesMenuVisibilityChanged.emit(false)
	var muted: bool = not _played_counts.has("bump")
	GameEvents.VehicleBumped.emit(null, null)
	GameEvents.VehicleBumped.emit(null, null)
	print("AUDIO garage_mutes_race=%s repeat_limited=%s" % [muted, _played_counts.get("bump", 0) == 1])


func _check_rare_cues() -> void:
	_played_counts.clear()
	var database: UpgradeDatabase = load("res://Resources/UpgradeDatabase.tres") as UpgradeDatabase
	for upgrade in database.upgrades:
		if String(upgrade.saveID) == "BasePayStep":
			GameEvents.CheatAddCurrency.emit(upgrade.baseCost)
			GameEvents.UpgradeRequested.emit(upgrade)
	GameEvents.VehicleWentOffTrack.emit(null)
	GameEvents.PitTapResolved.emit(null, false)
	var miss_silent: bool = not _played_counts.has("perfect_pit")
	GameEvents.PitTapResolved.emit(null, true)
	print("AUDIO rare played=%s miss_silent=%s (expect upgrade_bought, off_track, perfect_pit)" % [_played_counts, miss_silent])


func _on_cue_played(cue: SoundCue) -> void:
	for cue_name in CUE_NAMES:
		if _audio.get(cue_name) == cue:
			_played_counts[cue_name] = _played_counts.get(cue_name, 0) + 1


func _count(cue_name: String) -> void:
	_event_counts[cue_name] = _event_counts.get(cue_name, 0) + 1
