# Rend des « cartes » de feuillage (albedo + alpha, normales en espace caméra) d'objets glTF,
# vues de côté (deux angles) et de dessus, puis les assemble en atlas 3x3.
# blender -b --factory-startup -P render_cards.py -- <gltf> <out_prefix> <cell_px> <alpha_dir>
import bpy, sys, os, math
import numpy as np
from mathutils import Vector

argv = sys.argv[sys.argv.index("--") + 1:]
gltf, out_prefix, cell, alpha_dir = argv[0], argv[1], int(argv[2]), argv[3]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=gltf)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.render.film_transparent = True
scene.render.resolution_x = cell
scene.render.resolution_y = cell
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGBA'
scene.world = bpy.data.worlds.new("w")

def find_alpha(mat_name):
    for f in os.listdir(alpha_dir):
        stem = f.split("_alpha")[0]
        if "_alpha" in f and mat_name.startswith(stem):
            return os.path.join(alpha_dir, f)
    return None

def setup_materials(mode):
    for m in bpy.data.materials:
        nt = m.node_tree
        if nt is None:
            continue
        diff = None
        for n in nt.nodes:
            if n.type == 'TEX_IMAGE' and n.image and 'diff' in n.image.name.lower():
                diff = n.image
        if "_orig_diff" not in m:
            m["_orig_diff"] = diff.name if diff else ""
        diff = bpy.data.images.get(m["_orig_diff"]) if m["_orig_diff"] else None
        nt.nodes.clear()
        out = nt.nodes.new('ShaderNodeOutputMaterial')
        uv = nt.nodes.new('ShaderNodeTexCoord')
        emit = nt.nodes.new('ShaderNodeEmission')
        transp = nt.nodes.new('ShaderNodeBsdfTransparent')
        mix = nt.nodes.new('ShaderNodeMixShader')
        alpha_path = find_alpha(m.name)
        if alpha_path:
            at = nt.nodes.new('ShaderNodeTexImage')
            at.image = bpy.data.images.load(alpha_path, check_existing=True)
            at.image.colorspace_settings.name = 'Non-Color'
            nt.links.new(uv.outputs['UV'], at.inputs['Vector'])
            math_n = nt.nodes.new('ShaderNodeMath')
            math_n.operation = 'GREATER_THAN'
            math_n.inputs[1].default_value = 0.5
            nt.links.new(at.outputs['Color'], math_n.inputs[0])
            nt.links.new(math_n.outputs[0], mix.inputs['Fac'])
        else:
            mix.inputs['Fac'].default_value = 1.0
        if mode == 'albedo':
            ao = nt.nodes.new('ShaderNodeAmbientOcclusion')
            ao.inputs['Distance'].default_value = 0.12
            mul = nt.nodes.new('ShaderNodeMix')
            mul.data_type = 'RGBA'
            mul.blend_type = 'MULTIPLY'
            mul.inputs['Factor'].default_value = 0.85
            if diff:
                dt = nt.nodes.new('ShaderNodeTexImage')
                dt.image = diff
                nt.links.new(uv.outputs['UV'], dt.inputs['Vector'])
                nt.links.new(dt.outputs['Color'], mul.inputs['A'])
            nt.links.new(ao.outputs['AO'], mul.inputs['B'])
            nt.links.new(mul.outputs['Result'], emit.inputs['Color'])
        else:
            geo = nt.nodes.new('ShaderNodeNewGeometry')
            flip = nt.nodes.new('ShaderNodeMix')
            flip.data_type = 'VECTOR'
            neg = nt.nodes.new('ShaderNodeVectorMath')
            neg.operation = 'SCALE'
            neg.inputs['Scale'].default_value = -1.0
            nt.links.new(geo.outputs['Normal'], neg.inputs[0])
            nt.links.new(geo.outputs['Backfacing'], flip.inputs['Factor'])
            nt.links.new(geo.outputs['Normal'], flip.inputs['A'])
            nt.links.new(neg.outputs['Vector'], flip.inputs['B'])
            vt = nt.nodes.new('ShaderNodeVectorTransform')
            vt.vector_type = 'NORMAL'
            vt.convert_from = 'WORLD'
            vt.convert_to = 'CAMERA'
            nt.links.new(flip.outputs['Result'], vt.inputs['Vector'])
            # Caméra Blender : X droite, Y haut, -Z vers la scène -> carte OpenGL : B = +Z (vers l'œil).
            sc = nt.nodes.new('ShaderNodeVectorMath')
            sc.operation = 'MULTIPLY_ADD'
            sc.inputs[1].default_value = (0.5, 0.5, 0.5)
            sc.inputs[2].default_value = (0.5, 0.5, 0.5)
            nt.links.new(vt.outputs['Vector'], sc.inputs[0])
            nt.links.new(sc.outputs['Vector'], emit.inputs['Color'])
        nt.links.new(transp.outputs[0], mix.inputs[1])
        nt.links.new(emit.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs['Surface'])
        m.blend_method = 'HASHED' if hasattr(m, 'blend_method') else None

objs = sorted([o for o in bpy.data.objects if o.type == 'MESH'], key=lambda o: o.name)
cam_data = bpy.data.cameras.new("cam")
cam_data.type = 'ORTHO'
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

def world_bbox(o):
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    return lo, hi

def render_view(o, view, path):
    for other in objs:
        other.hide_render = other != o
    lo, hi = world_bbox(o)
    c = (lo + hi) * 0.5
    size = hi - lo
    if view == 'top':
        s = max(size.x, size.y) * 1.02
        cam.location = (c.x, c.y, hi.z + 5.0)
        cam.rotation_euler = (0.0, 0.0, 0.0)
    else:
        a = 0.0 if view == 'side0' else math.pi * 0.5
        s = max(max(size.x, size.y), size.z) * 1.02
        d = Vector((-math.sin(a), math.cos(a), 0.0))
        # Base de l'objet au bas de l'image.
        cz = lo.z + s * 0.5 - s * 0.01
        cam.location = (c.x - d.x * 10.0, c.y - d.y * 10.0, cz)
        cam.rotation_euler = (math.pi * 0.5, 0.0, a)
    cam_data.ortho_scale = s
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)

views = ['side0', 'side90', 'top']
for mode in ['albedo', 'normal']:
    setup_materials(mode)
    scene.view_settings.view_transform = 'Standard' if mode == 'albedo' else 'Raw'
    scene.cycles.samples = 24 if mode == 'albedo' else 8
    tiles = []
    for o in objs[:3] if len(objs) >= 3 else objs:
        for v in views:
            p = "%s_%s_%s_%s.png" % (out_prefix, mode, o.name, v)
            render_view(o, v, p)
            tiles.append(p)
    # Atlas 3x3 : ligne = objet, colonne = vue.
    atlas = np.zeros((cell * 3, cell * 3, 4), dtype=np.float32)
    for i, p in enumerate(tiles):
        img = bpy.data.images.load(p)
        px = np.array(img.pixels[:], dtype=np.float32).reshape(cell, cell, 4)
        r, col = i // 3, i % 3
        # pixels Blender : origine en bas à gauche ; ligne 0 de l'atlas en haut.
        y0 = (2 - r) * cell
        atlas[y0:y0 + cell, col * cell:(col + 1) * cell] = px
        bpy.data.images.remove(img)
    out = bpy.data.images.new("atlas_" + mode, cell * 3, cell * 3, alpha=True)
    if mode == 'normal':
        out.colorspace_settings.name = 'Non-Color'
    out.pixels = atlas.ravel()
    out.filepath_raw = "%s_%s.png" % (out_prefix, mode)
    out.file_format = 'PNG'
    out.save()
print("CARDS_DONE", [o.name for o in objs])
