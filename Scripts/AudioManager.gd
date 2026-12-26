class_name AudioManager extends Node

signal CuePlayed(cue: SoundCue)

const SFX_BUS: StringName = &"SFX"
const SILENT_GROUP: StringName = &"silent_ui"
const PLAYER_COUNT: int = 10

@export var music_player: AudioStreamPlayer

@export_group("UI and money")
@export var ui_hover: SoundCue
@export var ui_click: SoundCue
@export var upgrade_bought: SoundCue
@export var lap_payout: SoundCue

@export_group("Race")
@export var overtake: SoundCue
@export var perfect_pit: SoundCue
@export var bump: SoundCue
@export var spin: SoundCue
@export var off_track: SoundCue

var _players: Array[AudioStreamPlayer] = []
var _last_played_msec: Dictionary[SoundCue, int] = {}
var _garage_open: bool = false
# Own generator: the global randf() drives the race, so using it here would change race results.
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _enter_tree() -> void:
	get_tree().node_added.connect(_on_node_added)


func _exit_tree() -> void:
	get_tree().node_added.disconnect(_on_node_added)


func _ready() -> void:
	for index in range(PLAYER_COUNT):
		var player: AudioStreamPlayer = AudioStreamPlayer.new()
		player.bus = SFX_BUS
		add_child(player)
		_players.append(player)
	GameEvents.UpgradePurchased.connect(_on_upgrade_purchased)
	GameEvents.LapCompleted.connect(_on_lap_completed)
	GameEvents.UpgradesMenuVisibilityChanged.connect(_on_upgrades_menu_visibility_changed)
	GameEvents.PassBonusPaid.connect(_on_pass_bonus_paid)
	GameEvents.PitTapResolved.connect(_on_pit_tap_resolved)
	GameEvents.VehicleBumped.connect(_on_vehicle_bumped)
	GameEvents.VehicleSpun.connect(_on_vehicle_spun)
	GameEvents.VehicleWentOffTrack.connect(_on_vehicle_went_off_track)
	if music_player != null:
		music_player.finished.connect(music_player.play)
		# Deferred so SettingsMenu has muted its buses first; playing now is audible while the scene loads.
		music_player.play.call_deferred()


func play_cue(cue: SoundCue) -> void:
	if cue == null or cue.stream == null:
		return
	var now: int = Time.get_ticks_msec()
	if _last_played_msec.has(cue) and now - _last_played_msec[cue] < int(cue.min_interval * 1000.0):
		return
	var player: AudioStreamPlayer = _free_player()
	if player == null:
		return
	_last_played_msec[cue] = now
	player.stream = cue.stream
	player.volume_db = cue.volume_db
	player.pitch_scale = 1.0 + _random.randf_range(-cue.pitch_variation, cue.pitch_variation)
	player.play()
	CuePlayed.emit(cue)


func _play_race_cue(cue: SoundCue) -> void:
	if not _garage_open:
		play_cue(cue)


func _free_player() -> AudioStreamPlayer:
	for player in _players:
		if not player.playing:
			return player
	return null


func _on_node_added(node: Node) -> void:
	var button: BaseButton = node as BaseButton
	if button == null or button.is_in_group(SILENT_GROUP):
		return
	var hovered: Callable = _on_button_hovered.bind(button)
	if button.mouse_entered.is_connected(hovered):
		return
	button.mouse_entered.connect(hovered)
	button.pressed.connect(play_cue.bind(ui_click))


func _on_button_hovered(button: BaseButton) -> void:
	if not button.disabled:
		play_cue(ui_hover)


func _on_upgrade_purchased(_upgrade_data: UpgradeData) -> void:
	play_cue(upgrade_bought)


func _on_lap_completed(_vehicle: Node2D) -> void:
	play_cue(lap_payout)


func _on_upgrades_menu_visibility_changed(is_open: bool) -> void:
	_garage_open = is_open


func _on_pass_bonus_paid(_passing_vehicle: Node2D, _passed_vehicle: Node2D, _amount: int) -> void:
	_play_race_cue(overtake)


func _on_pit_tap_resolved(_vehicle: Node2D, perfect: bool) -> void:
	if perfect:
		_play_race_cue(perfect_pit)


func _on_vehicle_bumped(_vehicle_a: Node2D, _vehicle_b: Node2D) -> void:
	_play_race_cue(bump)


func _on_vehicle_spun(_vehicle: Node2D, _is_chain_reaction: bool) -> void:
	_play_race_cue(spin)


func _on_vehicle_went_off_track(_vehicle: Node2D) -> void:
	_play_race_cue(off_track)
