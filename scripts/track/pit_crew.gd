class_name PitCrew
extends Node3D
## Animated 3D low-poly pit crew stationed at the player's pit box.
## 4 crew members: Front Jack Man, Left Tire Changer, Right Tire Changer, Lollipop Man.

var _crew: Array[Node3D] = []
var _lollipop: Node3D
var _active := false
var _phase := 0.0
var _car_lifted := false


func build(suit_color: Color) -> void:
	var mat_suit := StandardMaterial3D.new()
	mat_suit.albedo_color = suit_color
	mat_suit.roughness = 0.7
	var mat_helm := StandardMaterial3D.new()
	mat_helm.albedo_color = Color.WHITE
	mat_helm.roughness = 0.3
	var mat_dark := StandardMaterial3D.new()
	mat_dark.albedo_color = Color(0.12, 0.12, 0.14)
	var mat_sign := StandardMaterial3D.new()
	mat_sign.albedo_color = Color(1.0, 0.15, 0.1)
	mat_sign.emission_enabled = true
	mat_sign.emission = Color(1.0, 0.15, 0.1)
	mat_sign.emission_energy_multiplier = 0.8

	# Positions in pit-box local space: +Z is behind car, -Z is front of car, +X right, -X left
	var spots := [
		Vector3(0.0, 0.0, -3.1),   # 0: Front jack man
		Vector3(-2.1, 0.0, -0.3),  # 1: Left tire changer
		Vector3(2.1, 0.0, -0.3),   # 2: Right tire changer
		Vector3(-1.4, 0.0, -3.6),  # 3: Lollipop man
	]
	for i in spots.size():
		var m := _make_figure(mat_suit, mat_helm, mat_dark, i == 3, mat_sign)
		m.position = spots[i]
		m.set_meta("home", spots[i])
		if i == 1:
			m.rotation.y = PI * 0.5
		elif i == 2:
			m.rotation.y = -PI * 0.5
		add_child(m)
		_crew.append(m)


func _make_figure(mat_suit: Material, mat_helm: Material, mat_dark: Material, has_lollipop: bool, mat_sign: Material) -> Node3D:
	var root := Node3D.new()
	# Legs
	for sx in [-0.14, 0.14]:
		var leg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.18, 0.75, 0.2)
		leg.mesh = bm
		leg.material_override = mat_dark
		leg.position = Vector3(sx, 0.375, 0)
		root.add_child(leg)
	# Torso
	var torso := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.5, 0.65, 0.28)
	torso.mesh = tm
	torso.material_override = mat_suit
	torso.position = Vector3(0, 1.05, 0)
	root.add_child(torso)
	# Helmet
	var head := MeshInstance3D.new()
	var hm := BoxMesh.new()
	hm.size = Vector3(0.32, 0.32, 0.34)
	head.mesh = hm
	head.material_override = mat_helm
	head.position = Vector3(0, 1.56, 0)
	root.add_child(head)
	# Arms (pivoted at shoulder)
	var arms := Node3D.new()
	arms.name = "Arms"
	arms.position = Vector3(0, 1.28, 0)
	for sx in [-0.32, 0.32]:
		var arm := MeshInstance3D.new()
		var am := BoxMesh.new()
		am.size = Vector3(0.14, 0.52, 0.16)
		arm.mesh = am
		arm.material_override = mat_suit
		arm.position = Vector3(sx, -0.2, 0.14)
		arm.rotation.x = -0.6
		arms.add_child(arm)
	if has_lollipop:
		var stick := Node3D.new()
		stick.position = Vector3(0.32, -0.1, 0.35)
		var pole := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(0.05, 1.6, 0.05)
		pole.mesh = pm
		pole.material_override = mat_helm
		pole.position = Vector3(0, 0.5, 0)
		stick.add_child(pole)
		var disc := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 0.28
		dm.bottom_radius = 0.28
		dm.height = 0.06
		dm.radial_segments = 10
		disc.mesh = dm
		disc.material_override = mat_sign
		disc.rotation.x = PI * 0.5
		disc.position = Vector3(0, 1.35, 0)
		disc.name = "Disc"
		stick.add_child(disc)
		arms.add_child(stick)
		_lollipop = stick
	root.add_child(arms)
	return root


func start_service() -> void:
	_active = true
	_phase = 0.0
	_car_lifted = false


func stop_service() -> void:
	_active = false
	_car_lifted = false
	for m in _crew:
		m.position = m.get_meta("home")
		m.scale = Vector3.ONE
		var arms := m.get_node_or_null("Arms")
		if arms:
			arms.rotation = Vector3.ZERO


func update_service(t_norm: float, delta: float) -> void:
	# t_norm goes 0.0 -> 1.0 over the ~2.4s pit stop
	_phase += delta
	if not _active:
		# Idle animation: slight bounce / waving car in
		for i in _crew.size():
			var m := _crew[i]
			var home: Vector3 = m.get_meta("home")
			m.position = home + Vector3(0, absf(sin(_phase * 4.5 + i)) * 0.08, 0)
			if i == 3:
				var arms := m.get_node_or_null("Arms")
				if arms:
					arms.rotation.x = sin(_phase * 7.0) * 0.45
		return

	# Active service:
	# 0.00 - 0.18: Crew rushes in toward car
	# 0.18 - 0.78: Jack up + air wrenches buzzing (crouch & vibrate)
	# 0.78 - 1.00: Jack drops, crew steps back, lollipop flips UP & turns green
	var rush := clampf(t_norm / 0.18, 0.0, 1.0)
	var back := clampf((t_norm - 0.80) / 0.20, 0.0, 1.0)
	var close := rush * (1.0 - back)
	for i in _crew.size():
		var m := _crew[i]
		var home: Vector3 = m.get_meta("home")
		var target := home
		if i == 0:
			target = Vector3(0.0, 0.0, -2.25)
		elif i == 1:
			target = Vector3(-1.35, 0.0, -0.3)
		elif i == 2:
			target = Vector3(1.35, 0.0, -0.3)
		elif i == 3:
			target = Vector3(-1.1, 0.0, -3.1)
		m.position = home.lerp(target, close)
		var arms := m.get_node_or_null("Arms")
		if t_norm > 0.18 and t_norm < 0.78:
			# Working hard! Crouch + air-gun vibration
			if i == 1 or i == 2:
				m.scale = Vector3(1.05, 0.78, 1.05)
				m.position.x += sin(_phase * 55.0 + i) * 0.04
				if arms:
					arms.rotation.x = 0.6 + sin(_phase * 48.0) * 0.18
			elif i == 0:
				m.scale = Vector3(1.0, 0.85, 1.0)
				if arms:
					arms.rotation.x = -0.3 + sin(_phase * 14.0) * 0.25
		else:
			m.scale = Vector3.ONE
			if arms:
				if i == 3 and t_norm >= 0.78:
					arms.rotation.x = -1.25 # raise lollipop!
				else:
					arms.rotation.x = 0.0
	if _lollipop:
		var disc := _lollipop.get_node_or_null("Disc") as MeshInstance3D
		if disc and disc.material_override is StandardMaterial3D:
			var sm := disc.material_override as StandardMaterial3D
			var col := Color(0.1, 1.0, 0.25) if t_norm >= 0.78 else Color(1.0, 0.15, 0.1)
			sm.albedo_color = col
			sm.emission = col
