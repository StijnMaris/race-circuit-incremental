@warning_ignore_start("unused_signal")
extends Node

signal UpgradesMenuButtonPressed
signal UpgradesMenuVisibilityChanged(is_open: bool)
signal UpgradeRequested(upgradeData: UpgradeData)
signal UpgradePurchased(upgradeData: UpgradeData)

signal SettingsMenuButtonPressed
signal MainMenuButtonPressed

signal TrySpendCurrency(currency : GameEnums.CurrencyType, amount : int, succesCallback: Callable)
signal CurrencyChanged(amount : int)

signal IncreaseCarBaseSpeed(amount: float)
signal IncreaseCarSpeedMultipier(amount: float)
signal CarTotalSpeedChanged(amount: float)
signal IncreaseCarAmount(amount: int)
signal IncreaseFieldCapacity(amount: int)
signal IncomePerLapChanged(amount: int)
signal IncomeUpgraded(attribute: GameEnums.AttributeType, amount: float)
signal IncreaseCarAmountForClass(amount: int, classId: StringName)
signal IncreaseClassSpeedMultiplier(amount: float, classId: StringName)
signal IncreaseClassAccelerationMultiplier(amount: float, classId: StringName)
signal IncreaseClassBrakingMultiplier(amount: float, classId: StringName)
signal IncreaseClassGripMultiplier(amount: float, classId: StringName)
signal IncreaseClassTyreLife(amount: float, classId: StringName)
signal IncreaseClassFuelRange(amount: float, classId: StringName)

signal DriverTrained(attribute: GameEnums.AttributeType, amount: float)

signal PitBaysAdded(service_bit: int, delta: int)
signal PitMultiBaysAdded(delta: int)
signal PitServiceTimeMultiplied(service_bit: int, factor: float)

signal CheatAddCurrency(amount: int)
signal CheatBuyAllCars

signal VehicleMergedFromPit(vehicle: Node2D)
signal PitTapResolved(vehicle: Node2D, perfect: bool)
signal PitStopFinished(vehicle: Node2D, perfect: bool)
signal PitPayPaid(vehicle: Node2D, amount: int)
signal LapCompleted(vehicle: Node2D)
signal LapPayPaid(vehicle: Node2D, amount: int)
signal CircuitLapLengthChanged(lap_length: float)
signal CircuitSwitched
signal ClubTrackUnlocked
signal GpTrackUnlocked
signal TrackViewChanged
signal OvertakeCompleted(passing_vehicle: Node2D, passed_vehicle: Node2D)
signal PassBonusPaid(passing_vehicle: Node2D, passed_vehicle: Node2D, amount: int)
signal MistakeOccurred(vehicle: Node2D, mistake_type: GameEnums.MistakeType, corner_zone: GameEnums.CornerZone)
signal VehicleWentOffTrack(vehicle: Node2D)
signal VehicleBumped(vehicle_a: Node2D, vehicle_b: Node2D)
signal VehicleSpun(vehicle: Node2D, is_chain_reaction: bool)
signal VehicleRecovered(vehicle: Node2D)
