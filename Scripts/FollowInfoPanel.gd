class_name FollowInfoPanel
extends PanelContainer

const LOW_GAUGE_PERCENT: float = 25.0
const LOW_GAUGE_COLOR: Color = Color(0.9, 0.07, 0.1)
const OK_GAUGE_COLOR: Color = Color(0.97, 0.97, 0.97)

@export var class_label: Label
@export var speed_label: Label
@export var laps_label: Label
@export var stint_label: Label
@export var driver_label: Label
@export var fuel_bar: ProgressBar
@export var tyre_bar: ProgressBar

var _target: Kart = null
var _suppressed: bool = false
var _low_fill: StyleBoxFlat = StyleBoxFlat.new()
var _ok_fill: StyleBoxFlat = StyleBoxFlat.new()

func _ready() -> void:
	_low_fill.bg_color = LOW_GAUGE_COLOR
	_ok_fill.bg_color = OK_GAUGE_COLOR
	for fill: StyleBoxFlat in [_low_fill, _ok_fill]:
		fill.skew = Vector2(0.2, 0.0)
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
	driver_label.text = _driver_text(_target)
	_set_gauge(fuel_bar, _target.fuel)
	_set_gauge(tyre_bar, _target.tyre_condition)

func _driver_text(kart: Kart) -> String:
	return "Corners  %+d%%\nThrottle  %+d%%\nLate braking  %+d%%\nTyre care  %+d%%\nSlipstream  %+d%%\nConsistency  %d%%\nAggression  %d%%\nWeight  %d kg\nForm  %+.1f%%" % [_percent(kart.corner_skill() - 1.0), _percent(kart.throttle_skill - 1.0), _percent(1.0 - kart.braking_point), _percent(kart.tyre_care - 1.0), _percent(kart.slipstream_skill - 1.0), _percent(kart.consistency), _percent(kart.aggression), roundi(kart.driver_weight), (kart.form_factor - 1.0) * 100.0]

func _percent(fraction: float) -> int:
	return roundi(fraction * 100.0)

func _speed_text(speed: float) -> String:
	return "-" if speed <= 0.0 else str(roundi(speed))

func _set_gauge(bar: ProgressBar, percent: float) -> void:
	bar.value = percent
	var low: bool = percent <= LOW_GAUGE_PERCENT
	if bar.has_meta("low") and bar.get_meta("low") == low:
		return
	bar.set_meta("low", low)
	bar.add_theme_stylebox_override("fill", _low_fill if low else _ok_fill)
