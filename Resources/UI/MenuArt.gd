class_name MenuArt
extends RefCounted

const KERB_RED := Color(0.8509804, 0.2, 0.2, 1.0)
const PIT_YELLOW := Color(0.9490196, 0.8, 0.2, 1.0)
const NEAR_BLACK := Color(0.078431375, 0.08627451, 0.09803922, 1.0)
const OFF_WHITE: Color = UpgradeNode.PALETTE_TEXT
const SIGN_YELLOW: Color = UpgradeNode.PALETTE_YELLOW
const GRAPHITE: Color = UpgradeNode.PALETTE_BG

const KERB_DASH_SIZE := Vector2i(16, 8)
const TRACK_LINE_SIZE := Vector2i(32, 16)
const HAZARD_TILE_SIZE: int = 32
const HAZARD_STRIPE_WIDTH: int = 8
const SIGN_PLATE_PADDING := Vector2(12.0, 4.0)
const SIGN_BORDER_WIDTH: int = 2
const SIGN_SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.45)
const SIGN_SHADOW_SIZE: int = 2
const SIGN_SHADOW_OFFSET := Vector2(2.0, 2.0)
const HINT_PLATE_ALPHA: float = 0.85

const PIT_SPRITE_PATH := "res://Content/Art/mugello pit pixel.png"
const PIT_CROP := Rect2(146.0, 127.0, 354.0, 293.0)


static func kerb_dash_texture() -> Texture2D:
	var image: Image = Image.create(KERB_DASH_SIZE.x, KERB_DASH_SIZE.y, false, Image.FORMAT_RGBA8)
	var half_width: int = KERB_DASH_SIZE.x / 2
	for pixel_y in range(KERB_DASH_SIZE.y):
		for pixel_x in range(KERB_DASH_SIZE.x):
			var colour: Color = KERB_RED if pixel_x < half_width else OFF_WHITE
			image.set_pixel(pixel_x, pixel_y, colour)
	return ImageTexture.create_from_image(image)


static func track_line_texture(kerb_color: Color = Color(1.0, 0.15, 0.15)) -> Texture2D:
	var image: Image = Image.create(TRACK_LINE_SIZE.x, TRACK_LINE_SIZE.y, false, Image.FORMAT_RGBA8)
	var kerb_height: int = 4
	var asphalt: Color = Color(0.10, 0.10, 0.12)
	var half_length: int = TRACK_LINE_SIZE.x / 2
	for pixel_y in range(TRACK_LINE_SIZE.y):
		var is_kerb: bool = pixel_y < kerb_height or pixel_y >= TRACK_LINE_SIZE.y - kerb_height
		for pixel_x in range(TRACK_LINE_SIZE.x):
			var colour: Color = asphalt
			if is_kerb:
				colour = kerb_color if pixel_x < half_length else OFF_WHITE
			image.set_pixel(pixel_x, pixel_y, colour)
	return ImageTexture.create_from_image(image)


static func track_under_construction_texture() -> Texture2D:
	var size := Vector2i(32, 16)
	var image: Image = Image.create(size.x, size.y, false, Image.FORMAT_RGBA8)
	var asphalt: Color = Color(0.10, 0.10, 0.12)
	var barrier: Color = Color(0.45, 0.45, 0.48)
	var hazard: Color = Color(0.95, 0.8, 0.2)
	for pixel_y in range(size.y):
		for pixel_x in range(size.x):
			var colour: Color = asphalt
			if pixel_y < 4 or pixel_y >= size.y - 4:
				colour = barrier
			elif (pixel_x + pixel_y) % 8 < 4:
				colour = hazard
			image.set_pixel(pixel_x, pixel_y, colour)
	return ImageTexture.create_from_image(image)


static func hazard_tile() -> Texture2D:
	var image: Image = Image.create(HAZARD_TILE_SIZE, HAZARD_TILE_SIZE, false, Image.FORMAT_RGBA8)
	var period: int = HAZARD_STRIPE_WIDTH * 2
	for pixel_y in range(HAZARD_TILE_SIZE):
		for pixel_x in range(HAZARD_TILE_SIZE):
			var band: int = (pixel_x + pixel_y) % period
			var colour: Color = PIT_YELLOW if band < HAZARD_STRIPE_WIDTH else NEAR_BLACK
			image.set_pixel(pixel_x, pixel_y, colour)
	return ImageTexture.create_from_image(image)


static func sign_plate_style(padding: Vector2 = SIGN_PLATE_PADDING, bg_color: Color = SIGN_YELLOW) -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.bg_color = bg_color
	style.border_color = NEAR_BLACK
	style.set_border_width_all(SIGN_BORDER_WIDTH)
	style.set_corner_radius_all(0)
	style.content_margin_left = padding.x
	style.content_margin_right = padding.x
	style.content_margin_top = padding.y
	style.content_margin_bottom = padding.y
	style.shadow_color = SIGN_SHADOW_COLOR
	style.shadow_size = SIGN_SHADOW_SIZE
	style.shadow_offset = SIGN_SHADOW_OFFSET
	return style


static func focus_outline_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = NEAR_BLACK
	style.set_border_width_all(SIGN_BORDER_WIDTH)
	style.set_corner_radius_all(0)
	return style


static func hint_plate_style(base_style: StyleBox) -> StyleBoxFlat:
	var style: StyleBoxFlat = null
	if base_style != null:
		style = base_style.duplicate() as StyleBoxFlat
	if style == null:
		style = StyleBoxFlat.new()
	style.bg_color = Color(GRAPHITE.r, GRAPHITE.g, GRAPHITE.b, HINT_PLATE_ALPHA)
	return style


static func pit_building_region() -> AtlasTexture:
	if not ResourceLoader.exists(PIT_SPRITE_PATH):
		return null
	var sprite: Texture2D = load(PIT_SPRITE_PATH) as Texture2D
	if sprite == null:
		return null
	var region := AtlasTexture.new()
	region.atlas = sprite
	region.region = PIT_CROP
	region.filter_clip = true
	return region
