"""Berger allemand du jeu : blender -b --factory-startup --python construire.py -- <source.glb> <sortie.glb> [dossier_apercus]
Source : « Dog rigged » (Nyilonelycompany, CC-BY 4.0), voir assets/CREDITS.md. Allège le maillage, réduit le
squelette à ~35 os, écrit les animations de clips.py et exporte un glb (avant du chien : -Z dans Godot)."""
import os
import sys
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import squelette  # noqa: E402
import clips  # noqa: E402

FACES = 22000
FPS = 30


def importer(src):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=src)
    for o in list(bpy.data.objects):
        if o.name.startswith("Icosphere"):
            bpy.data.objects.remove(o)
    arm = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    arm.animation_data_clear()
    for a in list(bpy.data.actions):
        bpy.data.actions.remove(a)
    arm.data.pose_position = "REST"
    bpy.context.view_layer.update()
    return arm, meshes


def preparer(arm, meshes):
    """Maillage unique en repère monde (pattes à z=0, échelle réelle) et os réduits."""
    zone = [m.matrix_world @ v.co for m in meshes for v in m.data.vertices]
    bas = min(p.z for p in zone)
    os_src = {b.name: (arm.matrix_world @ b.head_local, arm.matrix_world @ b.tail_local) for b in arm.data.bones}
    milieu = squelette.milieu(os_src)
    monde = Matrix.Scale(squelette.ECHELLE, 4) @ Matrix.Translation((-milieu.x, -milieu.y, -bas))
    for m in meshes:
        m.data.transform(monde @ m.matrix_world)
        m.parent = None
        m.matrix_world = Matrix.Identity(4)
        m.modifiers.clear()
        fusionner_poids(m)
    bpy.ops.object.select_all(action="DESELECT")
    for m in meshes:
        m.select_set(True)
    bpy.context.view_layer.objects.active = meshes[0]
    bpy.ops.object.join()
    corps = meshes[0]
    corps.name = corps.data.name = "Corps"
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.0002)
    bpy.ops.object.mode_set(mode="OBJECT")
    if corps.data.has_custom_normals:
        bpy.ops.mesh.customdata_custom_splitnormals_clear()
    dec = corps.modifiers.new("Alleger", "DECIMATE")
    dec.ratio = min(1.0, FACES / len(corps.data.polygons))
    bpy.ops.object.modifier_apply(modifier=dec.name)
    for p in corps.data.polygons:
        p.use_smooth = True
    bpy.ops.object.vertex_group_limit_total(group_select_mode="ALL", limit=4)
    bpy.ops.object.vertex_group_normalize_all(group_select_mode="ALL", lock_active=False)
    neuf = squelette.creer({n: (monde @ h, monde @ t) for n, (h, t) in os_src.items()})
    bpy.data.objects.remove(arm)
    corps.parent = neuf
    corps.modifiers.new("Squelette", "ARMATURE").object = neuf
    return corps, neuf


def fusionner_poids(m):
    noms = {g.index: squelette.cible(g.name) for g in m.vertex_groups}
    poids = []
    for v in m.data.vertices:
        w = {}
        for g in v.groups:
            w[noms[g.group]] = w.get(noms[g.group], 0.0) + g.weight
        poids.append(w)
    m.vertex_groups.clear()
    groupes = {n: m.vertex_groups.new(name=n) for n in sorted({n for w in poids for n in w})}
    for i, w in enumerate(poids):
        for n, x in w.items():
            if x > 0.002:
                groupes[n].add([i], x, "REPLACE")


def materiau(corps):
    mat = corps.data.materials[0]
    mat.name = "Berger"
    while len(corps.data.materials) > 1:
        corps.data.materials.pop()
    for n in mat.node_tree.nodes:
        if n.type == "BSDF_PRINCIPLED":
            n.inputs["Metallic"].default_value = 0.0
            n.inputs["Roughness"].default_value = 0.85


def animer(arm):
    pantin = squelette.Pantin(arm)
    arm.animation_data_create()
    for nom, (duree, boucle, fn) in clips.CLIPS.items():
        n = max(round(duree * FPS), 1)
        act = bpy.data.actions.new(nom + ("-loop" if boucle else ""))
        arm.animation_data.action = act
        for f in range(n + 1):
            pantin.poser(fn(f / n), f)
        act.use_fake_user = True
        piste = arm.animation_data.nla_tracks.new()
        piste.name = act.name
        piste.strips.new(act.name, 0, act)
        piste.mute = True
        print("CLIP", nom, duree, "boucle" if boucle else "")
    arm.animation_data.action = None


def main():
    args = sys.argv[sys.argv.index("--") + 1:]
    bpy.context.preferences.filepaths.save_version = 0
    arm, meshes = importer(args[0])
    corps, neuf = preparer(arm, meshes)
    for o in list(bpy.data.objects):
        if o not in (corps, neuf):
            bpy.data.objects.remove(o)
    materiau(corps)
    bpy.context.scene.render.fps = FPS
    animer(neuf)
    print("MAILLAGE", len(corps.data.vertices), "sommets", len(corps.data.polygons), "faces", len(neuf.data.bones), "os")
    if len(args) > 2:
        import apercu
        apercu.planches(neuf, corps, args[2], args[3:])
    bpy.ops.export_scene.gltf(filepath=args[1], export_format="GLB", export_animation_mode="NLA_TRACKS",
                              export_image_format="JPEG", export_jpeg_quality=90, export_yup=True,
                              export_optimize_animation_size=True, export_def_bones=False)


main()
