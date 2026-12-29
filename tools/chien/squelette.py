"""Squelette réduit du berger et pantin qui le pose. Repère Blender : avant +Y, haut +Z, droite +X, mètres."""
import math
import bpy
from mathutils import Matrix, Quaternion, Vector

ECHELLE = 1.55  # épaule à ~0,62 m
# os du jeu : (parent, os source tête, os source queue)
OS = {
    "bassin": (None, "spine.004", "spine.005"),
    "dos": ("bassin", "spine.006", "spine.007"),
    "poitrine": ("dos", "spine.008", "spine.008"),
    "cou1": ("poitrine", "spine.009", "spine.009"),
    "cou2": ("cou1", "spine.010", "spine.011"),
    "tete": ("cou2", "face", "nose"),
    "machoire": ("tete", "jaw", "jaw"),
    "langue": ("machoire", "tongue.002", "tongue"),
    "queue1": ("bassin", "spine.003", "spine.003"),
    "queue2": ("queue1", "spine.002", "spine.002"),
    "queue3": ("queue2", "spine.001", "spine.001"),
    "queue4": ("queue3", "spine", "spine"),
}
for _c in "LR":
    OS |= {
        f"oreille.{_c}": ("tete", f"ear.{_c}", f"ear.{_c}.001"),
        f"epaule.{_c}": ("poitrine", f"shoulder.{_c}", f"shoulder.{_c}"),
        f"bras.{_c}": (f"epaule.{_c}", f"front_thigh.{_c}", f"front_thigh.{_c}"),
        f"avantbras.{_c}": (f"bras.{_c}", f"front_shin.{_c}", f"front_shin.{_c}"),
        f"carpe.{_c}": (f"avantbras.{_c}", f"front_foot.{_c}", f"front_foot.{_c}"),
        f"doigts_av.{_c}": (f"carpe.{_c}", f"front_toe.{_c}", f"f_middle.02.{_c}"),
        f"cuisse.{_c}": ("bassin", f"thigh.{_c}", f"thigh.{_c}"),
        f"jambe.{_c}": (f"cuisse.{_c}", f"shin.{_c}", f"shin.{_c}"),
        f"jarret.{_c}": (f"jambe.{_c}", f"foot.{_c}", f"foot.{_c}"),
        f"doigts_ar.{_c}": (f"jarret.{_c}", f"toe.{_c}", f"r_middle.02.{_c}"),
    }
PATTES = {
    "AV": ("bras", "avantbras", "carpe", "doigts_av"),
    "AR": ("cuisse", "jambe", "jarret", "doigts_ar"),
}
_DIRECT = {"spine.004": "bassin", "spine.005": "bassin", "spine.006": "dos", "spine.007": "dos", "spine.008": "poitrine",
           "spine.009": "cou1", "spine.010": "cou2", "spine.011": "cou2", "spine.003": "queue1", "spine.002": "queue2",
           "spine.001": "queue3", "spine": "queue4"}
_DEBUTS = (("tongue", "langue"), ("teeth.B", "machoire"), ("lip.B", "machoire"), ("chin", "machoire"), ("breast", "poitrine"),
           ("pelvis", "bassin"))
_MEMBRES = (("ear", "oreille"), ("shoulder", "epaule"), ("front_thigh", "bras"), ("front_shin", "avantbras"),
            ("front_foot", "carpe"), ("front_toe", "doigts_av"), ("f_", "doigts_av"), ("thigh", "cuisse"),
            ("shin", "jambe"), ("foot", "jarret"), ("toe", "doigts_ar"), ("r_", "doigts_ar"))


def court(nom):
    """« front_thigh.L_120 » -> « front_thigh.L » (numéros ajoutés par Sketchfab)."""
    tete, sep, fin = nom.rpartition("_")
    return tete if sep and fin.isdigit() else nom


def cible(nom):
    n = court(nom)
    if n in _DIRECT:
        return _DIRECT[n]
    if n == "jaw":
        return "machoire"
    for debut, os_ in _DEBUTS:
        if n.startswith(debut):
            return os_
    cote = "L" if ".L" in n else "R"
    for debut, os_ in _MEMBRES:
        if n.startswith(debut):
            return f"{os_}.{cote}"
    return "tete" if not n.startswith("GLTF") else "bassin"


def milieu(os_src):
    s = {court(n): h for n, (h, _t) in os_src.items()}
    pts = [s[f"front_toe.{c}"] for c in "LR"] + [s[f"toe.{c}"] for c in "LR"]
    return sum(pts, Vector()) / 4.0


def creer(os_src):
    s = {court(n): v for n, v in os_src.items()}
    data = bpy.data.armatures.new("Squelette")
    arm = bpy.data.objects.new("Chien", data)
    bpy.context.scene.collection.objects.link(arm)
    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for nom, (parent, a, b) in OS.items():
        e = data.edit_bones.new(nom)
        e.head = s[a][0]
        e.tail = s[b][0 if nom == "langue" else 1]
        if (e.tail - e.head).length < 0.02:
            e.tail = e.head + Vector((0, 0.03, 0))
        e.roll = 0.0
        if parent:
            e.parent = data.edit_bones[parent]
    bpy.ops.object.mode_set(mode="OBJECT")
    return arm


def rx(d):
    return Quaternion((1, 0, 0), math.radians(d))


def ry(d):
    return Quaternion((0, 1, 0), math.radians(d))


def rz(d):
    return Quaternion((0, 0, 1), math.radians(d))


class Pose:
    """Attitude d'une image. Angles en degrés : tangage (nez en l'air > 0), lacet (vers la gauche > 0), roulis."""

    def __init__(self):
        self.pos = [0.0, 0.0, 0.0]       # déplacement du bassin (m)
        self.corps = [0.0, 0.0, 0.0]     # tangage, lacet, roulis de tout le tronc, autour du bassin
        self.rot = {}                    # os -> [tangage, lacet, roulis] (axes du monde, relatif au parent)
        self.queue = [0.0, 0.0, 0.0]     # tangage (bas > 0), lacet, courbure vers le haut
        self.oreilles = [0.0, 0.0]       # vers l'arrière, écartement
        self.gueule = -4.0               # ouverture (0 : gueule entrouverte du scan)
        self.pattes = {k: Patte() for k in ("AV.L", "AV.R", "AR.L", "AR.R")}


class Patte:
    """Patte : écart du pied à sa place de repos (m) ; pli du bas (< 0 : doigts vers l'arrière) ; doigts."""

    def __init__(self):
        self.d = [0.0, 0.0, 0.0]
        self.pli = 0.0
        self.doigts = 0.0
        self.epaule = 0.0
        self.suit = 0.0  # 1 : le pied suit le tronc (couché sur le flanc, en l'air) au lieu du sol


class Pantin:
    def __init__(self, arm):
        self.arm = arm
        self.rest = {b.name: b.matrix_local.copy() for b in arm.data.bones}
        self.tete = {b.name: b.head_local.copy() for b in arm.data.bones}
        for p in arm.pose.bones:
            p.rotation_mode = "QUATERNION"
        self.dernier = {}

    def poser(self, p, image):
        d = {}
        base = rz(p.corps[1]) @ ry(p.corps[2]) @ rx(p.corps[0])
        h = self.tete["bassin"]
        d["bassin"] = Matrix.Translation(h + Vector(p.pos)) @ base.to_matrix().to_4x4() @ Matrix.Translation(-h)

        def tourne(nom, q):
            t = self.tete[nom]
            d[nom] = d[OS[nom][0]] @ Matrix.Translation(t) @ q.to_matrix().to_4x4() @ Matrix.Translation(-t)

        for nom in ("dos", "poitrine", "cou1", "cou2", "tete", "langue", "machoire"):
            if nom == "langue":
                continue
            t, l, r = p.rot.get(nom, (0, 0, 0))
            if nom == "machoire":
                t -= p.gueule
            tourne(nom, rz(l) @ ry(r) @ rx(t))
        tourne("langue", rx(p.rot.get("langue", (0, 0, 0))[0]))
        q = p.queue
        for i, droit in enumerate((0, 35, 9, 4)):  # la queue du scan penche à gauche : redressée
            tourne(f"queue{i + 1}", rz(droit + q[1] * (0.6 + 0.25 * i)) @ rx((q[0] if i == 0 else 0.0) - q[2] * i / 6.0))
        for c, s in (("L", 1), ("R", -1)):
            tourne(f"oreille.{c}", ry(-s * p.oreilles[1]) @ rx(p.oreilles[0]))
            tourne(f"epaule.{c}", rx(p.pattes[f"AV.{c}"].epaule))
        for cle, patte in p.pattes.items():
            self._patte(d, base, cle, patte)
        for nom in OS:
            self._cle(nom, d, image)

    def _patte(self, d, base, cle, patte):
        genre, c = cle.split(".")
        haut, bas, pied, doigts = (f"{n}.{c}" for n in PATTES[genre])
        parent = d[OS[haut][0]]
        hr, kr, ar, tr = (self.tete[n] for n in (haut, bas, pied, doigts))
        sol = Matrix.Translation(Vector(patte.d))
        corps = parent @ Matrix.Translation(Vector(patte.d))
        tp = (sol @ tr).lerp(corps @ tr, patte.suit)
        orient = Quaternion().slerp(parent.to_quaternion(), patte.suit) @ rx(patte.pli)
        hanche = parent @ hr
        cheville = tp + orient @ (ar - tr)
        l1, l2 = (kr - hr).length, (ar - kr).length
        axe = cheville - hanche
        dist = min(max(axe.length, abs(l1 - l2) * 1.02 + 0.01), (l1 + l2) * 0.998)
        axe.normalize()
        cheville = hanche + axe * dist
        axe_r = (ar - hr).normalized()
        pli_r = (kr - hr) - axe_r * (kr - hr).dot(axe_r)
        vers = parent.to_quaternion() @ pli_r
        vers = (vers - axe * vers.dot(axe)).normalized()
        a = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
        genou = hanche + axe * a + vers * math.sqrt(max(l1 * l1 - a * a, 0.0))

        def vise(nom, origine_r, bout_r, origine, bout, q0):
            q = (q0 @ (bout_r - origine_r)).rotation_difference(bout - origine) @ q0
            d[nom] = Matrix.Translation(origine) @ q.to_matrix().to_4x4() @ Matrix.Translation(-origine_r)
            return q

        q1 = vise(haut, hr, kr, hanche, genou, parent.to_quaternion())
        vise(bas, kr, ar, genou, cheville, q1)
        d[pied] = Matrix.Translation(cheville) @ orient.to_matrix().to_4x4() @ Matrix.Translation(-ar)
        plat = Quaternion().slerp(parent.to_quaternion(), patte.suit) @ rx(patte.doigts)
        d[doigts] = Matrix.Translation(d[pied] @ tr) @ plat.to_matrix().to_4x4() @ Matrix.Translation(-tr)

    def _cle(self, nom, d, image):
        parent = OS[nom][0]
        pose = d[nom] @ self.rest[nom]
        if parent:
            base = d[parent] @ self.rest[nom]
        else:
            base = self.rest[nom]
        m = base.inverted() @ pose
        pb = self.arm.pose.bones[nom]
        q = m.to_quaternion()
        if image and nom in self.dernier and self.dernier[nom].dot(q) < 0:
            q.negate()
        self.dernier[nom] = q
        pb.rotation_quaternion = q
        pb.keyframe_insert("rotation_quaternion", frame=image)
        if nom == "bassin":
            pb.location = m.to_translation()
            pb.keyframe_insert("location", frame=image)
