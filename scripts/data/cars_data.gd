class_name CarsData
## Car specs, rivals, driver names and livery definitions.

# model: 0 STALLION coupe, 1 VIPER wedge, 2 BRUISER fastback, 3 PHANTOM sleek
const CARS := [
	{"name": "STALLION GT", "model": 0, "desc": "BALANCED STOCK CAR",
	 "top": 318.0, "accel": 1.0, "grip": 1.0, "handling": 1.0, "mass": 1.0,
	 "bars": [3, 3, 3, 3]},
	{"name": "VIPER X", "model": 1, "desc": "TOP SPEED MONSTER",
	 "top": 333.0, "accel": 0.92, "grip": 0.93, "handling": 0.94, "mass": 0.95,
	 "bars": [5, 2, 2, 3]},
	{"name": "BRUISER 427", "model": 2, "desc": "BRUTAL TORQUE + HEAVY",
	 "top": 313.0, "accel": 1.16, "grip": 0.97, "handling": 0.9, "mass": 1.3,
	 "bars": [2, 5, 3, 2]},
	{"name": "PHANTOM RS", "model": 3, "desc": "CORNER CARVER",
	 "top": 314.0, "accel": 1.02, "grip": 1.1, "handling": 1.14, "mass": 0.9,
	 "bars": [3, 3, 5, 5]},
]

const PALETTE := [
	Color("e01818"), Color("ffd800"), Color("1848e0"), Color("10a838"), Color("ff7a00"),
	Color("f0f0f0"), Color("181818"), Color("8a18d0"), Color("00c8e8"), Color("ff3c9c"),
	Color("a0a0b0"), Color("7a1010"), Color("004a20"), Color("0a1a60"), Color("c8ff00"),
	Color("ffb070"),
]

# Player liveries: 4 per car  [c1, c2, c3, pattern, number, sponsor, sponsor2]
const PLAYER_LIVERIES := [
	[[0, 1, 2, 1, 41, 0, 5], [2, 5, 0, 5, 24, 3, 6], [6, 4, 1, 3, 3, 15, 1], [5, 0, 13, 4, 11, 10, 8]],
	[[1, 6, 0, 7, 77, 4, 0], [8, 13, 5, 2, 9, 7, 9], [9, 6, 5, 3, 69, 14, 2], [3, 1, 6, 6, 20, 1, 11]],
	[[4, 6, 5, 2, 42, 12, 3], [11, 1, 5, 7, 88, 2, 13], [13, 5, 0, 5, 43, 6, 4], [14, 6, 7, 1, 17, 8, 10]],
	[[5, 2, 9, 4, 1, 9, 12], [7, 1, 5, 2, 31, 11, 0], [6, 9, 8, 6, 6, 13, 7], [12, 15, 5, 1, 55, 5, 15]],
]

const RIVALS := [
	{"name": "ROCKET RICO", "full": "RICO VALENTE", "car": 1, "liv": [0, 6, 1, 3, 7, 4, 0],
	 "skill": 1.035, "aggr": 0.95, "portrait": 0,
	 "taunts": ["SEE YA, ROOKIE!", "TOO SLOW, AMIGO!", "EAT MY DUST!", "THIS TRACK IS MINE!"]},
	{"name": "MAD DOG KRUGER", "full": "MAX KRUGER", "car": 2, "liv": [6, 4, 5, 7, 66, 15, 12],
	 "skill": 1.02, "aggr": 1.0, "portrait": 1,
	 "taunts": ["OUTTA MY WAY!", "I'LL PUT YOU IN THE WALL!", "BUMP AND RUN, BABY!", "GRRRAAAH!"]},
	{"name": "SAKURA HAYASHI", "full": "SAKURA HAYASHI", "car": 3, "liv": [5, 9, 6, 4, 3, 13, 9],
	 "skill": 1.04, "aggr": 0.6, "portrait": 2,
	 "taunts": ["PRECISION BEATS POWER.", "CATCH ME IF YOU CAN.", "NICE TRY.", "TOO PREDICTABLE."]},
	{"name": "DUKE BRANNIGAN", "full": "DUKE BRANNIGAN", "car": 0, "liv": [2, 1, 5, 5, 12, 2, 6],
	 "skill": 1.025, "aggr": 0.75, "portrait": 3,
	 "taunts": ["YEEHAW! DRAFT THIS!", "BACK OF THE LINE, KID!", "HOLD ON TO YER HAT!", "SLIPSTREAM KING!"]},
	{"name": "ICE NOVAK", "full": "VIKTOR NOVAK", "car": 1, "liv": [8, 13, 5, 6, 99, 7, 14],
	 "skill": 1.045, "aggr": 0.85, "portrait": 4,
	 "taunts": ["COLD AS ICE.", "YOU BRAKE TOO EARLY.", "NOTHING PERSONAL.", "...PATHETIC."]},
	{"name": "LUCKY JOE", "full": "JOE McCALL", "car": 2, "liv": [3, 5, 1, 2, 8, 11, 3],
	 "skill": 1.02, "aggr": 0.8, "portrait": 5,
	 "taunts": ["LUCK'S ON MY SIDE!", "WOOHOO! HERE I COME!", "FOUR LEAF POWER!", "HA! GOTCHA!"]},
]

const DRIVER_NAMES := [
	"B.HARLAN", "T.MERCER", "J.COLT", "R.DAWSON", "K.WEBB", "L.PRATT", "D.ROURKE", "S.KANE",
	"M.ORTEGA", "P.VANCE", "C.BRODY", "H.FLYNN", "N.SAXON", "G.REESE", "A.TANAKA", "F.MORAES",
	"W.STONE", "E.HALE", "V.CRUZ", "O.LANG", "Z.PIKE", "I.MARSH", "U.KESSLER", "Y.ROSSI",
	"Q.BAXTER", "R.SILVA", "T.DUNN", "J.KNOX", "B.CARVER", "K.ODELL", "L.FENWICK", "D.VOSS",
	"S.HAYES", "M.QUINN", "P.ROCHA", "C.LOWE", "H.GRANT", "N.BOYD", "G.FOX", "A.WOLFE",
]

const DIFF_PACE := [0.905, 0.955, 0.99, 1.02]
const DIFF_AGGR := [0.35, 0.65, 0.9, 1.0]
const DIFF_TIME := [1.3, 1.0, 0.9, 0.82]


static func livery_from_array(a: Array) -> Dictionary:
	return {
		"c1": PALETTE[a[0]], "c2": PALETTE[a[1]], "c3": PALETTE[a[2]],
		"pattern": int(a[3]), "number": int(a[4]), "sponsor": int(a[5]), "sponsor2": int(a[6]),
		"key": "%d-%d-%d-%d" % [a[0], a[1], a[2], a[3]],
	}


## Builds a field of unique liveries. `taken` holds already used keys/numbers.
static func generate_unique_livery(rng: RandomNumberGenerator, used_keys: Dictionary, used_numbers: Dictionary) -> Dictionary:
	for attempt in 400:
		var c1 := rng.randi_range(0, PALETTE.size() - 1)
		var c2 := rng.randi_range(0, PALETTE.size() - 1)
		var c3 := rng.randi_range(0, PALETTE.size() - 1)
		if c1 == c2 or c2 == c3 or c1 == c3:
			continue
		# keep contrast between the two main colours
		if (PALETTE[c1] as Color).get_luminance() - (PALETTE[c2] as Color).get_luminance() == 0.0:
			continue
		var pat := rng.randi_range(0, 7)
		var key := "%d-%d-%d-%d" % [c1, c2, c3, pat]
		var key2 := "%d-%d-%d" % [c1, c2, pat]
		if used_keys.has(key) or used_keys.has(key2):
			continue
		var num := rng.randi_range(1, 99)
		var guard := 0
		while used_numbers.has(num) and guard < 200:
			num = rng.randi_range(1, 99)
			guard += 1
		used_keys[key] = true
		used_keys[key2] = true
		used_numbers[num] = true
		return livery_from_array([c1, c2, c3, pat, num, rng.randi_range(0, 15), rng.randi_range(0, 15)])
	return livery_from_array([rng.randi_range(0, 15), 6, 5, 0, rng.randi_range(100, 199), 0, 1])


static func register(liv: Dictionary, used_keys: Dictionary, used_numbers: Dictionary) -> void:
	used_keys[liv.key] = true
	used_numbers[liv.number] = true
