class_name CarsData
## Car specs, rivals, driver names and livery definitions.

# ALL cars share the exact sculpted Daytona USA stock-car geometry (model 0);
# they differ in performance tuning and liveries (Rivals get standout paint jobs).
const CARS := [
	{"name": "STALLION #41", "model": 0, "desc": "CLÁSSICO EQUILIBRADO",
	 "top": 318.0, "accel": 1.0, "grip": 1.0, "handling": 1.0, "mass": 1.0,
	 "bars": [3, 3, 3, 3]},
	{"name": "SCORPIO #77", "model": 0, "desc": "VELOCIDADE MÁXIMA",
	 "top": 333.0, "accel": 0.92, "grip": 0.93, "handling": 0.94, "mass": 0.95,
	 "bars": [5, 2, 2, 3]},
	{"name": "THUNDER #42", "model": 0, "desc": "TORQUE BRUTO",
	 "top": 313.0, "accel": 1.16, "grip": 0.97, "handling": 0.9, "mass": 1.3,
	 "bars": [2, 5, 3, 2]},
	{"name": "PHANTOM #01", "model": 0, "desc": "MESTRE DAS CURVAS",
	 "top": 314.0, "accel": 1.02, "grip": 1.1, "handling": 1.14, "mass": 0.9,
	 "bars": [3, 3, 5, 5]},
]

const PALETTE := [
	Color("e61c1c"), Color("ffd800"), Color("1444e8"), Color("10a838"), Color("ff7a00"),
	Color("f2f4f8"), Color("181a22"), Color("8a18d0"), Color("00c8e8"), Color("ff3c9c"),
	Color("b6bac6"), Color("7a1010"), Color("004a20"), Color("0a1a60"), Color("c8ff00"),
	Color("ffb070"),
]

# Player liveries: 4 per car  [c1, c2, c3, pattern, number, sponsor, sponsor2]
const PLAYER_LIVERIES := [
	[[0, 2, 1, 0, 41, 0, 5], [2, 5, 0, 4, 24, 3, 6], [6, 4, 1, 2, 3, 15, 1], [5, 0, 13, 5, 11, 10, 8]],
	[[0, 1, 5, 1, 77, 4, 0], [8, 13, 5, 6, 9, 7, 9], [9, 6, 5, 2, 69, 14, 2], [3, 1, 6, 3, 20, 1, 11]],
	[[4, 6, 5, 4, 42, 12, 3], [11, 1, 5, 3, 88, 2, 13], [13, 5, 0, 0, 43, 6, 4], [14, 6, 7, 1, 17, 8, 10]],
	[[5, 2, 9, 5, 1, 9, 12], [7, 1, 5, 4, 31, 11, 0], [6, 9, 8, 2, 6, 13, 7], [12, 14, 5, 0, 55, 5, 15]],
]

const RIVALS := [
	{"name": "ROCKET RICO", "full": "RICO VALENTE", "car": 0, "liv": [0, 1, 5, 7, 7, 4, 0],
	 "skill": 1.025, "aggr": 0.95, "portrait": 0,
	 "taunts": ["ATÉ LOGO, NOVATO!", "LENTO DEMAIS, AMIGO!", "COME MINHA POEIRA!", "ESSA PISTA É MINHA!"]},
	{"name": "MAD DOG KRUGER", "full": "MAX KRUGER", "car": 2, "liv": [6, 4, 1, 7, 66, 15, 12],
	 "skill": 0.975, "aggr": 1.0, "portrait": 1,
	 "taunts": ["SAI DA FRENTE!", "VOU TE JOGAR NO MURO!", "BATE E PASSA, GAROTO!", "GRRRAAAH!"]},
	{"name": "SAKURA HAYASHI", "full": "SAKURA HAYASHI", "car": 3, "liv": [5, 9, 7, 7, 3, 13, 9],
	 "skill": 1.042, "aggr": 0.65, "portrait": 2,
	 "taunts": ["PRECISÃO VENCE FORÇA.", "ME ALCANÇA SE PUDER.", "BOA TENTATIVA.", "PREVISÍVEL DEMAIS."]},
	{"name": "DUKE BRANNIGAN", "full": "DUKE BRANNIGAN", "car": 2, "liv": [2, 1, 5, 1, 12, 2, 6],
	 "skill": 0.995, "aggr": 0.78, "portrait": 3,
	 "taunts": ["SEGURA ESSE VÁCUO!", "PRO FIM DA FILA, GAROTO!", "SEGURA O CHAPÉU!", "REI DO VÁCUO!"]},
	{"name": "ICE NOVAK", "full": "VIKTOR NOVAK", "car": 1, "liv": [13, 8, 5, 7, 99, 7, 14],
	 "skill": 1.055, "aggr": 0.85, "portrait": 4,
	 "taunts": ["FRIO COMO GELO.", "FREIA CEDO DEMAIS.", "NADA PESSOAL.", "...PATÉTICO."]},
	{"name": "LUCKY JOE", "full": "JOE McCALL", "car": 3, "liv": [3, 14, 1, 3, 8, 11, 3],
	 "skill": 0.950, "aggr": 0.80, "portrait": 5,
	 "taunts": ["A SORTE TÁ COMIGO!", "UHUUL! LÁ VOU EU!", "TREVO NA VEIA!", "HA! TE PEGUEI!"]},
]

const DRIVER_NAMES := [
	"B.HARLAN", "T.MERCER", "J.COLT", "R.DAWSON", "K.WEBB", "L.PRATT", "D.ROURKE", "S.KANE",
	"M.ORTEGA", "P.VANCE", "C.BRODY", "H.FLYNN", "N.SAXON", "G.REESE", "A.TANAKA", "F.MORAES",
	"W.STONE", "E.HALE", "V.CRUZ", "O.LANG", "Z.PIKE", "I.MARSH", "U.KESSLER", "Y.ROSSI",
	"Q.BAXTER", "R.SILVA", "T.DUNN", "J.KNOX", "B.CARVER", "K.ODELL", "L.FENWICK", "D.VOSS",
	"S.HAYES", "M.QUINN", "P.ROCHA", "C.LOWE", "H.GRANT", "N.BOYD", "G.FOX", "A.WOLFE",
]

const DIFF_PACE := [0.93, 1.015, 1.065, 1.115]
const DIFF_AGGR := [0.35, 0.65, 0.9, 1.0]
const DIFF_TIME := [1.18, 1.00, 0.92, 0.85]


static func livery_from_array(a: Array, is_rival := false) -> Dictionary:
	var c1: Color = PALETTE[a[0]]
	var num_col := Color(1.0, 0.92, 0.14) if c1.get_luminance() < 0.5 else Color(0.95, 0.14, 0.14)
	if is_rival:
		num_col = Color(1.0, 0.96, 0.25)
	return {
		"c1": c1, "c2": PALETTE[a[1]], "c3": PALETTE[a[2]],
		"skirt": PALETTE[10] if not is_rival else PALETTE[6],
		"num_col": num_col,
		"pattern": int(a[3]), "number": int(a[4]), "sponsor": int(a[5]), "sponsor2": int(a[6]),
		"is_rival": is_rival,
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
