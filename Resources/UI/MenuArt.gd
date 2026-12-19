class_name MenuArt
extends RefCounted
## Runtime-generated pixel chrome for the garage menu (UI pass, Task 9).
## Same pattern as Kart.gd's particle puff texture: paint an Image pixel by
## pixel, then wrap it in an ImageTexture. No new image files are added.
## Shared palette colours come from UpgradeNode (the one garage palette); only
## the track-sampled accents (kerb red, pit yellow, near-black) live here.

# Track-sampled accents (UI pass palette additions).
const KERB_RED := Color(0.8509804, 0.2, 0.2, 1.0) # #D93333
const PIT_YELLOW := Color(0.9490196, 0.8, 0.2, 1.0) # #F2CC33
const NEAR_BLACK := Color(0.078431375, 0.08627451, 0.09803922, 1.0) # #141619
# Palette colours that already exist in UpgradeNode's palette.
const OFF_WHITE: Color = UpgradeNode.PALETTE_TEXT # #e8e6df
const SIGN_YELLOW: Color = UpgradeNode.PALETTE_YELLOW # #f2c94c
const GRAPHITE: Color = UpgradeNode.PALETTE_BG # #1a1d22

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

# Pit-building sprite. Content/Temp is a local, git-ignored folder; when the
# sprite is missing or not imported pit_building_region() returns null and the
# menu skips the emblem.
const PIT_SPRITE_PATH := "res://Content/Temp/mugello pit pixel.png"
# Roof + windows + front bays of the left end of the 1377x768 sprite, taken
# from its measured ink bbox (146,127)-(1012,628). Aspect 354:293 reads at
# ~77x64 px inside the 84px top bar.
const PIT_CROP := Rect2(146.0, 127.0, 354.0, 293.0)


## Kerb dash for strip TextureRects: 16x8, red left half, off-white right
## half, crisp pixels (no anti-aliasing). Tiled along a strip it reads as a
## red/off-white kerb.
static func kerb_dash_texture() -> Texture2D:
	var image: Image = Image.create(KERB_DASH_SIZE.x, KERB_DASH_SIZE.y, false, Image.FORMAT_RGBA8)
	var half_width: int = KERB_DASH_SIZE.x / 2
	for pixel_y in range(KERB_DASH_SIZE.y):
		for pixel_x in range(KERB_DASH_SIZE.x):
			var colour: Color = KERB_RED if pixel_x < half_width else OFF_WHITE
			image.set_pixel(pixel_x, pixel_y, colour)
	return ImageTexture.create_from_image(image)


## Track line for upgrade-tree connections: 16x16, an 8px asphalt strip down the
## middle (rows 4-11, no centre line) with 4px red/off-white kerbs on the top
## and bottom edges (rows 0-3 and 12-15). Red/off-white alternate along x (left
## 8px line kerb red, right 8px OFF_WHITE), so tiled along a strip it reads as a
## race track with kerbs. The kerb red is brighter than KERB_RED and the asphalt
## near-black, so the kerbs stay clearly readable now that every connection line
## is drawn fully opaque.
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


## Under-construction track: dark asphalt with grey edges and diagonal yellow
## hazard stripes. Used for connections to not-yet-revealed upgrades.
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


## 32x32 hazard tile: 8px yellow / 8px near-black 45-degree bands. The band
## index repeats every 16px, which divides the tile, so the tile wraps
## cleanly on both axes.
static func hazard_tile() -> Texture2D:
	var image: Image = Image.create(HAZARD_TILE_SIZE, HAZARD_TILE_SIZE, false, Image.FORMAT_RGBA8)
	var period: int = HAZARD_STRIPE_WIDTH * 2
	for pixel_y in range(HAZARD_TILE_SIZE):
		for pixel_x in range(HAZARD_TILE_SIZE):
			var band: int = (pixel_x + pixel_y) % period
			var colour: Color = PIT_YELLOW if band < HAZARD_STRIPE_WIDTH else NEAR_BLACK
			image.set_pixel(pixel_x, pixel_y, colour)
	return ImageTexture.create_from_image(image)


## Sign / buy-button board: marshal-yellow fill, 2px near-black border, square
## corners and the same hard 2px offset shadow as the RaceTheme panels.
## Pass a different bg_color for hover/pressed variants.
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


## Focus ring for buttons carrying a sign-plate style: hollow near-black
## outline so keyboard focus is still visible on the yellow board.
static func focus_outline_style() -> StyleBoxFlat:
	var style: StyleBoxFlat = StyleBoxFlat.new()
	style.draw_center = false
	style.border_color = NEAR_BLACK
	style.set_border_width_all(SIGN_BORDER_WIDTH)
	style.set_corner_radius_all(0)
	return style


## Dark plate behind the hint label: a copy of the theme's Panel style with a
## graphite fill at 85% alpha, so the shared theme resource is never edited
## in place.
static func hint_plate_style(base_style: StyleBox) -> StyleBoxFlat:
	var style: StyleBoxFlat = null
	if base_style != null:
		style = base_style.duplicate() as StyleBoxFlat
	if style == null:
		style = StyleBoxFlat.new()
	style.bg_color = Color(GRAPHITE.r, GRAPHITE.g, GRAPHITE.b, HINT_PLATE_ALPHA)
	return style


## Pit-building emblem: AtlasTexture cropping the roof, windows and front bays
## of the left end of the pit sprite. Returns null when the local sprite is
## missing or not imported, so the caller can skip the emblem.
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
