class_name SoundCue extends Resource

@export var stream: AudioStream
@export_range(-40.0, 6.0, 0.5, "suffix:dB") var volume_db: float = -10.0
@export_range(0.0, 0.5, 0.01) var pitch_variation: float = 0.0
@export_range(0.0, 5.0, 0.01, "suffix:s") var min_interval: float = 0.05
