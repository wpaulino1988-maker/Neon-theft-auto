class_name SurfaceTone
extends Object
## How bright the ground really is. A surface gives back its photo times its tint, so a dark photo
## under a dark tint comes out near black (roads gave back 2% of the light, the plaza 2%).
## Here the tint is worked out from the photo itself: target divided by the photo's own average.
## Targets are normal sRGB colours. In light: road 8%, pavement 25%, plaza 22%, forecourt 7%.

const ROAD := Color(0.285, 0.285, 0.290)
const SIDEWALK := Color(0.547, 0.541, 0.526)
const PLAZA := Color(0.506, 0.502, 0.490)
const BIN_PAD := Color(0.425, 0.421, 0.411) # the plaza paving, a shade darker where bins stand
const FORECOURT := Color(0.293, 0.293, 0.298)
const TERRACE := {&"marina": Color(0.66, 0.50, 0.46), &"estates": Color(0.68, 0.61, 0.50)} # rose concrete, cream coral stone
const KERB := Color(0.57, 0.565, 0.55) # no photo: the colour itself

const MAX_TINT := 2.0        # sRGB; past this a dark photo turns to coloured noise
## Photos are measured on their mipmap of about this size. Smaller ones are averaged in stored values,
## which reads a contrasty photo too dark. Every few pixels are enough of it.
const MEASURE_SIZE := 512
const SAMPLES := 128
const ROAD_COLOUR_KEPT := 0.32 # road_nfs.gdshader greys the photo: 32% colour, 68% luma
const SOAKED := 0.55         # share of the dry light a soaked surface still gives back

static var _averages: Dictionary = {}


## The photo's average colour in linear light, measured once per photo. Black when it can't be read.
static func average(tex: Texture2D) -> Color:
	if tex == null:
		return Color.BLACK
	var key: String = tex.resource_path
	if key != "" and _averages.has(key):
		return _averages[key]
	var out := _measure(tex.get_image())
	if key != "":
		_averages[key] = out
	return out


## The picture shrunk to its first mipmap at or above `size`, unpacked. Null when it can't be read.
static func small_copy(img: Image, size: int) -> Image:
	if img == null or img.is_empty():
		return null
	var w := img.get_width()
	var h := img.get_height()
	if img.has_mipmaps() and mini(w, h) > size:
		var level := 0
		while mini(w >> 1, h >> 1) >= size:
			w >>= 1
			h >>= 1
			level += 1
		var from := img.get_mipmap_offset(level)
		var to := img.get_mipmap_offset(level + 1) if level < img.get_mipmap_count() else img.get_data_size()
		img = Image.create_from_data(w, h, false, img.get_format(), img.get_data().slice(from, to))
	if img.is_compressed() and img.decompress() != OK:
		return null
	return img


static func _measure(full: Image) -> Color:
	var img := small_copy(full, MEASURE_SIZE)
	if img == null:
		return Color.BLACK
	var w := img.get_width()
	var h := img.get_height()
	var step := maxi(1, mini(w, h) / SAMPLES)
	var sum := Color(0.0, 0.0, 0.0, 1.0)
	var n := 0
	for y in range(0, h, step):
		for x in range(0, w, step):
			var c := img.get_pixel(x, y).srgb_to_linear()
			sum.r += c.r
			sum.g += c.g
			sum.b += c.b
			n += 1
	return Color(sum.r / n, sum.g / n, sum.b / n)


## The sRGB tint that makes `tex` give back `target`. Without a readable photo: `fallback`.
static func tint_for(tex: Texture2D, target: Color, fallback: Color) -> Color:
	return _divide(average(tex), target, fallback)


## The same for the road shader, in linear light, after its own greying of the photo.
static func road_tone(tex: Texture2D, fallback: Vector3) -> Vector3:
	var a := average(tex)
	var luma := a.get_luminance()
	if luma <= 0.0001:
		return fallback
	var greyed := Color(lerpf(luma, a.r, ROAD_COLOUR_KEPT), lerpf(luma, a.g, ROAD_COLOUR_KEPT), lerpf(luma, a.b, ROAD_COLOUR_KEPT))
	var t := _divide(greyed, ROAD, Color.BLACK).srgb_to_linear()
	return Vector3(t.r, t.g, t.b)


static func _divide(photo: Color, target: Color, fallback: Color) -> Color:
	if photo.get_luminance() <= 0.0001:
		return fallback
	var want := target.srgb_to_linear()
	var t := Color(want.r / maxf(photo.r, 0.001), want.g / maxf(photo.g, 0.001), want.b / maxf(photo.b, 0.001)).linear_to_srgb()
	return Color(minf(t.r, MAX_TINT), minf(t.g, MAX_TINT), minf(t.b, MAX_TINT))


## A dry tint in the rain. Works in light, so every kind of ground darkens by the same share.
static func in_rain(dry: Color, wetness: float) -> Color:
	var c := dry.srgb_to_linear() * lerpf(1.0, SOAKED, clampf(wetness, 0.0, 1.0))
	c.a = 1.0
	return c.linear_to_srgb()
