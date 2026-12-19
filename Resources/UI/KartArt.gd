class_name KartArt
extends RefCounted
## Runtime-painted kart sprites based on a real kart silhouette (2:3 ratio).
## Painted pixel-by-pixel from a measured silhouette profile, with wheels,
## cockpit, steering wheel, accent colours and shading. No external files.
## Nose is in the top row; rotate +90 deg at runtime so nose points along +X.

const ART_WIDTH: int = 64
const ART_HEIGHT: int = 96
const OUTLINE_WIDTH: int = 2

# Chassis ids.
const CHASSIS_RENTAL: int = 0
const CHASSIS_SPORT: int = 1
const CHASSIS_GT: int = 2
const CHASSIS_FORMULA: int = 3

# --- Silhouette data (20 bands, as fractions of width/height) ---
# Each entry: (height_pct, left_pct, right_pct) - the body outline at that height.
# Base silhouette from the reference image (kart.png, 509x764).
# Variants modify widths for different chassis shapes.
const BASE_LEFT: Array = [0.40, 0.195, 0.102, 0.269, 0.024, 0.022, 0.033, 0.301, 0.083, 0.061, 0.045, 0.037, 0.033, 0.028, 0.000, 0.000, 0.000, 0.187, 0.189, 0.189]
const BASE_RIGHT: Array = [0.60, 0.775, 0.866, 0.705, 0.925, 0.925, 0.916, 0.666, 0.884, 0.908, 0.923, 0.931, 0.937, 0.941, 0.973, 0.978, 0.978, 0.780, 0.780, 0.780]
const SILHOUETTE_PCTS: Array = [0.0, 0.05, 0.11, 0.16, 0.21, 0.26, 0.32, 0.37, 0.42, 0.47, 0.53, 0.58, 0.63, 0.68, 0.74, 0.79, 0.84, 0.89, 0.95, 1.00]

# Accent colours per class.
const ACCENT_AMBER := Color(0.882, 0.639, 0.235, 1.0)
const ACCENT_TEAL := Color(0.235, 0.784, 0.753, 1.0)
const ACCENT_OFF_WHITE := Color(0.910, 0.902, 0.875, 1.0)
const ACCENT_GRAPHITE := Color(0.102, 0.114, 0.133, 1.0)
const OUTLINE_COLOR := Color(0.078, 0.086, 0.098, 1.0)
const WHEEL_COLOR := Color(0.05, 0.05, 0.06, 1.0)
const COCKPIT_SHADE := 0.3  # darken factor for cockpit

# Body colours per accent.
const BODY_COLORS: Array = [ACCENT_AMBER, ACCENT_TEAL, ACCENT_OFF_WHITE, ACCENT_GRAPHITE]
# Stripe colours per accent.
const STRIPE_COLORS: Array = [ACCENT_OFF_WHITE, ACCENT_OFF_WHITE, ACCENT_GRAPHITE, ACCENT_AMBER]

# Cache.
static var _cache: Dictionary = {}


static func kart_sprite(chassis: int, accent: int) -> Texture2D:
	var accent_count: int = BODY_COLORS.size()
	var safe_chassis: int = clampi(chassis, 0, accent_count - 1)
	var safe_accent: int = clampi(accent, 0, accent_count - 1)
	var cache_key: int = safe_chassis * 100 + safe_accent
	if _cache.has(cache_key):
		return _cache[cache_key] as Texture2D
	var image: Image = _paint_chassis(safe_chassis, safe_accent)
	var texture: Texture2D = ImageTexture.create_from_image(image)
	_cache[cache_key] = texture
	return texture


static func chassis_for_class(class_id: StringName) -> int:
	match class_id:
		&"JunkKart":
			return CHASSIS_RENTAL
		&"RentalKart":
			return CHASSIS_RENTAL
		&"SportKart":
			return CHASSIS_SPORT
		&"SuperKart":
			return CHASSIS_SPORT
		&"GTCar":
			return CHASSIS_GT
		&"FormulaCar":
			return CHASSIS_FORMULA
		&"MP4_4":
			return CHASSIS_FORMULA
		_:
			return CHASSIS_RENTAL


## Returns modified silhouette (left, right) arrays for a chassis variant.
## Modifies base silhouette widths to create distinct shapes.
static func _silhouette_for(chassis: int) -> Array:
	# Returns array of 20 (left, right) pairs.
	var result: Array = []
	for i in range(20):
		var l: float = BASE_LEFT[i]
		var r: float = BASE_RIGHT[i]
		match chassis:
			1:  # Sport: narrower waist, pointed nose
				if i >= 3 and i <= 6:
					l += 0.03
					r -= 0.03
				if i == 0:
					l += 0.05
					r -= 0.05
				if i >= 17:
					l += 0.05
					r -= 0.05
			2:  # GT: wider fenders, shorter body
				if i >= 4 and i <= 6:
					l -= 0.02
					r += 0.02
				if i >= 8 and i <= 13:
					l -= 0.03
					r += 0.03
				if i >= 14:
					l -= 0.02
					r += 0.02
			3:  # Formula: narrow body throughout, wings
				l += 0.12
				r -= 0.12
				if i <= 2:
					l += 0.15
					r -= 0.15
		var pair: Array = [l, r]
		result.append(pair)
	return result


## Interpolates silhouette to get left/right edges for a given row.
static func _edges_at(sil: Array, row: int, total_rows: int) -> Array:
	var pct: float = float(row) / float(total_rows - 1)
	var band_f: float = pct * 19.0
	var band: int = clampi(int(band_f), 0, 18)
	var t: float = band_f - float(band)
	var l1: float = sil[band][0]
	var r1: float = sil[band][1]
	var l2: float = sil[band + 1][0]
	var r2: float = sil[band + 1][1]
	var left: float = lerpf(l1, l2, t) * ART_WIDTH
	var right: float = lerpf(r1, r2, t) * ART_WIDTH
	return [int(left), int(right)]


static func _paint_chassis(chassis: int, accent: int) -> Image:
	var sil: Array = _silhouette_for(chassis)
	var body_color: Color = BODY_COLORS[accent]
	var stripe_color: Color = STRIPE_COLORS[accent]
	var cockpit_color: Color = body_color.darkened(COCKPIT_SHADE)
	var stripe_left: int = ART_WIDTH / 2 - 1
	var stripe_right: int = stripe_left + 2

	# Build body mask.
	var mask: Array = []
	for row_y in range(ART_HEIGHT):
		var row: Array = []
		for pixel_x in range(ART_WIDTH):
			row.append(0)
		mask.append(row)

	for row_y in range(ART_HEIGHT):
		var edges: Array = _edges_at(sil, row_y, ART_HEIGHT)
		var left: int = clampi(edges[0], 0, ART_WIDTH - 1)
		var right: int = clampi(edges[1], 0, ART_WIDTH - 1)
		for pixel_x in range(left, right + 1):
			mask[row_y][pixel_x] = 1

	# Wheels (dark rectangles at corners).
	var wheel_rows_front: Array = [int(ART_HEIGHT * 0.10), int(ART_HEIGHT * 0.22)]
	var wheel_rows_rear: Array = [int(ART_HEIGHT * 0.72), int(ART_HEIGHT * 0.84)]
	var wheel_cols_left: Array = [0, 1, 2, 3, 4, 5]
	var wheel_cols_right: Array = [ART_WIDTH - 6, ART_WIDTH - 5, ART_WIDTH - 4, ART_WIDTH - 3, ART_WIDTH - 2, ART_WIDTH - 1]
	var all_wheel_rows: Array = wheel_rows_front + wheel_rows_rear
	var all_wheel_cols: Array = wheel_cols_left + wheel_cols_right
	for wr in all_wheel_rows:
		for wc in all_wheel_cols:
			if wr >= 0 and wr < ART_HEIGHT and wc >= 0 and wc < ART_WIDTH:
				mask[wr][wc] = 2  # 2 = wheel

	# Cockpit (rows 35-50% of height, cols 25-75% of width).
	var cockpit_top: int = int(ART_HEIGHT * 0.35)
	var cockpit_bottom: int = int(ART_HEIGHT * 0.52)
	var cockpit_left: int = int(ART_WIDTH * 0.25)
	var cockpit_right: int = int(ART_WIDTH * 0.75)
	for row_y in range(cockpit_top, cockpit_bottom):
		for pixel_x in range(cockpit_left, cockpit_right):
			if row_y >= 0 and row_y < ART_HEIGHT and pixel_x >= 0 and pixel_x < ART_WIDTH:
				if mask[row_y][pixel_x] == 1:
					mask[row_y][pixel_x] = 3  # 3 = cockpit

	# Steering wheel (small dot in cockpit centre).
	var sw_row: int = int(ART_HEIGHT * 0.42)
	var sw_col: int = ART_WIDTH / 2
	for dr in range(-1, 2):
		for dc in range(-1, 2):
			var r: int = sw_row + dr
			var c: int = sw_col + dc
			if r >= 0 and r < ART_HEIGHT and c >= 0 and c < ART_WIDTH:
				if mask[r][c] != 0:
					mask[r][c] = 4  # 4 = steering wheel

	# Roll bar (Rental only): horizontal bar behind cockpit.
	if chassis == 0:
		var rb_row: int = int(ART_HEIGHT * 0.52)
		var rb_left: int = int(ART_WIDTH * 0.2)
		var rb_right: int = int(ART_WIDTH * 0.8)
		for row_y in range(rb_row, rb_row + 2):
			for pixel_x in range(rb_left, rb_right):
				if row_y >= 0 and row_y < ART_HEIGHT and pixel_x >= 0 and pixel_x < ART_WIDTH:
					if mask[row_y][pixel_x] != 0 and mask[row_y][pixel_x] != 2:
						mask[row_y][pixel_x] = 5  # 5 = roll bar

	# Wings (Formula only): front and rear horizontal bars.
	if chassis == 3:
		# Front wing
		for row_y in range(int(ART_HEIGHT * 0.08), int(ART_HEIGHT * 0.12)):
			for pixel_x in range(0, ART_WIDTH):
				if row_y >= 0 and row_y < ART_HEIGHT and pixel_x >= 0 and pixel_x < ART_WIDTH:
					if mask[row_y][pixel_x] == 0:
						mask[row_y][pixel_x] = 6  # 6 = wing
		# Rear wing
		for row_y in range(int(ART_HEIGHT * 0.88), int(ART_HEIGHT * 0.92)):
			for pixel_x in range(0, ART_WIDTH):
				if row_y >= 0 and row_y < ART_HEIGHT and pixel_x >= 0 and pixel_x < ART_WIDTH:
					if mask[row_y][pixel_x] == 0:
						mask[row_y][pixel_x] = 6

	# Spoiler (Sport only): rear horizontal bar.
	if chassis == 1:
		var sp_row: int = int(ART_HEIGHT * 0.88)
		var sp_left: int = int(ART_WIDTH * 0.1)
		var sp_right: int = int(ART_WIDTH * 0.9)
		for row_y in range(sp_row, sp_row + 2):
			for pixel_x in range(sp_left, sp_right):
				if row_y >= 0 and row_y < ART_HEIGHT and pixel_x >= 0 and pixel_x < ART_WIDTH:
					if mask[row_y][pixel_x] == 0:
						mask[row_y][pixel_x] = 7  # 7 = spoiler

	# Paint the image.
	var image: Image = Image.create(ART_WIDTH, ART_HEIGHT, false, Image.FORMAT_RGBA8)
	image.fill(Color(0.0, 0.0, 0.0, 0.0))

	for row_y in range(ART_HEIGHT):
		for pixel_x in range(ART_WIDTH):
			var m: int = mask[row_y][pixel_x]
			if m == 0:
				continue
			var colour: Color = body_color
			match m:
				2:  # wheel
					colour = WHEEL_COLOR
				3:  # cockpit
					colour = cockpit_color
				4:  # steering wheel
					colour = WHEEL_COLOR
				5:  # roll bar
					colour = body_color.lightened(0.2)
				6:  # wing
					colour = body_color.darkened(0.1)
				7:  # spoiler
					colour = body_color.lightened(0.15)
			# Accent stripe (centre columns, body/cockpit/roll bar pixels only).
			var is_stripe_pixel: bool = (m == 1 or m == 3 or m == 5)
			if pixel_x >= stripe_left and pixel_x < stripe_right and is_stripe_pixel:
				colour = stripe_color
			# Edge shading: darken pixels adjacent to transparent (interior edge).
			if _is_interior_edge(mask, pixel_x, row_y):
				colour = colour.darkened(0.2)
			# Outline.
			if _is_outline(mask, pixel_x, row_y):
				colour = OUTLINE_COLOR
			image.set_pixel(pixel_x, row_y, colour)

	return image


static func _is_outline(mask: Array, pixel_x: int, row_y: int) -> bool:
	for offset_y in range(-OUTLINE_WIDTH, OUTLINE_WIDTH + 1):
		var neighbor_y: int = row_y + offset_y
		if neighbor_y < 0 or neighbor_y >= ART_HEIGHT:
			return true
		var row: Array = mask[neighbor_y]
		for offset_x in range(-OUTLINE_WIDTH, OUTLINE_WIDTH + 1):
			var neighbor_x: int = pixel_x + offset_x
			if neighbor_x < 0 or neighbor_x >= ART_WIDTH:
				return true
			if row[neighbor_x] == 0:
				return true
	return false


static func _is_interior_edge(mask: Array, pixel_x: int, row_y: int) -> bool:
	# True if any pixel within 2px is transparent (interior edge for shading).
	for offset_y in range(-2, 3):
		var neighbor_y: int = row_y + offset_y
		if neighbor_y < 0 or neighbor_y >= ART_HEIGHT:
			return false
		var row: Array = mask[neighbor_y]
		for offset_x in range(-2, 3):
			var neighbor_x: int = pixel_x + offset_x
			if neighbor_x < 0 or neighbor_x >= ART_WIDTH:
				return false
			if row[neighbor_x] == 0:
				return true
	return false


# chassis_for_class is defined above (line 57).