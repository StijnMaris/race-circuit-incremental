extends Control

signal LapComplete(Laps : int)

@export var trackPathFollow2D: PathFollow2D
var currentCarSpeed = 0.01
var desiredCarSpeed = 0.01
var progressRatio : float = 0

var speedBoostTween: Tween
var speedBoostTimer: Timer
var isBoosted: bool

@export var configData : ConfigData

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	speedBoostTimer = Timer.new()
	speedBoostTimer.one_shot = true
	speedBoostTimer.timeout.connect(OnBoostEnd)
	add_child(speedBoostTimer)


# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(delta: float) -> void:
	progressRatio += delta * currentCarSpeed
	
	while progressRatio >= 1 :
		progressRatio -= 1
		LapComplete.emit(1)
	
	trackPathFollow2D.progress_ratio = progressRatio

func OnTextureButtonPressed() -> void:
	prints("Track Button Pressed")
	
	BoostCarSpeed(configData.baseCarBoostMultiplier, configData.baseCarBoostTime)

func BoostCarSpeed(boostMultiplier : float, boostDuration : float) -> void:
	if !isBoosted:
		isBoosted = true
		SetDesiredCarSpeed(configData.baseCarSpeed * boostMultiplier)
	
	speedBoostTimer.start(boostDuration)

func OnBoostEnd() -> void:
	isBoosted = false
	
	SetDesiredCarSpeed(configData.baseCarSpeed)

func SetDesiredCarSpeed(newCarSpeed : float):
	desiredCarSpeed = newCarSpeed
	
	if speedBoostTween:
		speedBoostTween.kill() # stop any in-progress tween cleanly
	speedBoostTween = create_tween()
	speedBoostTween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)   # gives that smoothstep-like ease in/out
	speedBoostTween.tween_property(self, "currentCarSpeed", desiredCarSpeed, configData.baseCarAccelerationTime)
