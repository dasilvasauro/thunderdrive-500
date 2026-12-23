class_name TrackData
## Definitions and spline sampler for the 4 tracks.
## Each track is a closed Catmull-Rom spline sampled at uniform arc length.
## Control points: [x, y, z, bank_deg, half_width]

const TRACKS := [
	{
		"id": "daytona",
		"name": "DAYTONA TRI-OVAL",
		"subtitle": "STAGE 1 - CLASSIC TRI-OVAL",
		"difficulty": "BEGINNER",
		"theme": "daytona",
		"music": "music_race5",
		"song_title": "ROLLING THUNDER 500",
		"backdrop": "backdrop_daytona.png",
		"sky_top": Color("0a3288"),
		"sky_horizon": Color("a4d6f8"),
		"sun_color": Color("fff6e0"),
		"sun_energy": 1.40,
		"sun_rot": Vector3(-34.0, -40.0, 0.0),
		"ambient": Color("82a8ce"),
		"ambient_energy": 0.76,
		"fog_color": Color("9cccf0"),
		"fog_density": 0.00042,
		"ground_tex": "grass.png",
		"curb_tex": "curb_blue.png",
		"arcade_laps": 6,
		"start_time": 27.0,
		"cp_time": 16.5,
		"checkpoints": 2,
		"pit_side": -1, # inside = left (-Z in local right going +X)
		"pit_s_frac": [0.86, 0.14],
		"pit_box_frac": 0.01,
		"fireworks": true,
		"pts": [
			# Front tri-oval apex (start/finish at x=0, z=+275, moving +X counter-clockwise)
			[0.0, 0.0, 275.0, 18.0, 15.0],
			[165.0, 0.0, 248.0, 16.0, 15.0],
			[340.0, 0.0, 192.0, 14.0, 15.0],
			# Turn 1-2 (sweeping right-side banked 180° turn)
			[485.0, 0.0, 105.0, 28.0, 15.5],
			[545.0, 0.0, -35.0, 31.0, 15.5],
			[485.0, 0.0, -175.0, 28.0, 15.5],
			[350.0, 0.0, -245.0, 10.0, 15.0],
			# Long straight Back stretch (top, moving -X)
			[140.0, 0.0, -245.0, 3.0, 15.0],
			[-140.0, 0.0, -245.0, 3.0, 15.0],
			[-350.0, 0.0, -245.0, 10.0, 15.0],
			# Turn 3-4 (sweeping left-side banked 180° turn)
			[-485.0, 0.0, -175.0, 28.0, 15.5],
			[-545.0, 0.0, -35.0, 31.0, 15.5],
			[-485.0, 0.0, 105.0, 28.0, 15.5],
			# Sweeping back into front tri-oval
			[-340.0, 0.0, 192.0, 14.0, 15.0],
			[-165.0, 0.0, 248.0, 16.0, 15.0],
		],
	},
	{
		"id": "oval",
		"name": "SUNCOAST SPEEDWAY",
		"subtitle": "STAGE 2 - SPEEDWAY OVAL",
		"difficulty": "AMATEUR",
		"theme": "day",
		"music": "music_race1",
		"song_title": "SUNCOAST HIGHWAY",
		"backdrop": "backdrop_day.png",
		"sky_top": Color("0d3b9e"),
		"sky_horizon": Color("9ad4ff"),
		"sun_color": Color("fff4d6"),
		"sun_energy": 1.35,
		"sun_rot": Vector3(-38.0, -35.0, 0.0),
		"ambient": Color("7fa8d8"),
		"ambient_energy": 0.72,
		"fog_color": Color("8ec8ff"),
		"fog_density": 0.00055,
		"ground_tex": "grass.png",
		"curb_tex": "curb.png",
		"arcade_laps": 6,
		"start_time": 23.0,
		"cp_time": 13.0,
		"checkpoints": 2,
		"pit_side": -1, # inside = left (-X in local right)
		"pit_s_frac": [0.88, 0.14], # wraps across start/finish
		"pit_box_frac": 0.02,
		"fireworks": true,
		"pts": [
			# Front tri-oval straight (going -Z, inside is -X)
			[0.0, 0.0, 220.0, 6.0, 14.0],
			[18.0, 0.0, 60.0, 10.0, 14.0],
			[18.0, 0.0, -60.0, 10.0, 14.0],
			[0.0, 0.0, -220.0, 6.0, 14.0],
			# Turn 1-2 (left turn around -X)
			[-55.0, 0.0, -365.0, 22.0, 14.5],
			[-180.0, 0.0, -430.0, 24.0, 14.5],
			[-310.0, 0.0, -370.0, 22.0, 14.5],
			# Backstretch (going +Z)
			[-365.0, 0.0, -210.0, 4.0, 14.0],
			[-365.0, 0.0, 0.0, 2.0, 14.0],
			[-365.0, 0.0, 210.0, 4.0, 14.0],
			# Turn 3-4 (left turn back to frontstretch)
			[-310.0, 0.0, 370.0, 22.0, 14.5],
			[-180.0, 0.0, 430.0, 24.0, 14.5],
			[-55.0, 0.0, 365.0, 22.0, 14.5],
		],
	},
	{
		"id": "canyon",
		"name": "RED ROCK CANYON",
		"subtitle": "STAGE 3 - ROAD COURSE",
		"difficulty": "ADVANCED",
		"theme": "canyon",
		"music": "music_race2",
		"song_title": "CANYON GALLOP",
		"backdrop": "backdrop_canyon.png",
		"sky_top": Color("164ca8"),
		"sky_horizon": Color("f6c28b"),
		"sun_color": Color("ffd79c"),
		"sun_energy": 1.35,
		"sun_rot": Vector3(-26.0, 40.0, 0.0),
		"ambient": Color("c49272"),
		"ambient_energy": 0.65,
		"fog_color": Color("dfab80"),
		"fog_density": 0.0007,
		"ground_tex": "sand.png",
		"curb_tex": "curb.png",
		"arcade_laps": 3,
		"start_time": 27.0,
		"cp_time": 16.5,
		"checkpoints": 2,
		"pit_side": -1,
		"pit_s_frac": [0.91, 0.09],
		"pit_box_frac": 0.01,
		"fireworks": false,
		"pts": [
			[0.0, 0.0, 220.0, 0.0, 12.5],
			[0.0, 0.0, 0.0, 0.0, 12.5],
			[0.0, 0.0, -220.0, 0.0, 12.5],
			[-55.0, 4.0, -370.0, 10.0, 12.5],
			[-175.0, 10.0, -430.0, 8.0, 12.5],
			[-295.0, 16.0, -365.0, -8.0, 12.5],
			[-355.0, 22.0, -235.0, -10.0, 12.5],
			[-450.0, 26.0, -130.0, 10.0, 12.5],
			[-535.0, 24.0, 20.0, 12.0, 12.5],
			[-490.0, 18.0, 180.0, 10.0, 12.5],
			[-365.0, 12.0, 225.0, -8.0, 12.5],
			[-285.0, 8.0, 175.0, -8.0, 12.5],
			[-225.0, 4.0, 285.0, 10.0, 12.5],
			[-155.0, 2.0, 395.0, 12.0, 12.5],
			[-45.0, 0.0, 355.0, 8.0, 12.5],
		],
	},
	{
		"id": "city",
		"name": "NEON METRO GP",
		"subtitle": "STAGE 4 - NIGHT STREET",
		"difficulty": "EXPERT",
		"theme": "night",
		"music": "music_race3",
		"song_title": "MIDNIGHT NEON DRIVE",
		"backdrop": "backdrop_night.png",
		"sky_top": Color("0a0e22"),
		"sky_horizon": Color("251b4d"),
		"sun_color": Color("8cb8ff"),
		"sun_energy": 0.65,
		"sun_rot": Vector3(-55.0, -25.0, 0.0),
		"ambient": Color("445290"),
		"ambient_energy": 0.78,
		"fog_color": Color("1a183b"),
		"fog_density": 0.0011,
		"ground_tex": "concrete.png",
		"curb_tex": "curb_blue.png",
		"arcade_laps": 3,
		"start_time": 24.5,
		"cp_time": 14.5,
		"checkpoints": 2,
		"pit_side": -1,
		"pit_s_frac": [0.90, 0.09],
		"pit_box_frac": 0.01,
		"fireworks": true,
		"pts": [
			[0.0, 0.0, 210.0, 0.0, 11.5],
			[0.0, 0.0, 0.0, 0.0, 11.5],
			[0.0, 0.0, -210.0, 0.0, 11.5],
			[-30.0, 0.0, -335.0, 5.0, 11.5],
			[-150.0, 0.0, -370.0, 5.0, 11.5],
			[-240.0, 0.0, -295.0, -5.0, 11.5],
			[-265.0, 0.0, -175.0, -4.0, 11.5],
			[-370.0, 0.0, -120.0, 6.0, 11.5],
			[-445.0, 2.0, -15.0, 6.0, 11.5],
			[-415.0, 4.0, 125.0, 5.0, 11.5],
			[-310.0, 2.0, 195.0, -5.0, 11.5],
			[-270.0, 0.0, 315.0, 6.0, 11.5],
			[-160.0, 0.0, 370.0, 6.0, 11.5],
			[-45.0, 0.0, 330.0, 5.0, 11.5],
		],
	},
	{
		"id": "super",
		"name": "ARIZONA 500 DOME",
		"subtitle": "STAGE 5 - SUPEROVAL",
		"difficulty": "PRO",
		"theme": "twilight",
		"music": "music_race4",
		"song_title": "DESERT BOOGIE 500",
		"backdrop": "backdrop_twilight.png",
		"sky_top": Color("0d1236"),
		"sky_horizon": Color("ff7846"),
		"sun_color": Color("ff9d5c"),
		"sun_energy": 1.15,
		"sun_rot": Vector3(-16.0, -110.0, 0.0),
		"ambient": Color("8e5e7a"),
		"ambient_energy": 0.72,
		"fog_color": Color("9b5264"),
		"fog_density": 0.0006,
		"ground_tex": "grass.png",
		"curb_tex": "curb_blue.png",
		"arcade_laps": 5,
		"start_time": 26.5,
		"cp_time": 16.5,
		"checkpoints": 2,
		"pit_side": -1,
		"pit_s_frac": [0.90, 0.12],
		"pit_box_frac": 0.02,
		"fireworks": true,
		"pts": [
			[0.0, 0.0, 300.0, 6.0, 15.0],
			[0.0, 0.0, 0.0, 6.0, 15.0],
			[0.0, 0.0, -300.0, 6.0, 15.0],
			[-75.0, 0.0, -490.0, 26.0, 15.5],
			[-240.0, 0.0, -565.0, 28.0, 15.5],
			[-415.0, 0.0, -490.0, 26.0, 15.5],
			[-490.0, 0.0, -295.0, 6.0, 15.0],
			[-490.0, 0.0, 0.0, 4.0, 15.0],
			[-490.0, 0.0, 295.0, 6.0, 15.0],
			[-415.0, 0.0, 490.0, 26.0, 15.5],
			[-240.0, 0.0, 565.0, 28.0, 15.5],
			[-75.0, 0.0, 490.0, 26.0, 15.5],
		],
	},
]


## Baked runtime representation of a track spline.
class BakedTrack:
	var def: Dictionary
	var length: float = 0.0
	var step: float = 4.0
	var count: int = 0
	var pos: PackedVector3Array
	var fwd: PackedVector3Array
	var right: PackedVector3Array
	var up: PackedVector3Array
	var bank: PackedFloat32Array
	var width: PackedFloat32Array
	var curv: PackedFloat32Array
	var pit_start: float = 0.0
	var pit_end: float = 0.0
	var pit_box_s: float = 0.0
	var pit_side: float = -1.0
	var pit_offset: float = 19.5
	var checkpoints: PackedFloat32Array

	func wrap_s(s: float) -> float:
		var r := fmod(s, length)
		return r + length if r < 0.0 else r

	func sample(s: float) -> Dictionary:
		var ws := wrap_s(s)
		var fi := ws / step
		var i0 := int(floor(fi)) % count
		var i1 := (i0 + 1) % count
		var t: float = fi - floor(fi)
		var p := pos[i0].lerp(pos[i1], t)
		var f := fwd[i0].lerp(fwd[i1], t).normalized()
		var u := up[i0].lerp(up[i1], t).normalized()
		var r := f.cross(u).normalized()
		u = r.cross(f).normalized()
		return {
			"pos": p,
			"fwd": f,
			"right": r,
			"up": u,
			"bank": lerpf(bank[i0], bank[i1], t),
			"width": lerpf(width[i0], width[i1], t),
			"curv": lerpf(curv[i0], curv[i1], t),
		}

	func to_world(s: float, lat: float, height := 0.0) -> Vector3:
		var d := sample(s)
		return (d.pos as Vector3) + (d.right as Vector3) * lat + (d.up as Vector3) * height

	func pit_total_len() -> float:
		if pit_start > pit_end:
			return (length - pit_start) + pit_end
		return pit_end - pit_start

	func pit_dist_in(s: float) -> float:
		var ws := wrap_s(s)
		if pit_start > pit_end:
			if ws >= pit_start:
				return ws - pit_start
			elif ws <= pit_end:
				return (length - pit_start) + ws
			return -1.0
		if ws < pit_start or ws > pit_end:
			return -1.0
		return ws - pit_start

	func pit_entry_len() -> float:
		return minf(72.0, pit_total_len() * 0.24)

	func pit_exit_len() -> float:
		return minf(72.0, pit_total_len() * 0.24)

	func is_pit_entry_mouth(s: float) -> bool:
		var d := pit_dist_in(s)
		return d >= 4.0 and d <= pit_entry_len()

	func pit_approach_dist(s: float) -> float:
		var ws := wrap_s(s)
		var d := pit_start - ws
		if d < -length * 0.5:
			d += length
		elif d > length * 0.5:
			d -= length
		return d

	## Returns 0..1 blending factor for pit lane visibility/existence at s.
	func pit_blend(s: float) -> float:
		var dist_in := pit_dist_in(s)
		if dist_in < 0.0:
			return 0.0
		var total_len := pit_total_len()
		var ent := pit_entry_len()
		var ext := pit_exit_len()
		if dist_in < ent:
			return smoothstep(0.0, ent, dist_in)
		if dist_in > total_len - ext:
			return smoothstep(total_len, total_len - ext, dist_in)
		return 1.0

	func is_in_pit_zone(s: float) -> bool:
		return pit_blend(s) > 0.02

	func pit_lane_center(s: float) -> float:
		var d := sample(s)
		var b := pit_blend(s)
		var w := float(d.width)
		var target: float = pit_side * (w + 7.5)
		var edge: float = pit_side * (w - 2.0)
		return lerpf(edge, target, b)

	## Normalized 2D points for minimap drawing (0..1 range, preserving aspect).
	func minimap_points(samples := 96) -> PackedVector2Array:
		var raw: Array[Vector2] = []
		var mn := Vector2(INF, INF)
		var mx := Vector2(-INF, -INF)
		for i in samples:
			var p: Vector3 = sample(float(i) / float(samples) * length).pos
			var v := Vector2(p.x, p.z)
			raw.append(v)
			mn.x = minf(mn.x, v.x); mn.y = minf(mn.y, v.y)
			mx.x = maxf(mx.x, v.x); mx.y = maxf(mx.y, v.y)
		var sz := mx - mn
		var span := maxf(sz.x, sz.y)
		var off := (Vector2(span, span) - sz) * 0.5
		var out := PackedVector2Array()
		for v in raw:
			out.append((v - mn + off) / maxf(span, 1.0))
		return out


static func _catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


static func _catmull_f(p0: float, p1: float, p2: float, p3: float, t: float) -> float:
	var t2 := t * t
	var t3 := t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)


static func bake(index: int, step := 4.0) -> BakedTrack:
	var def: Dictionary = TRACKS[clampi(index, 0, TRACKS.size() - 1)]
	var ctrl: Array = def.pts
	var n := ctrl.size()
	# Dense oversample first so we can resample at uniform arc length.
	var sub := 24
	var raw_p: Array[Vector3] = []
	var raw_b: Array[float] = []
	var raw_w: Array[float] = []
	var raw_s: Array[float] = [0.0]
	for i in n:
		var c0: Array = ctrl[(i - 1 + n) % n]
		var c1: Array = ctrl[i]
		var c2: Array = ctrl[(i + 1) % n]
		var c3: Array = ctrl[(i + 2) % n]
		var v0 := Vector3(c0[0], c0[1], c0[2])
		var v1 := Vector3(c1[0], c1[1], c1[2])
		var v2 := Vector3(c2[0], c2[1], c2[2])
		var v3 := Vector3(c3[0], c3[1], c3[2])
		for j in sub:
			var t := float(j) / float(sub)
			var p := _catmull(v0, v1, v2, v3, t)
			var b := _catmull_f(c0[3], c1[3], c2[3], c3[3], t)
			var w := _catmull_f(c0[4], c1[4], c2[4], c3[4], t)
			if raw_p.size() > 0:
				raw_s.append(raw_s[-1] + raw_p[-1].distance_to(p))
			raw_p.append(p)
			raw_b.append(b)
			raw_w.append(w)
	var total := raw_s[-1] + raw_p[-1].distance_to(raw_p[0])
	var count := maxi(64, int(round(total / step)))
	var real_step := total / float(count)

	var bt := BakedTrack.new()
	bt.def = def
	bt.length = total
	bt.step = real_step
	bt.count = count
	bt.pos.resize(count)
	bt.fwd.resize(count)
	bt.right.resize(count)
	bt.up.resize(count)
	bt.bank.resize(count)
	bt.width.resize(count)
	bt.curv.resize(count)

	var r_idx := 0
	var rn := raw_p.size()
	for i in count:
		var target_s := float(i) * real_step
		while r_idx + 1 < rn and raw_s[r_idx + 1] < target_s:
			r_idx += 1
		var s0 := raw_s[r_idx]
		var s1 := raw_s[r_idx + 1] if r_idx + 1 < rn else total
		var i1 := (r_idx + 1) % rn
		var k := clampf((target_s - s0) / maxf(s1 - s0, 0.0001), 0.0, 1.0)
		bt.pos[i] = raw_p[r_idx].lerp(raw_p[i1], k)
		bt.bank[i] = deg_to_rad(lerpf(raw_b[r_idx], raw_b[i1], k))
		bt.width[i] = lerpf(raw_w[r_idx], raw_w[i1], k)

	# Elevate centerline wherever track is banked so the inner road edge AND pit lane stay above ground
	var extra_y: Array[float] = []
	extra_y.resize(count)
	for i in count:
		extra_y[i] = sin(absf(bt.bank[i])) * (bt.width[i] + 14.5) + 0.65
	for _pass in 3:
		var sm: Array[float] = []
		sm.resize(count)
		for i in count:
			var a := extra_y[(i - 1 + count) % count]
			var b := extra_y[i]
			var c := extra_y[(i + 1) % count]
			sm[i] = maxf(b, (a + b * 2.0 + c) * 0.25)
		extra_y = sm
	for i in count:
		var p := bt.pos[i]
		p.y += extra_y[i]
		bt.pos[i] = p

	# Compute tangent frames and signed horizontal curvature.
	for i in count:
		var prev := bt.pos[(i - 1 + count) % count]
		var next := bt.pos[(i + 1) % count]
		var f := (next - prev).normalized()
		var r := f.cross(Vector3.UP).normalized()
		var u := r.cross(f).normalized()
		# Apply banking rotation around forward axis.
		# Positive bank tilts the outer (+r) side UP on left turns -> rotate around f by -bank.
		var b_rad := bt.bank[i]
		r = r.rotated(f, -b_rad).normalized()
		u = r.cross(f).normalized()
		bt.fwd[i] = f
		bt.right[i] = r
		bt.up[i] = u

	for i in count:
		var f0 := bt.fwd[(i - 2 + count) % count]
		var f1 := bt.fwd[(i + 2) % count]
		var df := (f1 - f0) / (4.0 * real_step)
		bt.curv[i] = df.dot(bt.right[i])

	bt.pit_side = float(def.pit_side)
	bt.pit_start = float(def.pit_s_frac[0]) * total
	bt.pit_end = float(def.pit_s_frac[1]) * total
	bt.pit_box_s = float(def.pit_box_frac) * total

	var cp_n := int(def.checkpoints)
	for c in range(1, cp_n):
		bt.checkpoints.append(float(c) / float(cp_n) * total)
	return bt
