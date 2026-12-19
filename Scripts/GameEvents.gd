@warning_ignore_start("unused_signal")
extends Node

# Upgrades
signal UpgradesMenuButtonPressed
# Raised when the garage overlay opens or closes (is_open = menu visible);
# lets HUD layers hide while the garage covers them.
signal UpgradesMenuVisibilityChanged(is_open: bool)
signal UpgradeRequested(upgradeData: UpgradeData)
signal UpgradePurchased(upgradeData: UpgradeData)

# Settings
signal SettingsMenuButtonPressed

# Economy
signal TrySpendCurrency(currency : GameEnums.CurrencyType, amount : int, succesCallback: Callable)
signal CurrencyChanged(amount : int)

# Car
signal IncreaseCarBaseSpeed(amount: float)
signal IncreaseCarSpeedMultipier(amount: float)
signal CarTotalSpeedChanged(amount: float)
signal IncreaseCarAmount(amount: int)
signal IncomePerLapChanged(amount: int)
signal IncreaseCarAmountForClass(amount: int, classId: StringName)
signal IncreaseClassSpeedMultiplier(amount: float, classId: StringName)
signal IncreaseClassAccelerationMultiplier(amount: float, classId: StringName)
signal IncreaseClassBrakingMultiplier(amount: float, classId: StringName)
signal IncreaseClassGripMultiplier(amount: float, classId: StringName)

# Cheats
signal CheatAddCurrency(amount: int)

# Race
signal VehicleMergedFromPit(vehicle: Node2D)
signal LapCompleted(vehicle: Node2D)
signal OvertakeCompleted(passing_vehicle: Node2D, passed_vehicle: Node2D)
signal PassBonusPaid(passing_vehicle: Node2D, passed_vehicle: Node2D, amount: int)
signal MistakeOccurred(vehicle: Node2D, mistake_type: GameEnums.MistakeType, corner_zone: GameEnums.CornerZone)
signal VehicleWentOffTrack(vehicle: Node2D)
signal VehicleBumped(vehicle_a: Node2D, vehicle_b: Node2D)
signal VehicleSpun(vehicle: Node2D, is_chain_reaction: bool)
signal VehicleRecovered(vehicle: Node2D)
