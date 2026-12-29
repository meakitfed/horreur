"""Planches d'aperçu : chaque animation en 5 images, de profil et de trois quarts."""
import os
import bpy
from mathutils import Vector


def planches(arm, corps, dossier, noms=()):
    os.makedirs(dossier, exist_ok=True)
    sc = bpy.context.scene
    w = bpy.data.worlds.new("w")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (.4, .42, .5, 1)
    l = bpy.data.objects.new("l", bpy.data.lights.new("l", "SUN"))
    l.data.energy = 3
    l.rotation_euler = (.7, .3, .5)
    sc.collection.objects.link(l)
    sol = bpy.data.meshes.new("sol")
    sol.from_pydata([(-3, -3, 0), (3, -3, 0), (3, 3, 0), (-3, 3, 0)], [], [(0, 1, 2, 3)])
    so = bpy.data.objects.new("sol", sol)
    sc.collection.objects.link(so)
    cam = bpy.data.objects.new("c", bpy.data.cameras.new("c"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.lens = 60
    sc.render.engine = "BLENDER_EEVEE"
    sc.render.resolution_x, sc.render.resolution_y = 330, 250
    sc.eevee.taa_render_samples = 4
    for act in list(bpy.data.actions):
        nom = act.name.replace("-loop", "")
        if noms and nom not in noms:
            continue
        arm.animation_data.action = act
        fin = act.frame_range[1]
        for i in range(5):
            sc.frame_set(round(fin * i / 5) if act.name.endswith("-loop") else round(fin * i / 4))
            d = Vector((1, 0.05, .12) if i % 2 == 0 else (.8, .75, .35)).normalized()
            cam.location = Vector((0, .1, .33)) + d * 3.0
            cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
            sc.render.filepath = os.path.join(os.path.abspath(dossier), f"{nom}_{i}.png")
            bpy.ops.render.render(write_still=True)
    arm.animation_data.action = None
    for o in (l, so, cam):
        bpy.data.objects.remove(o)
