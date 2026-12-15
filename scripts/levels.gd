class_name Levels
extends RefCounted
## Endless level generator. Level n (1-based) is seeded by n, so a replay
## gives the same layout. Difficulty ramps two ways:
##   1. A new kind of blocker unlocks every few levels (FEATURES); its first
##      level is flagged with "new" so the game can introduce it.
##   2. Unlocked blockers grow in number, and pairs / glass rows increase.
##
## Output (720x1280 portrait space):
##   hint: String, new: String (FEATURES key or "")
##   pairs: [[hero_pos, girl_pos, skin]]   hero and girl share the coat color
##   bars: [[center, length, angle_deg]]   glass, undiggable, static
##   crates / boulders: [spawn_center]
##   spikes: [[base_center, width]]
##   seesaws: [[pivot, length]]
##   bedrock: [[[center, radius], ...]]    undiggable stone blobs
##   sliders: [[center, length, travel, speed]]   glass gliding side to side
##   spinners: [[center, length, speed]]          rotating glass bar
##   saws: [[center, travel, speed]]              moving hazard
##
## Solvable by construction: glass rows always keep a gap of at least GAP px,
## stone blobs keep clear of pups, and moving pieces open up periodically.

const W := 720.0
const MAX_PAIRS := 4
const GAP := 140.0
const LEDGE_DROP := 46.0
const BAND_TOP := 420.0
const BAND_BOTTOM := 840.0

## Unlock order. `level` = first level it appears in.
const FEATURES := {
	"match": {"level": 2, "name": "Match colors", "text": "Each pup only loves the sweetheart with the same coat and tag."},
	"crate": {"level": 3, "name": "Crates", "text": "Heavy crates drop when you dig under them. Push them aside."},
	"spikes": {"level": 4, "name": "Spikes", "text": "Steel spikes hurt. Keep every pup away from them."},
	"boulder": {"level": 5, "name": "Boulders", "text": "Rocks roll downhill and can plug your tunnel."},
	"bedrock": {"level": 6, "name": "Bedrock", "text": "Grey stone can't be dug. Tunnel around it."},
	"slider": {"level": 8, "name": "Sliding glass", "text": "This glass glides back and forth. Time the drop!"},
	"seesaw": {"level": 10, "name": "Seesaw", "text": "Planks tip when something lands on one end."},
	"spinner": {"level": 12, "name": "Spinner", "text": "A spinning bar swats pups aside. Wait for the gap."},
	"saw": {"level": 15, "name": "Saw blade", "text": "A buzzing saw patrols its track. Slip past behind it."},
}


static func unlocked(feature: String, n: int) -> bool:
	return n >= FEATURES[feature]["level"]


## How many of a feature level n gets: 1 when it unlocks, +1 every `every`
## levels, capped.
static func amount(feature: String, n: int, cap: int, every: int) -> int:
	var start: int = FEATURES[feature]["level"]
	return 0 if n < start else mini(cap, 1 + (n - start) / every)


static func pair_count(n: int) -> int:
	if n <= 1:
		return 1
	if n <= 6:
		return 2
	if n <= 12:
		return 3
	return MAX_PAIRS


static func new_feature(n: int) -> String:
	for key in FEATURES:
		if FEATURES[key]["level"] == n:
			return key
	return ""


## player_skin colors the first pair; other pairs get distinct random coats.
static func generate(n: int, player_skin: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("dig-doge-%d" % n)
	var pairs := pair_count(n)
	var lv := {
		"hint": "Drag to dig a tunnel down to your sweetheart!" if n == 1 else "",
		"new": new_feature(n),
		"pairs": [], "bars": [], "crates": [], "boulders": [], "spikes": [], "seesaws": [],
		"bedrock": [], "sliders": [], "spinners": [], "saws": [],
	}
	var taken: Array = []  # [center, radius] keep-out circles

	# Pups: heroes in top lanes, sweethearts in bottom lanes on glass ledges.
	var skins := _pick_skins(rng, pairs, player_skin)
	var lane_w := W / pairs
	var girl_lanes: Array = range(pairs)
	if n >= 3 and pairs > 1:
		while girl_lanes == range(pairs):
			girl_lanes = _seeded_shuffle(rng, range(pairs))
	var girl_y := 1010.0 + rng.randf_range(-30, 30)
	for i in pairs:
		var hero := Vector2(lane_w * (i + 0.5) + rng.randf_range(-20, 20), 230 + rng.randf_range(-25, 25))
		var girl := Vector2(lane_w * (girl_lanes[i] + 0.5) + rng.randf_range(-15, 15), girl_y + rng.randf_range(-25, 25))
		lv["pairs"].append([hero, girl, skins[i]])
		lv["bars"].append([girl + Vector2(0, LEDGE_DROP), minf(140.0, lane_w - 30.0), 0])
		taken.append([hero, 60.0])
		taken.append([girl, 80.0])
	if unlocked("spikes", n):
		lv["spikes"].append([Vector2(W / 2, girl_y + 140), W - 60])

	# Rows in the middle band. Specials (slider / seesaw / spinner) replace
	# glass rows; a feature's intro level always shows it.
	var rows := mini(3, 1 + n / 5)
	var specials: Array = ["slider", "seesaw", "spinner"].filter(func(f): return unlocked(f, n))
	var forced: String = lv["new"] if lv["new"] in specials else ""
	var special_chance := minf(0.65, 0.3 + 0.02 * n)
	var row_ys: Array = []
	for r in rows:
		row_ys.append(lerpf(BAND_TOP + 20, BAND_BOTTOM - 20, (r + 1.0) / (rows + 1.0)) if rows > 1 else 620.0)
	for r in rows:
		var y: float = row_ys[r]
		var kind := "glass"
		if forced != "" and r == rows / 2:
			kind = forced
		elif not specials.is_empty() and rng.randf() < special_chance:
			kind = specials[rng.randi_range(0, specials.size() - 1)]
		match kind:
			"seesaw":
				var pivot := Vector2(rng.randf_range(220, 500), y)
				lv["seesaws"].append([pivot, rng.randf_range(220, 260)])
				taken.append([pivot, 150.0])
			"slider":
				var length := rng.randf_range(200, 260)
				var travel := (W - length) / 2.0 - 50.0
				lv["sliders"].append([Vector2(W / 2, y), length, travel, rng.randf_range(0.6, 1.0) + n * 0.01])
				for k in 5:
					taken.append([Vector2(lerpf(60, W - 60, k / 4.0), y), 40.0])
			"spinner":
				var c := Vector2(rng.randf_range(230, 490), y)
				var length := rng.randf_range(190, 230)
				var spin := rng.randf_range(1.2, 1.8) * (1.0 if rng.randf() < 0.5 else -1.0)
				lv["spinners"].append([c, length, spin])
				taken.append([c, length / 2.0 + 30.0])
			_:
				_add_glass_row(rng, lv, y, n, taken)

	# Saw patrols the gap between the band and the sweethearts.
	if unlocked("saw", n):
		var travel := W / 2.0 - 90.0
		var y: float = (row_ys[-1] + girl_y) / 2.0 + 10.0
		lv["saws"].append([Vector2(W / 2, y), travel, rng.randf_range(0.7, 1.0) + n * 0.01])
		for k in 5:
			taken.append([Vector2(lerpf(90, W - 90, k / 4.0), y), 44.0])

	# Bedrock blobs: 2-3 overlapping stones in free spots of the band.
	for b in amount("bedrock", n, 4, 3):
		for attempt in 40:
			var c := Vector2(rng.randf_range(80, W - 80), rng.randf_range(BAND_TOP - 40, BAND_BOTTOM))
			var r := rng.randf_range(42, 60)
			if not _is_free(taken, c, r + 50):
				continue
			var blob := [[c, r]]
			for k in rng.randi_range(1, 2):
				var a := rng.randf() * TAU
				blob.append([c + Vector2(cos(a), sin(a)) * r * 0.8, r * rng.randf_range(0.6, 0.85)])
			lv["bedrock"].append(blob)
			taken.append([c, r * 1.8])
			break

	# Loose props wait in dirt pockets: crates in the band, rocks up top.
	for k in amount("crate", n, 3, 5):
		_place(rng, taken, lv["crates"], Vector2(60, W - 60), Vector2(BAND_TOP - 60, BAND_BOTTOM), 44)
	for k in amount("boulder", n, 4, 4):
		_place(rng, taken, lv["boulders"], Vector2(40, W - 40), Vector2(300, 360), 34)
	return lv


static func _place(rng: RandomNumberGenerator, taken: Array, into: Array, xr: Vector2, yr: Vector2, r: float) -> void:
	for attempt in 40:
		var p := Vector2(rng.randf_range(xr.x, xr.y), rng.randf_range(yr.x, yr.y))
		if _is_free(taken, p, r):
			into.append(p)
			taken.append([p, r])
			return


## Places 1-2 glass bars across a row at height y, keeping gaps >= GAP.
## Flat bars may carry spikes once spikes have been around for a while.
static func _add_glass_row(rng: RandomNumberGenerator, lv: Dictionary, y: float, n: int, taken: Array) -> void:
	var x := rng.randf_range(20, 160)
	var count := rng.randi_range(1, 2)
	for i in count:
		var length := rng.randf_range(180, 300)
		if x + length > W - 20:
			break
		var spiky := n >= FEATURES["spikes"]["level"] + 3 and rng.randf() < 0.35
		var angle := 0.0 if spiky else rng.randf_range(-12, 12)
		var center := Vector2(x + length / 2.0, y + rng.randf_range(-20, 20))
		lv["bars"].append([center, length, angle])
		if spiky:
			lv["spikes"].append([center + Vector2(0, -17), length - 24])
		var k := 0.0
		while k <= length:
			taken.append([center + Vector2(k - length / 2.0, 0).rotated(deg_to_rad(angle)), 36.0])
			k += 50.0
		x += length + rng.randf_range(GAP, GAP + 80)


static func _pick_skins(rng: RandomNumberGenerator, count: int, first: int) -> Array:
	var rest: Array = range(Palette.SKINS.size())
	rest.erase(first)
	rest = _seeded_shuffle(rng, rest)
	return [first] + rest.slice(0, count - 1)


static func _seeded_shuffle(rng: RandomNumberGenerator, items: Array) -> Array:
	var a := items.duplicate()
	for i in range(a.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var t = a[i]
		a[i] = a[j]
		a[j] = t
	return a


static func _is_free(taken: Array, p: Vector2, r: float) -> bool:
	for t in taken:
		if p.distance_to(t[0]) < r + t[1]:
			return false
	return true
