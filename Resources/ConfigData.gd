class_name ConfigData
extends Resource

@export var baseCarSpeed = 300.0
@export var baseCarAcceleration = 60.0
@export var baseCarAccelerationTime = 0.5
@export var boost_max_multiplier: float = 2.0
@export var boost_spool_time: float = 0.6
@export var boost_release_time: float = 0.35
@export var pass_bonus_amount: int = 2 # Amount of bonus money paid per paid clean pass
@export var max_paid_passes_per_kart_per_lap: int = 1 # Anti-farm cap: max paid passes per kart per lap
@export var pass_kerb_allowance: float = 8.0 # Px a passing kart's centre may go past the painted-edge limit (onto the kerb); passes only

# --- Pitstop: fuel ---
@export var fuel_tank_laps_rental: float = 18.0 # Laps of fuel a rental-class tank holds
@export var fuel_tank_laps_sport: float = 11.0 # Laps of fuel a sport-class tank holds
@export var fuel_trigger_threshold: float = 20.0 # Percent fuel remaining that sends a kart to the pits
@export var fuel_service_time: float = 5.0 # Sim-seconds a refuel takes
@export var pit_lane_speed_factor: float = 0.5 # Speed multiplier while on the pit lane
@export var empty_fuel_crawl_factor: float = 0.5 # Speed multiplier when out of fuel
@export var spawn_gauge_variance: float = 8.0 # Percent +/- randomisation of fuel/tyre at spawn

# --- Pitstop: tyres ---
@export var tyre_life_laps_rental: float = 14.0 # Laps of tyre life on a rental-class kart
@export var tyre_life_laps_sport: float = 9.5 # Laps of tyre life on a sport-class kart
@export var tyre_wear_trigger: float = 80.0 # Percent tyre wear that sends a kart to the pits
@export var tyre_service_time: float = 6.5 # Sim-seconds a tyre change takes

# --- Pitstop: pit logic ---
@export var pit_merge_cooldown: float = 3.0 # Sim-seconds after merging before passes pay
@export var service_mode: int = 0 # 0 = strict (service only what is below the trigger), 1 = top-up
@export var topup_floor: float = 50.0 # Percent floor for top-up mode only
@export var pit_entry_check_distance: float = 5.0 # Distance past start/finish to check pit thresholds

# --- Cinematic camera ---
@export var cinematic_zoom: float = 2.0
@export var cinematic_enter_time: float = 0.2
@export var cinematic_exit_time: float = 0.3
@export var cinematic_smoothing_time: float = 0.15
@export var cinematic_lookahead_factor: float = 0.25
@export var cinematic_lookahead_max: float = 150.0
@export var cinematic_pick_radius: float = 30.0
@export var cinematic_dead_zone: float = 0.0
