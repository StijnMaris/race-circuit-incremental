@warning_ignore_start("unused_signal")
extends Node

# Upgrades
signal UpgradesMenuButtonPressed
signal UpgradeRequested(upgradeData: UpgradeData)
signal UpgradePurchased(upgradeData: UpgradeData)

# Economy
signal TrySpendCurrency(currency : Economy.CurrencyType, amount : int, succesCallback: Callable)
signal CurrencyChanged(currency : Economy.CurrencyType, amount : int)
