class_name ConfigData
extends Resource

@export var baseCarSpeed = 300.0
@export var baseCarAcceleration = 60.0
@export var baseCarAccelerationTime = 0.5
@export var field_cap_base: int = 8
@export var kart_retire_fade_time: float = 0.5
@export var boost_max_multiplier: float = 2.0
@export var boost_spool_time: float = 0.6
@export var boost_release_time: float = 0.35
@export var boost_burst_time: float = 4.0
@export var boost_recharge_time: float = 20.0
@export var base_pay_rate_per_px: float = 0.0007
@export var pass_bonus_amount: int = 1
@export var pass_kerb_allowance: float = 8.0

@export var defense_enabled: bool = true
@export var defense_max_speed_advantage: float = 0.15
@export var defense_max_shift: float = 20.0
@export var defense_corner_lead_seconds: float = 0.9
@export var defense_hold_distance: float = 350.0
@export var defense_cooldown: float = 4.0

@export var fuel_tank_laps_rental: float = 18.0
@export var fuel_tank_laps_sport: float = 11.0
@export var fuel_trigger_threshold: float = 20.0
@export var fuel_service_time: float = 5.0
@export var pit_tap_enabled: bool = true
@export var pit_tap_ring_time: float = 1.75
@export var pit_tap_window: float = 0.15
@export var pit_lane_speed_factor: float = 0.5
@export var empty_fuel_crawl_factor: float = 0.5
@export var spawn_gauge_variance: float = 8.0
@export var light_fuel_speed_bonus: float = 0.03
@export var slipstream_speed_bonus: float = 0.08
@export var slipstream_accel_bonus: float = 0.25
@export var slipstream_straight_allowance: float = 0.08
@export var slipstream_length: float = 220.0
@export var slipstream_width: float = 16.0
@export var slipstream_build_time: float = 0.4
@export var slipstream_fade_time: float = 1.0

@export var driver_form_spread: float = 0.04
@export var driver_form_min_time: float = 45.0
@export var driver_form_max_time: float = 90.0

@export var tyre_life_laps_rental: float = 14.0
@export var tyre_life_laps_sport: float = 9.5
@export var tyre_wear_trigger: float = 80.0
@export var tyre_service_time: float = 6.5
@export var blown_tyre_crawl_factor: float = 0.35
@export var worn_tyre_speed_penalty: float = 0.12

@export var pit_merge_cooldown: float = 3.0
@export var service_mode: int = 0
@export var topup_floor: float = 50.0
@export var pit_entry_check_distance: float = 5.0

@export var track_unlock_zoom_time: float = 3.0
@export var track_view_zoom_time: float = 0.9
@export var track_reveal_fade_time: float = 0.6
@export var inner_view_margin: float = 1.18

@export var cinematic_zoom: float = 2.0
@export var cinematic_close_zoom: float = 8.0
@export var cinematic_enter_time: float = 0.2
@export var cinematic_exit_time: float = 0.3
@export var cinematic_smoothing_time: float = 0.15
@export var cinematic_lookahead_factor: float = 0.25
@export var cinematic_lookahead_max: float = 150.0
@export var cinematic_pick_radius: float = 30.0
@export var cinematic_dead_zone: float = 0.0
