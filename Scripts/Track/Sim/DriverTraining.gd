class_name DriverTraining
extends RefCounted

var consistency_gap: float = 1.0
var weight_change: float = 0.0
var throttle_bonus: float = 0.0
var corner_speed: float = 1.0
var braking_point: float = 1.0
var slide_avoid: float = 0.0
var brake_error_avoid: float = 0.0
var chain_avoid: float = 0.0
var spin_time: float = 1.0
var slipstream_skill: float = 1.0
var aggression_gap: float = 1.0
var pass_reach: float = 1.0
var tow_gain: float = 1.0
var tyre_care: float = 1.0
var fuel_range: float = 1.0
var pit_speed: float = 1.0


func add(attribute: GameEnums.AttributeType, amount: float) -> void:
	match attribute:
		GameEnums.AttributeType.DRIVER_CONSISTENCY:
			consistency_gap *= 1.0 - amount
		GameEnums.AttributeType.DRIVER_WEIGHT:
			weight_change -= amount
		GameEnums.AttributeType.DRIVER_THROTTLE:
			throttle_bonus += amount
		GameEnums.AttributeType.DRIVER_CORNER_SPEED:
			corner_speed *= 1.0 + amount
		GameEnums.AttributeType.DRIVER_BRAKING_POINT:
			braking_point *= 1.0 - amount
		GameEnums.AttributeType.DRIVER_SLIDE_CONTROL:
			slide_avoid = 1.0 - (1.0 - slide_avoid) * (1.0 - amount)
		GameEnums.AttributeType.DRIVER_BRAKE_CONTROL:
			brake_error_avoid = 1.0 - (1.0 - brake_error_avoid) * (1.0 - amount)
		GameEnums.AttributeType.DRIVER_AWARENESS:
			chain_avoid = 1.0 - (1.0 - chain_avoid) * (1.0 - amount)
		GameEnums.AttributeType.DRIVER_SPIN_RECOVERY:
			spin_time *= 1.0 - amount
		GameEnums.AttributeType.DRIVER_SLIPSTREAM:
			slipstream_skill *= 1.0 + amount
		GameEnums.AttributeType.DRIVER_AGGRESSION:
			aggression_gap *= 1.0 - amount
			pass_reach *= 1.0 + amount
		GameEnums.AttributeType.DRIVER_SLINGSHOT:
			tow_gain *= 1.0 + amount
		GameEnums.AttributeType.DRIVER_TYRE_CARE:
			tyre_care *= 1.0 + amount
		GameEnums.AttributeType.DRIVER_FUEL_SAVING:
			fuel_range *= 1.0 + amount
		GameEnums.AttributeType.DRIVER_PIT_LANE:
			pit_speed *= 1.0 + amount
		_:
			push_warning("DriverTraining.add: attribute %d is not a driver attribute - ignored." % attribute)


func avoids_mistake(mistake_type: int, random: SimRandom) -> bool:
	var chance: float = 0.0
	match mistake_type:
		GameEnums.MistakeType.OVERSTEER_DRIFT, GameEnums.MistakeType.SPINOUT:
			chance = slide_avoid
		GameEnums.MistakeType.LOCKED_BRAKES, GameEnums.MistakeType.DEEP_ENTRY:
			chance = brake_error_avoid
	return chance > 0.0 and random.unit() < chance
