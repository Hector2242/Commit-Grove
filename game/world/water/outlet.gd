extends Node3D
## The pond drains through a cleft where the far bank meets the tree's mound. The mouth, its lintel
## and the stones beside it sit just past the waterline, so no animal's path crosses them.
const Forms := preload("res://world/nest/forms.gd")
const MOUTH := Vector3(6.86, 0.03, -5.02)
## Kit mesh, offset from the mouth, size, turn, and how flat it lies.
const STONES := [
	["slab_a", Vector3(0.16, 0.40, -0.05), 1.22, 1.15, 0.62],
	["boulder_b", Vector3(-0.30, -0.10, -0.86), 0.62, 0.4, 0.9],
	["boulder_d", Vector3(-0.42, -0.10, 0.76), 0.56, 2.3, 0.86],
	["pebble_a", Vector3(-0.72, -0.05, 0.98), 0.34, 0.9, 1.0]]


func build(rocks: Node) -> void:
	var dark := Forms.new()
	dark.oval(MOUTH + Vector3(0.16, 0.02, 0.0), Vector3(0.46, 0.23, 0.44), Color("12303a"), 9)
	dark.finish(self, "Mouth")
	var joined := SurfaceTool.new()
	joined.begin(Mesh.PRIMITIVE_TRIANGLES)
	for stone: Array in STONES:
		var size: float = stone[2]
		var basis_rock := Basis(Vector3.UP, stone[3]).scaled(Vector3(size, size * stone[4], size))
		joined.append_from(rocks.kit[stone[0]], 0, Transform3D(basis_rock, MOUTH + stone[1]))
	var lintel := MeshInstance3D.new()
	lintel.name = "Stones"
	lintel.mesh = joined.commit()
	lintel.material_override = rocks.material
	add_child(lintel)
