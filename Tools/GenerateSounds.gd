extends SceneTree

enum Wave { NOISE, SINE }

const MIX_RATE: int = 22050
const OUTPUT_DIR: String = "res://Content/Audio/"
const PEAK: float = 0.8
const ATTACK_SECONDS: float = 0.002
const RELEASE_SECONDS: float = 0.006

var _buffer: PackedFloat32Array = PackedFloat32Array()
var _random: RandomNumberGenerator = RandomNumberGenerator.new()


func _initialize() -> void:
	_random.seed = 7
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUTPUT_DIR))
	_make_ui_sounds()
	_make_race_sounds()
	quit()


func _make_ui_sounds() -> void:
	_begin(0.04)
	_tone(0.0, 0.035, 520.0, 460.0, 1.0, Wave.SINE, 5.0, 0.006)
	_save("ui_hover")

	_begin(0.08)
	_tone(0.0, 0.02, 9000.0, 9000.0, 0.5, Wave.NOISE)
	_low_pass(1500.0)
	_tone(0.0, 0.07, 340.0, 220.0, 0.6, Wave.SINE, 5.0, 0.004)
	_save("ui_click")

	_begin(0.9)
	_chime([67, 74], 0.09, 0.75)
	_save("upgrade_bought")

	_begin(0.25)
	_tone(0.0, 0.24, _hz(74), _hz(74), 1.0, Wave.SINE, 5.0, 0.01)
	_save("lap_payout")


func _make_race_sounds() -> void:
	_begin(0.4)
	_tone(0.0, 0.38, 11000.0, 11000.0, 1.0, Wave.NOISE, 2.5, 0.12)
	_low_pass(900.0)
	_low_pass(900.0)
	_save("overtake")

	_begin(1.2)
	_chime([72, 79, 84], 0.1, 0.95)
	_save("perfect_pit")

	_begin(0.22)
	_tone(0.0, 0.08, 9000.0, 9000.0, 0.8, Wave.NOISE)
	_low_pass(500.0)
	_tone(0.0, 0.2, 120.0, 60.0, 0.7, Wave.SINE, 4.0, 0.004)
	_save("bump")

	_begin(0.7)
	_tone(0.0, 0.65, 11000.0, 11000.0, 1.0, Wave.NOISE, 2.5, 0.08)
	_low_pass(1300.0)
	_low_pass(1300.0)
	_tone(0.0, 0.5, 560.0, 380.0, 0.06, Wave.SINE, 2.0, 0.08)
	_save("spin")

	_begin(0.5)
	_tone(0.0, 0.48, 11000.0, 11000.0, 1.0, Wave.NOISE, 2.5, 0.05)
	_low_pass(450.0)
	_low_pass(450.0)
	_save("off_track")


func _chime(notes: Array[int], spacing: float, ring_seconds: float) -> void:
	for index in range(notes.size()):
		var pitch: float = _hz(notes[index])
		var start: float = float(index) * spacing
		_tone(start, ring_seconds, pitch, pitch, 0.6, Wave.SINE, 5.0, 0.012)
		_tone(start, ring_seconds * 0.4, pitch * 2.0, pitch * 2.0, 0.1, Wave.SINE, 6.0, 0.012)


func _hz(midi_note: int) -> float:
	return 440.0 * pow(2.0, float(midi_note - 69) / 12.0)


func _begin(seconds: float) -> void:
	_buffer = PackedFloat32Array()
	_buffer.resize(roundi(seconds * MIX_RATE))


func _tone(start: float, seconds: float, from_hz: float, to_hz: float, volume: float, wave: Wave, decay: float = 4.0, attack_seconds: float = ATTACK_SECONDS) -> void:
	var first: int = roundi(start * MIX_RATE)
	var count: int = roundi(seconds * MIX_RATE)
	var size: int = _buffer.size()
	var phase: float = 0.0
	var held_noise: float = _random.randf_range(-1.0, 1.0)
	for index in range(count):
		var progress: float = float(index) / float(count)
		phase += lerpf(from_hz, to_hz, progress) / MIX_RATE
		if phase >= 1.0:
			phase = fmod(phase, 1.0)
			held_noise = _random.randf_range(-1.0, 1.0)
		var sample: float = sin(phase * TAU) if wave == Wave.SINE else held_noise
		var attack: float = minf(1.0, float(index) / (attack_seconds * MIX_RATE))
		var release: float = minf(1.0, float(count - index) / (RELEASE_SECONDS * MIX_RATE))
		_buffer[(first + index) % size] += sample * volume * attack * release * exp(-decay * progress)


func _low_pass(cutoff_hz: float) -> void:
	var weight: float = 1.0 - exp(-TAU * cutoff_hz / MIX_RATE)
	var value: float = 0.0
	for index in range(_buffer.size()):
		value += (_buffer[index] - value) * weight
		_buffer[index] = value


func _save(file_name: String) -> void:
	var loudest: float = 0.0001
	for sample in _buffer:
		loudest = maxf(loudest, absf(sample))
	var data: PackedByteArray = PackedByteArray()
	data.resize(_buffer.size() * 2)
	for index in range(_buffer.size()):
		data.encode_s16(index * 2, roundi(_buffer[index] / loudest * PEAK * 32767.0))
	var stream: AudioStreamWAV = AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = MIX_RATE
	stream.data = data
	var error: Error = stream.save_to_wav(OUTPUT_DIR + file_name + ".wav")
	print("SOUND %s seconds=%.2f error=%d" % [file_name, stream.get_length(), error])
