extends RefCounted

# Merge rigid details while preserving independent moving parts and materials.
static func merge(root: Node3D, exclude: Node3D=null):
	var groups = {}
	for n in root.find_children("*","MeshInstance3D",true,false):
		if exclude and exclude.is_ancestor_of(n): continue
		if not n.visible or n.get_child_count() or not n.mesh: continue
		var material = n.get_active_material(0)
		if not material is StandardMaterial3D or material.transparency!=0: continue
		if not groups.has(material): groups[material]=[]
		groups[material].append(n)
	for mat in groups:
		if groups[mat].size()<3: continue
		var st = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var inverse = root.global_transform.affine_inverse()
		for n in groups[mat]:
			st.append_from(n.mesh,0,inverse*n.global_transform)
			n.free()
		var combined = MeshInstance3D.new()
		combined.mesh = st.commit()
		combined.material_override = mat
		root.add_child(combined)
