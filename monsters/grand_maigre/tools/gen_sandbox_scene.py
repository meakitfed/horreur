"""Génère monsters/grand_maigre/sandbox/monster_sandbox.tscn (murs, porte, pièce, piliers). Usage : python gen_sandbox_scene.py <sortie.tscn>"""
import sys

# (nom, centre x, centre y, centre z, taille x, taille y, taille z, matériau)
H = 3.0
BOXES = [
    ("Floor", 0, -0.5, 0, 46, 1, 46, "floor"),
    ("WallNorth", 0, H / 2, -22, 44, H, 0.4, "wall"),
    ("WallSouth", 0, H / 2, 22, 44, H, 0.4, "wall"),
    ("WallWest", -22, H / 2, 0, 0.4, H, 44, "wall"),
    ("WallEast", 22, H / 2, 0, 0.4, H, 44, "wall"),
    # Mur de séparation avec une porte de 1,6 m au centre.
    ("Divider_W", -11.4, H / 2, 0, 21.2, H, 0.4, "wall"),
    ("Divider_E", 11.4, H / 2, 0, 21.2, H, 0.4, "wall"),
    ("Divider_Lintel", 0, 2.55, 0, 1.6, 0.9, 0.4, "wall"),
    # Petite pièce au nord-est, porte à l'ouest.
    ("Room_N", 13, H / 2, -18, 10, H, 0.4, "wall"),
    ("Room_S", 13, H / 2, -8, 10, H, 0.4, "wall"),
    ("Room_E", 18, H / 2, -13, 0.4, H, 10, "wall"),
    ("Room_W_a", 8, H / 2, -16.1, 0.4, H, 3.8, "wall"),
    ("Room_W_b", 8, H / 2, -9.9, 0.4, H, 3.8, "wall"),
    ("Room_W_Lintel", 8, 2.55, -13, 0.4, 0.9, 2.4, "wall"),
    # Couloir étroit au sud-ouest (contorsion).
    ("Corridor_a", -12.2, H / 2, 9.5, 0.4, H, 9, "wall"),
    ("Corridor_b", -10.2, H / 2, 9.5, 0.4, H, 9, "wall"),
    # Obstacles.
    ("Pillar1", -9, H / 2, -9, 1, H, 1, "wall"),
    ("Pillar2", -4, H / 2, 7, 1, H, 1, "wall"),
    ("Pillar3", 9, H / 2, 9, 1, H, 1, "wall"),
    ("Crate1", 4, 0.6, 5, 1.2, 1.2, 1.2, "crate"),
    ("Crate2", -15, 0.6, -14, 1.6, 1.2, 1.2, "crate"),
    ("Crate3", 14, 0.6, 15, 1.2, 1.2, 2.0, "crate"),
]


def main():
    out = sys.argv[1]
    sub = []
    nodes = []
    for i, (name, x, y, z, sx, sy, sz, mat) in enumerate(BOXES):
        sub.append(f'[sub_resource type="BoxShape3D" id="shape_{i}"]\nsize = Vector3({sx}, {sy}, {sz})\n')
        sub.append(f'[sub_resource type="BoxMesh" id="mesh_{i}"]\nmaterial = SubResource("mat_{mat}")\nsize = Vector3({sx}, {sy}, {sz})\n')
        nodes.append(
            f'[node name="{name}" type="StaticBody3D" parent="NavigationRegion3D"]\n'
            f'transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, {x}, {y}, {z})\n'
            + ('metadata/surface = &"stone"\n' if mat == "floor" else "")
            + f'\n[node name="Shape" type="CollisionShape3D" parent="NavigationRegion3D/{name}"]\nshape = SubResource("shape_{i}")\n'
            f'\n[node name="Mesh" type="MeshInstance3D" parent="NavigationRegion3D/{name}"]\nmesh = SubResource("mesh_{i}")\n'
        )
    header = """[gd_scene format=3]

[ext_resource type="Script" path="res://monsters/grand_maigre/sandbox/monster_sandbox.gd" id="1_sandbox"]
[ext_resource type="PackedScene" path="res://monsters/grand_maigre/grand_maigre.tscn" id="2_monster"]

[sub_resource type="StandardMaterial3D" id="mat_floor"]
albedo_color = Color(0.22, 0.23, 0.25, 1)
roughness = 0.95

[sub_resource type="StandardMaterial3D" id="mat_wall"]
albedo_color = Color(0.42, 0.42, 0.44, 1)
roughness = 0.9

[sub_resource type="StandardMaterial3D" id="mat_crate"]
albedo_color = Color(0.33, 0.25, 0.18, 1)
roughness = 0.85

[sub_resource type="NavigationMesh" id="navmesh"]
geometry_parsed_geometry_type = 1
cell_size = 0.25
cell_height = 0.25
agent_height = 2.0
agent_radius = 0.25
agent_max_climb = 0.25

[sub_resource type="Environment" id="env"]
background_mode = 1
background_color = Color(0.01, 0.012, 0.02, 1)
ambient_light_source = 2
ambient_light_color = Color(0.25, 0.3, 0.4, 1)
ambient_light_energy = 0.15
tonemap_mode = 3
fog_enabled = true
fog_light_color = Color(0.12, 0.14, 0.18, 1)
fog_density = 0.03
volumetric_fog_enabled = true
volumetric_fog_density = 0.035
volumetric_fog_albedo = Color(0.75, 0.8, 0.9, 1)
"""
    tail = """
[node name="MonsterSandbox" type="Node3D"]
script = ExtResource("1_sandbox")

[node name="WorldEnvironment" type="WorldEnvironment" parent="."]
environment = SubResource("env")

[node name="Moon" type="DirectionalLight3D" parent="."]
transform = Transform3D(0.866025, -0.321394, 0.383022, 0, 0.766044, 0.642788, -0.5, -0.55667, 0.663414, 0, 20, 0)
light_color = Color(0.58, 0.7, 1, 1)
light_energy = 0.12
shadow_enabled = true

[node name="NavigationRegion3D" type="NavigationRegion3D" parent="."]
navigation_mesh = SubResource("navmesh")

"""
    monster = """
[node name="Monster" parent="." instance=ExtResource("2_monster")]
transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0.1, -12)
"""
    with open(out, "w", encoding="utf-8", newline="\n") as f:
        f.write(header + "\n" + "\n".join(sub) + tail + "\n".join(nodes) + monster)


if __name__ == "__main__":
    main()
