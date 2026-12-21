class_name FollowInfoPanel
extends PanelContainer

const LOW_GAUGE_PERCENT: float = 25.0
const LOW_GAUGE_COLOR: Color = Color(0.84, 0.16, 0.16)
const OK_GAUGE_COLOR: Color = Color(0.95, 0.79, 0.30)

@export var class_label: Label
@export var speed_label: Label
@export var laps_label: Label
@export var stint_label: Label
@export var fuel_bar: ProgressBar
@export var tyre_bar: ProgressBar

var _target: Kart = null
var _suppressed: bool = false
var _low_fill: StyleBoxFlat = StyleBoxFlat.new()
var _ok_fill: StyleBoxFlat = StyleBoxFlat.new()

func _ready() -> void:
	_low_fill.bg_color = LOW_GAUGE_COLOR
	_ok_fill.bg_color = OK_GAUGE_COLOR
	visible = false

func set_target(kart: Kart) -> void:
	_target = kart
	_refresh()

func set_suppressed(value: bool) -> void:
	_suppressed = value
	_refresh()

func _process(_delta: float) -> void:
	if visible:
		_refresh()

func _refresh() -> void:
	if _target == null or not is_instance_valid(_target):
		_target = null
		visible = false
		return
	visible = not _suppressed
	if not visible:
		return
	var vehicle_class: VehicleClassData = _target.vehicle_class
	class_label.text = vehicle_class.display_name if vehicle_class != null else "Kart"
	speed_label.text = "Speed  %d" % roundi(_target.velocity.length())
	laps_label.text = "Laps  %d" % _target.laps_completed
	stint_label.text = "Top  last %s / best %s\nCorner  last %s / best %s" % [_speed_text(_target.last_lap_top_speed), _speed_text(_target.stint_best_top_speed), _speed_text(_target.last_lap_corner_speed), _speed_text(_target.stint_best_corner_speed)]
	_set_gauge(fuel_bar, _target.fuel)
	_set_gauge(tyre_bar, _target.tyre_condition)

func _speed_text(speed: float) -> String:
	return "-" if speed <= 0.0 else str(roundi(speed))

func _set_gauge(bar: ProgressBar, percent: float) -> void:
	bar.value = percent
	var low: bool = percent <= LOW_GAUGE_PERCENT
	if bar.get_meta("low", null) == low:
		return
	bar.set_meta("low", low)
	bar.add_theme_stylebox_override("fill", _low_fill if low else _ok_fill)
