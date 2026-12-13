class_name PMSdfMesher
extends RefCounted
## Corps soudé (phase 3) : PMBodySpec -> PMSdfField -> PMSurfaceNets -> PMSdfSkin, dans les mêmes
## tampons que le constructeur historique (surface 0 peau, surface 1 yeux). Les primitives trop
## fines pour la grille (griffes, dents, lambeaux) et celles marquées detached sont ajoutées à la
## peau comme pièces rigides ; les yeux restent une surface à part.
## Choisi par PMMeshBuilder.build_buffers selon PMMeshTuning.builder.

## Mesures de la dernière construction faite par build_report (banc, visionneuse).
class Report:
	var field_ms: float = 0.0
	var nets_ms: float = 0.0
	var skin_ms: float = 0.0
	var total_ms: float = 0.0
	var cell: float = 0.0
	var elems: int = 0
	var pieces: int = 0
	var evals: int = 0
	var active_blocks: int = 0
	var welded_triangles: int = 0
	var welded_vertices: int = 0


static func build_buffers(spec: PMBodySpec) -> Array[PMMeshBuilder.Buf]:
	var r := Report.new()
	return build_report(spec, PMMeshTuning.shared(), r)


## Construction complète avec mesures. bufs[0] commence par le corps soudé (r.welded_vertices
## premiers sommets, r.welded_triangles premiers triangles), puis les pièces rigides.
static func build_report(spec: PMBodySpec, t: PMMeshTuning, r: Report) -> Array[PMMeshBuilder.Buf]:
	var t0: int = Time.get_ticks_usec()
	var f: PMSdfField = PMSdfField.from_spec(spec, t)
	var t1: int = Time.get_ticks_usec()
	var sn: PMSurfaceNets = PMSurfaceNets.mesh(f, t)
	sn.fix_normals()
	var t2: int = Time.get_ticks_usec()
	var skin := PMMeshBuilder.Buf.new()
	skin.has_wet = true
	PMSdfSkin.write(sn, f, t, skin)
	r.welded_vertices = skin.verts.size()
	r.welded_triangles = skin.indices.size() / 3
	for pr: PMBodySpec.Prim in f.pieces:
		PMMeshBuilder.add_prim(skin, pr)
	var eyes := PMMeshBuilder.Buf.new()
	for pr: PMBodySpec.Prim in f.eyes:
		PMMeshBuilder.add_prim(eyes, pr)
	var t3: int = Time.get_ticks_usec()
	r.field_ms = float(t1 - t0) / 1000.0
	r.nets_ms = float(t2 - t1) / 1000.0
	r.skin_ms = float(t3 - t2) / 1000.0
	r.total_ms = float(t3 - t0) / 1000.0
	r.cell = sn.h if not f.elems.is_empty() else f.cell
	r.elems = f.elems.size()
	r.pieces = f.pieces.size()
	r.evals = sn.evals
	r.active_blocks = sn.active_blocks
	return [skin, eyes]


static func build(spec: PMBodySpec) -> ArrayMesh:
	return PMMeshBuilder.from_buffers(build_buffers(spec))
