extends Control

# Settings screen: display mode, window size, vsync and the Master / Music /
# SFX volumes. Every change is applied to DisplayServer / AudioServer straight
# away and saved to user://settings.cfg; _ready() re-applies the saved file.
# The race keeps running behind this panel (no pause).

const SETTINGS_PATH: String = "user://settings.cfg"
const SECTION: String = "settings"

const KEY_DISPLAY_MODE: String = "display_mode"
const KEY_WINDOW_SIZE: String = "window_size"
const KEY_VSYNC: String = "vsync"
const KEY_MASTER_VOLUME: String = "master_volume"
const KEY_MUSIC_VOLUME: String = "music_volume"
const KEY_SFX_VOLUME: String = "sfx_volume"

# OptionButton index order for the display mode dropdown.
const MODE_WINDOWED: int = 0
const MODE_FULLSCREEN: int = 1
const MODE_BORDERLESS: int = 2
const DISPLAY_MODE_COUNT: int = 3
const DISPLAY_MODE_LABELS: Array[String] = ["Windowed", "Fullscreen", "Borderless fullscreen"]

const WINDOW_SIZES: Array[Vector2i] = [
	Vector2i(1280, 720),
	Vector2i(1600, 900),
	Vector2i(1920, 1080),
	Vector2i(2560, 1440),
]

const DEFAULT_DISPLAY_MODE: int = MODE_WINDOWED
const DEFAULT_WINDOW_SIZE: Vector2i = Vector2i(1920, 1080)
const DEFAULT_VSYNC: bool = true
const DEFAULT_MASTER_VOLUME: float = 100.0
const DEFAULT_MUSIC_VOLUME: float = 100.0
const DEFAULT_SFX_VOLUME: float = 100.0

# Buses the game expects to exist. The project has no audio yet, so they are
# created at runtime (sending to Master) for future music/SFX to plug into.
const MASTER_BUS: String = "Master"
const MUSIC_BUS: String = "Music"
const SFX_BUS: String = "SFX"

@export var display_mode_option: OptionButton
@export var window_size_option: OptionButton
@export var vsync_check: CheckBox
@export var master_slider: HSlider
@export var master_value_label: Label
@export var music_slider: HSlider
@export var music_value_label: Label
@export var sfx_slider: HSlider
@export var sfx_value_label: Label
@export var reset_button: Button
@export var close_button: Button

var _is_loading: bool = false

func _ready() -> void:
	_ensure_audio_buses()
	_populate_options()
	if close_button != null:
		close_button.pressed.connect(hide)
	if reset_button != null:
		reset_button.pressed.connect(OnResetPressed)
	if display_mode_option != null:
		display_mode_option.item_selected.connect(_on_display_mode_selected)
	if window_size_option != null:
		window_size_option.item_selected.connect(_on_window_size_selected)
	if vsync_check != null:
		vsync_check.toggled.connect(_on_vsync_toggled)
	if master_slider != null:
		master_slider.value_changed.connect(_on_master_volume_changed)
	if music_slider != null:
		music_slider.value_changed.connect(_on_music_volume_changed)
	if sfx_slider != null:
		sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	_load_and_apply()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_cancel"):
		hide()
		get_viewport().set_input_as_handled()

func _window_mode_for_index(index: int) -> int:
	match index:
		MODE_FULLSCREEN:
			return DisplayServer.WINDOW_MODE_FULLSCREEN
		MODE_BORDERLESS:
			return DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
		_:
			return DisplayServer.WINDOW_MODE_WINDOWED

func _default_window_size_index() -> int:
	var index: int = WINDOW_SIZES.find(DEFAULT_WINDOW_SIZE)
	return maxi(index, 0)

func _populate_options() -> void:
	if display_mode_option != null and display_mode_option.item_count == 0:
		for label in DISPLAY_MODE_LABELS:
			display_mode_option.add_item(label)
		display_mode_option.select(DEFAULT_DISPLAY_MODE)
	if window_size_option != null and window_size_option.item_count == 0:
		for window_size in WINDOW_SIZES:
			window_size_option.add_item("%dx%d" % [window_size.x, window_size.y])
		window_size_option.select(_default_window_size_index())

# --- Persistence -----------------------------------------------------------

func _read_settings() -> Dictionary:
	var defaults: Dictionary = {
		"display_mode": DEFAULT_DISPLAY_MODE,
		"window_size_index": _default_window_size_index(),
		"vsync": DEFAULT_VSYNC,
		"master_volume": DEFAULT_MASTER_VOLUME,
		"music_volume": DEFAULT_MUSIC_VOLUME,
		"sfx_volume": DEFAULT_SFX_VOLUME,
	}
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return defaults
	defaults["display_mode"] = clampi(int(config.get_value(SECTION, KEY_DISPLAY_MODE, DEFAULT_DISPLAY_MODE)), 0, DISPLAY_MODE_COUNT - 1)
	var saved_size: Variant = config.get_value(SECTION, KEY_WINDOW_SIZE, DEFAULT_WINDOW_SIZE)
	if saved_size is Vector2i:
		var saved_vector: Vector2i = saved_size
		var size_index: int = WINDOW_SIZES.find(saved_vector)
		if size_index >= 0:
			defaults["window_size_index"] = size_index
	defaults["vsync"] = bool(config.get_value(SECTION, KEY_VSYNC, DEFAULT_VSYNC))
	defaults["master_volume"] = clampf(float(config.get_value(SECTION, KEY_MASTER_VOLUME, DEFAULT_MASTER_VOLUME)), 0.0, 100.0)
	defaults["music_volume"] = clampf(float(config.get_value(SECTION, KEY_MUSIC_VOLUME, DEFAULT_MUSIC_VOLUME)), 0.0, 100.0)
	defaults["sfx_volume"] = clampf(float(config.get_value(SECTION, KEY_SFX_VOLUME, DEFAULT_SFX_VOLUME)), 0.0, 100.0)
	return defaults

func _save_settings() -> void:
	if display_mode_option == null or window_size_option == null or vsync_check == null:
		return
	if master_slider == null or music_slider == null or sfx_slider == null:
		return
	var config := ConfigFile.new()
	config.set_value(SECTION, KEY_DISPLAY_MODE, display_mode_option.selected)
	config.set_value(SECTION, KEY_WINDOW_SIZE, WINDOW_SIZES[clampi(window_size_option.selected, 0, WINDOW_SIZES.size() - 1)])
	config.set_value(SECTION, KEY_VSYNC, vsync_check.button_pressed)
	config.set_value(SECTION, KEY_MASTER_VOLUME, master_slider.value)
	config.set_value(SECTION, KEY_MUSIC_VOLUME, music_slider.value)
	config.set_value(SECTION, KEY_SFX_VOLUME, sfx_slider.value)
	var err: Error = config.save(SETTINGS_PATH)
	if err != OK:
		push_warning("SettingsMenu: could not save %s (error %d)" % [SETTINGS_PATH, err])

func _load_and_apply() -> void:
	var loaded: Dictionary = _read_settings()
	var mode_index: int = int(loaded["display_mode"])
	var size_index: int = int(loaded["window_size_index"])
	var vsync_enabled: bool = bool(loaded["vsync"])
	var master_volume: float = float(loaded["master_volume"])
	var music_volume: float = float(loaded["music_volume"])
	var sfx_volume: float = float(loaded["sfx_volume"])

	# Set the UI without saving the loaded values straight back to disk.
	_is_loading = true
	if display_mode_option != null:
		display_mode_option.select(mode_index)
	if window_size_option != null:
		window_size_option.select(size_index)
	if vsync_check != null:
		vsync_check.button_pressed = vsync_enabled
	if master_slider != null:
		master_slider.value = master_volume
	if music_slider != null:
		music_slider.value = music_volume
	if sfx_slider != null:
		sfx_slider.value = sfx_volume
	_is_loading = false

	_apply_display_mode(mode_index)
	_apply_window_size(WINDOW_SIZES[clampi(size_index, 0, WINDOW_SIZES.size() - 1)])
	_apply_vsync(vsync_enabled)
	_update_volume_labels()
	_apply_bus_volume(MASTER_BUS, master_volume)
	_apply_bus_volume(MUSIC_BUS, music_volume)
	_apply_bus_volume(SFX_BUS, sfx_volume)

# --- Applying values -------------------------------------------------------

func _apply_display_mode(mode_index: int) -> void:
	var safe_index: int = clampi(mode_index, 0, DISPLAY_MODE_COUNT - 1)
	var windowed: bool = safe_index == MODE_WINDOWED
	if window_size_option != null:
		window_size_option.disabled = not windowed
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_mode(_window_mode_for_index(safe_index))

func _apply_window_size(window_size: Vector2i) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if DisplayServer.window_get_mode() != DisplayServer.WINDOW_MODE_WINDOWED:
		return
	DisplayServer.window_set_size(window_size)

func _apply_vsync(enabled: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if enabled else DisplayServer.VSYNC_DISABLED)

# Adds the Music and SFX buses when the project does not already define them,
# so AudioServer volume changes here actually drive real buses.
func _ensure_audio_buses() -> void:
	var required_buses: Array[String] = [MUSIC_BUS, SFX_BUS]
	for bus_name in required_buses:
		if AudioServer.get_bus_index(bus_name) != -1:
			continue
		var bus_index: int = AudioServer.bus_count
		AudioServer.add_bus(bus_index)
		AudioServer.set_bus_name(bus_index, bus_name)
		AudioServer.set_bus_send(bus_index, MASTER_BUS)

func _apply_bus_volume(bus_name: String, volume: float) -> void:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	if bus_index == -1:
		return
	var clamped: float = clampf(volume, 0.0, 100.0)
	if clamped <= 0.0:
		AudioServer.set_bus_mute(bus_index, true)
	else:
		AudioServer.set_bus_mute(bus_index, false)
		AudioServer.set_bus_volume_db(bus_index, linear_to_db(clamped / 100.0))

func _update_volume_labels() -> void:
	if master_value_label != null and master_slider != null:
		master_value_label.set_text("%d%%" % int(round(master_slider.value)))
	if music_value_label != null and music_slider != null:
		music_value_label.set_text("%d%%" % int(round(music_slider.value)))
	if sfx_value_label != null and sfx_slider != null:
		sfx_value_label.set_text("%d%%" % int(round(sfx_slider.value)))

# --- Control handlers ------------------------------------------------------

func _on_display_mode_selected(index: int) -> void:
	_apply_display_mode(index)
	if index == MODE_WINDOWED and window_size_option != null:
		# Leaving fullscreen: re-apply the chosen windowed resolution.
		var size_index: int = clampi(window_size_option.selected, 0, WINDOW_SIZES.size() - 1)
		_apply_window_size(WINDOW_SIZES[size_index])
	if not _is_loading:
		_save_settings()

func _on_window_size_selected(index: int) -> void:
	_apply_window_size(WINDOW_SIZES[clampi(index, 0, WINDOW_SIZES.size() - 1)])
	if not _is_loading:
		_save_settings()

func _on_vsync_toggled(enabled: bool) -> void:
	_apply_vsync(enabled)
	if not _is_loading:
		_save_settings()

func _on_master_volume_changed(value: float) -> void:
	if master_value_label != null:
		master_value_label.set_text("%d%%" % int(round(value)))
	_apply_bus_volume(MASTER_BUS, value)
	if not _is_loading:
		_save_settings()

func _on_music_volume_changed(value: float) -> void:
	if music_value_label != null:
		music_value_label.set_text("%d%%" % int(round(value)))
	_apply_bus_volume(MUSIC_BUS, value)
	if not _is_loading:
		_save_settings()

func _on_sfx_volume_changed(value: float) -> void:
	if sfx_value_label != null:
		sfx_value_label.set_text("%d%%" % int(round(value)))
	_apply_bus_volume(SFX_BUS, value)
	if not _is_loading:
		_save_settings()

func OnResetPressed() -> void:
	_is_loading = true
	if display_mode_option != null:
		display_mode_option.select(DEFAULT_DISPLAY_MODE)
	if window_size_option != null:
		window_size_option.select(_default_window_size_index())
	if vsync_check != null:
		vsync_check.button_pressed = DEFAULT_VSYNC
	if master_slider != null:
		master_slider.value = DEFAULT_MASTER_VOLUME
	if music_slider != null:
		music_slider.value = DEFAULT_MUSIC_VOLUME
	if sfx_slider != null:
		sfx_slider.value = DEFAULT_SFX_VOLUME
	_is_loading = false
	_apply_display_mode(DEFAULT_DISPLAY_MODE)
	_apply_window_size(DEFAULT_WINDOW_SIZE)
	_apply_vsync(DEFAULT_VSYNC)
	_update_volume_labels()
	_apply_bus_volume(MASTER_BUS, DEFAULT_MASTER_VOLUME)
	_apply_bus_volume(MUSIC_BUS, DEFAULT_MUSIC_VOLUME)
	_apply_bus_volume(SFX_BUS, DEFAULT_SFX_VOLUME)
	_save_settings()
