"""Animations du berger : CLIPS = nom -> (durée s, boucle, fonction(t 0..1) -> Pose). Sans Blender dans les
calculs : modifier une fonction, relancer construire.py. Vitesses d'allure : voir ALLURES (reprises dans dog.tres)."""
import math
from squelette import Pose

TAU = math.tau


def s(t, n=1.0, dec=0.0):
    return math.sin(TAU * (t * n + dec))


def doux(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def entre(t, *cles):
    """Interpolation douce entre des couples (temps, valeur)."""
    if t <= cles[0][0]:
        return cles[0][1]
    for (a, va), (b, vb) in zip(cles, cles[1:]):
        if t <= b:
            return va + (vb - va) * doux((t - a) / (b - a))
    return cles[-1][1]


def melange(a, b, k):
    """Pose intermédiaire entre deux poses."""
    p = Pose()

    def m(x, y):
        return [u + (v - u) * k for u, v in zip(x, y)]
    p.pos, p.corps, p.queue, p.oreilles = m(a.pos, b.pos), m(a.corps, b.corps), m(a.queue, b.queue), m(a.oreilles, b.oreilles)
    p.gueule = a.gueule + (b.gueule - a.gueule) * k
    for n in set(a.rot) | set(b.rot):
        p.rot[n] = m(a.rot.get(n, [0, 0, 0]), b.rot.get(n, [0, 0, 0]))
    for n, q in p.pattes.items():
        u, v = a.pattes[n], b.pattes[n]
        q.d = m(u.d, v.d)
        for c in ("pli", "doigts", "epaule", "suit"):
            setattr(q, c, getattr(u, c) + (getattr(v, c) - getattr(u, c)) * k)
    return p


def tete(p, tangage=0.0, lacet=0.0, roulis=0.0, cou=0.0):
    """Regard : lacet réparti sur le cou ; cou : levé (> 0) ou baissé."""
    p.rot["cou1"] = [cou * 0.55, lacet * 0.3, 0]
    p.rot["cou2"] = [cou * 0.45, lacet * 0.35, roulis * 0.3]
    p.rot["tete"] = [tangage - cou * 0.6, lacet * 0.35, roulis * 0.7]


def souffle(p, t, n=1.0, ampleur=1.0):
    p.rot["poitrine"] = [0.6 * ampleur * s(t, n), 0, 0]
    p.pos[2] += 0.002 * ampleur * s(t, n)


# ------------------------------------------------------------------ debout

def debout(t):
    p = Pose()
    souffle(p, t, 2)
    tete(p, 1.0 * s(t, 1), 3 * s(t, 1, .1), cou=1.5 * s(t, 2))
    p.queue = [18, 4 * s(t, 2), 14]
    return p


def regarde(t):
    p = debout(t)
    l = entre(t, (0, 0), (.15, 38), (.42, 40), (.58, -34), (.85, -36), (1, 0))
    tete(p, entre(t, (0, 0), (.3, 5), (.6, -4), (1, 0)), l, l * .12, 5)
    p.oreilles = [-4, 0]
    return p


def alerte(t):
    p = Pose()
    souffle(p, t, 3, .7)
    tete(p, -3, 2 * s(t), cou=11)
    p.pos[1] = .02
    p.oreilles = [-7, -3]
    p.queue = [-12, 2 * s(t, 3), 10]
    return p


def renifle(t):
    p = Pose()
    p.corps[0] = -13
    p.rot["poitrine"] = [-9, 0, 0]
    p.pos[2] = -.03
    tete(p, 26 + 3 * s(t, 6), 13 * s(t), cou=-84)
    p.queue = [6, 9 * s(t, 2), 14]
    for c in "LR":
        p.pattes["AV." + c].d[1] = .07
    return p


def mange(t):
    p = renifle(t)
    tete(p, 18 + 5 * s(t, 4), 3 * s(t), 5 * s(t, 2), cou=-88)
    p.gueule = 3 + 8 * s(t, 4, .2)
    p.queue = [16, 12 * s(t, 3), 16]
    p.oreilles = [10, 3]
    return p


def creuse(t):
    p = renifle(t)
    p.corps[0] = -16
    p.pos[2] = -.04
    for c, dec in (("L", 0), ("R", .5)):
        u = (t * 4 + dec) % 1
        q = p.pattes["AV." + c]
        q.d = [0, .13 - .2 * u, .1 * math.sin(math.pi * u)]
        q.pli = -40 * math.sin(math.pi * u)
    p.queue = [-10, 14 * s(t, 4), 20]
    return p


# ------------------------------------------------------------------ voix

def aboie(t):
    p = alerte(t)
    b = max(entre(t, (0, 0), (.12, 1), (.28, 0)), entre(t, (.42, 0), (.54, 1), (.72, 0)))
    tete(p, 9 * b, 0, cou=11 + 7 * b)
    p.gueule = -4 + 24 * b
    p.pos = [0, .02 + .035 * b, .012 * b]
    p.oreilles = [-7 + 12 * b, 0]
    return p


def grogne(t):
    p = Pose()
    p.pos = [0, -.03, -.035]
    p.corps[0] = -4
    tete(p, 2 + .5 * s(t, 9), 1.5 * s(t), cou=-24)
    p.gueule = 2 + .8 * s(t, 12)
    p.oreilles = [24, 6]
    p.queue = [-14, 1.5 * s(t, 7), 4]
    souffle(p, t, 2, .8)
    for c, x in (("L", -.02), ("R", .02)):
        p.pattes["AV." + c].d = [x, .035, 0]
        p.pattes["AR." + c].d = [x, -.03, 0]
    return p


def gemit(t):
    p = Pose()
    p.pos[2] = -.02
    tete(p, 7 + 3 * s(t, 3), 7 * s(t), 6, cou=-6)
    p.gueule = -5 + 3 * max(s(t, 3), 0)
    p.oreilles = [28, 8]
    p.queue = [38, 3 * s(t, 3), -2]
    return p


def hurle(t):
    p = Pose()
    k = entre(t, (0, 0), (.2, 1), (.82, 1), (1, 0))
    tete(p, 34 * k + 1.5 * s(t, 5) * k, 0, cou=26 * k)
    p.gueule = -4 + 11 * k
    p.oreilles = [22 * k, 0]
    p.queue = [18 + 8 * k, 0, 6]
    return p


# ------------------------------------------------------------------ joie, peur

def content(t):
    p = Pose()
    b = s(t, 3)
    p.corps[1] = 5 * b
    p.rot["dos"] = [0, -5 * b, 0]
    p.rot["poitrine"] = [0, -5 * b, 0]
    tete(p, 6, 5 * b, 4 * b, 6)
    p.gueule = 5
    p.oreilles = [20, 4]
    p.queue = [-12, 38 * s(t, 3, -.12), 10]
    p.pos = [.012 * b, 0, .006 * abs(b)]
    return p


def jeu(t):
    """Salut au jeu : avant-train au sol, croupe en l'air."""
    p = Pose()
    p.corps[0] = -27
    p.pos = [.008 * s(t, 4), -.04, .015]
    p.rot["poitrine"] = [-8, 0, 0]
    tete(p, 12, 5 * s(t, 2), 6 * s(t, 1), cou=30)
    p.gueule = 7
    for c in "LR":
        q = p.pattes["AV." + c]
        q.d = [0, .21, .0]
        q.pli = 62
        q.epaule = 12
    p.queue = [-38, 34 * s(t, 4), 12]
    p.oreilles = [6, 5]
    return p


def peur(t):
    p = Pose()
    p.pos = [.002 * s(t, 11), -.05, -.2]
    p.corps[0] = 5
    tete(p, -2, 7 * s(t), cou=-28)
    p.gueule = -6
    p.oreilles = [40, 12]
    p.queue = [72, 0, -34]
    return p


def ebroue(t):
    p = Pose()
    k = entre(t, (0, 0), (.15, 1), (.75, 1), (1, 0))
    b = s(t, 7) * k
    tete(p, 0, 0, 34 * b, cou=-12 * k)
    p.rot["poitrine"] = [0, 0, 10 * s(t, 7, -.12) * k]
    p.rot["dos"] = [0, 0, 7 * s(t, 7, -.2) * k]
    p.corps[2] = 4 * s(t, 7, -.3) * k
    p.oreilles = [6 + 14 * abs(b), 22 * s(t, 7, -.1) * k]
    p.queue = [14, 20 * s(t, 7, -.35) * k, 8]
    p.pos[2] = -.02 * k
    return p


# ------------------------------------------------------------------ assis, couché

def assis(t):
    p = Pose()
    p.corps[0] = 38
    p.pos = [0, .055, -.262]
    p.rot["dos"] = [6, 0, 0]
    p.rot["poitrine"] = [8 + .8 * s(t, 2), 0, 0]
    tete(p, -12 + s(t), 4 * s(t), cou=-26)
    p.queue = [26, 6 * s(t, 2), 14]
    for c, x in (("L", -.045), ("R", .045)):
        q = p.pattes["AR." + c]
        q.d = [x, .205, .012]
        q.pli = -52
        p.pattes["AV." + c].d = [0, -.055, 0]
    return p


def donne_patte(t):
    p = assis(t)
    k = entre(t, (0, 0), (.2, 1), (.8, 1), (1, 0))
    q = p.pattes["AV.R"]
    q.d = [-.02 * k, -.055 + .27 * k, (.27 + .02 * s(t, 3)) * k]
    q.pli = -18 * k
    q.doigts = -28 * k
    p.corps[2] = -4 * k
    tete(p, -8, 0, 9 * k, cou=-22)
    return p


def gratte(t):
    p = assis(t)
    k = entre(t, (0, 0), (.15, 1), (.85, 1), (1, 0))
    p.corps[2] = 10 * k
    tete(p, -6, 20 * k, 22 * k, cou=-34)
    q = p.pattes["AR.L"]
    q.d = [-.045 - .06 * k, .205 + .16 * k, .012 + (.27 + .045 * s(t, 12)) * k]
    q.pli = -52 + 62 * k
    return p


def hurle_assis(t):
    p = assis(t)
    k = entre(t, (0, 0), (.2, 1), (.82, 1), (1, 0))
    tete(p, -12 + 38 * k, 0, cou=-26 + 34 * k)
    p.gueule = -4 + 11 * k
    p.oreilles = [22 * k, 0]
    return p


def couche(t):
    """Couché en sphinx, tête haute."""
    p = Pose()
    p.pos = [0, -.01, -.325 + .002 * s(t, 2)]
    p.corps[0] = 3
    tete(p, -4 + s(t), 7 * s(t), cou=6)
    p.queue = [16, 5 * s(t, 2), 14]
    for c, x in (("L", -.05), ("R", .05)):
        a = p.pattes["AV." + c]
        a.d = [x * .3, .2, .0]
        a.pli = 72
        r = p.pattes["AR." + c]
        r.d = [x, .19, .012]
        r.pli = -58
    return p


def couche_tete(t):
    """Couché, menton sur les pattes (repos, tristesse)."""
    p = couche(t)
    p.rot["poitrine"] = [-3, 0, 0]
    tete(p, 20, 6, cou=-46)
    p.oreilles = [14, 4]
    p.queue = [24, 0, 10]
    return p


def flanc(t, tete_l=0.0):
    """Étendu sur le flanc gauche."""
    p = Pose()
    p.corps[2] = -86
    p.pos = [0, 0, -.455]
    tete(p, 0, 10 + tete_l, cou=-6)
    p.queue = [10, 0, 0]
    for n, (y, z) in {"AV.L": (.10, .05), "AV.R": (.03, .07), "AR.L": (.12, .05), "AR.R": (.05, .07)}.items():
        q = p.pattes[n]
        q.suit = 1.0
        q.d = [.09 if n[-1] == "R" else 0.0, y, z]
        q.pli = -26
        q.doigts = -20
    p.oreilles = [16, 6]
    return p


def dort(t):
    p = flanc(t)
    p.rot["poitrine"] = [0, 0, 1.6 * s(t)]
    p.pattes["AV.R"].d[1] += .012 * max(s(t, 5), 0) * doux(s(t) + .2)
    return p


def ventre(t):
    """Sur le dos, ventre offert aux caresses."""
    p = Pose()
    b = s(t, 2)
    p.corps[0], p.corps[2] = -9, -168 + 7 * b
    p.pos = [.015 * b, 0, -.445]
    tete(p, -6, 16 * b, 8 * b, cou=4)
    p.gueule = 6
    p.queue = [6, 24 * s(t, 3), 0]
    for n, y, z in (("AV.L", .05, .2), ("AV.R", .04, .22), ("AR.L", -.02, .16), ("AR.R", .0, .15)):
        q = p.pattes[n]
        q.suit = 1.0
        q.d = [0, y + .015 * s(t, 2, y * 5), z]
        q.pli = -70 if n[1] == "V" else -25
        q.doigts = -40
    return p


# ------------------------------------------------------------------ action

def attaque(t):
    """Bond, morsure, secousse de tête."""
    p = Pose()
    k = entre(t, (0, 0), (.18, 1), (.75, 1), (1, 0))
    arme = entre(t, (0, 0), (.1, 1), (.2, 0))
    p.pos = [0, -.09 * arme + .16 * k, -.07 * arme + .07 * k]
    p.corps[0] = 17 * k - 5 * arme
    sec = s(t, 7) * entre(t, (.28, 0), (.35, 1), (.7, 1), (.78, 0))
    tete(p, 4, 20 * sec, 14 * sec, cou=5 * k)
    p.gueule = entre(t, (0, -4), (.14, 26), (.28, -7), (.72, -7), (1, -4))
    p.oreilles = [30 * k, 6]
    p.queue = [-8, 12 * sec, 8]
    for c, dy in (("L", .04), ("R", .0)):
        q = p.pattes["AV." + c]
        q.d = [0, (.24 + dy) * k, .2 * k]
        q.pli = -22 * k
        q.doigts = -20 * k
        p.pattes["AR." + c].d = [0, .05 * k, 0]
    return p


def touche(t):
    p = Pose()
    k = entre(t, (0, 0), (.15, 1), (1, 0))
    p.pos = [.05 * k, -.08 * k, -.09 * k]
    p.corps[1], p.corps[2] = 9 * k, 9 * k
    tete(p, -6 * k, -26 * k, 12 * k, cou=-22 * k)
    p.gueule = -4 + 18 * k
    p.oreilles = [36 * k, 10 * k]
    p.queue = [18 + 46 * k, 0, 14 - 30 * k]
    return p


def meurt(t):
    vacille = Pose()
    vacille.pos = [0, -.03, -.17]
    vacille.corps = [-6, 0, -16]
    tete(vacille, 0, 6, cou=-34)
    vacille.oreilles = [26, 8]
    vacille.queue = [50, 0, -8]
    k1, k2 = doux(t / .4), doux((t - .32) / .45)
    p = melange(melange(debout(0), vacille, k1), flanc(0), k2)
    tete(p, *([0] * 1), 6 * k2, cou=-34 * k1 * (1 - k2) - 6 * k2)
    p.gueule = -4 + 6 * k2
    return p


def mort(_t):
    p = flanc(0)
    p.gueule = 2
    return p


# ------------------------------------------------------------------ allures
# nom -> (période s, longueur au sol d'une foulée m, part d'appui, phases AR.L AV.L AR.R AV.R, levée m)
ALLURES = {
    "marche": (.92, .40, .62, (0, .25, .5, .75), .05),
    "trot": (.52, .46, .46, (0, .5, .5, 0), .075),
    "galop": (.42, .58, .30, (.0, .46, .10, .56), .11),
    "boite": (1.0, .30, .64, (0, .5, .5, 0), .04),
    "rampe": (1.1, .28, .66, (0, .25, .5, .75), .03),
}


def vitesse(nom):
    T, S, a, _ph, _h = ALLURES[nom]
    return S / (a * T)


def allure(nom, t):
    _T, S, a, phases, haut = ALLURES[nom]
    p = Pose()
    for cle, ph in zip(("AR.L", "AV.L", "AR.R", "AV.R"), phases):
        q = p.pattes[cle]
        u = (t + ph) % 1.0
        avant = cle.startswith("AV")
        if u < a:
            v = u / a
            q.d = [0, S * (.5 - v), 0]
            lev = max(v - .72, 0) / .28
            q.pli = (-20 if avant else -26) * lev * lev
            q.d[2] = .012 * lev * lev
        else:
            v = (u - a) / (1 - a)
            q.d = [0, S * (-.5 + doux(v)), haut * math.sin(math.pi * v ** .85)]
            q.pli = (-75 if avant else -48) * math.sin(math.pi * v ** .75) * min(haut / .06, 1.3) + (-20 if avant else -26) * (1 - doux(v * 3))
            q.doigts = q.pli * .55
        if avant:
            q.epaule = 26 * q.d[1] / max(S, .01)
    return p


def marche(t):
    p = allure("marche", t)
    p.pos = [.008 * s(t), 0, -.018 + .006 * s(t, 2)]
    p.corps[2] = 1.6 * s(t)
    p.corps[1] = 1.6 * s(t, 1, .25)
    p.rot["poitrine"] = [0, -3 * s(t, 1, .25), 0]
    tete(p, 2 + 1.5 * s(t, 2), 1.5 * s(t), cou=-7 + 2.5 * s(t, 2, .2))
    p.queue = [20, 8 * s(t, 1, .2), 14]
    return p


def trot(t):
    p = allure("trot", t)
    p.pos = [0, 0, -.022 + .016 * s(t, 2, .1)]
    p.corps[0] = 1 * s(t, 2)
    p.rot["poitrine"] = [0, 2 * s(t), 0]
    tete(p, 1, 0, cou=-3 + 2 * s(t, 2, .3))
    p.gueule = 3
    p.queue = [6, 6 * s(t), 12]
    p.oreilles = [8, 0]
    return p


def galop(t):
    p = allure("galop", t)
    f = s(t, 1, .05)
    p.pos = [0, 0, -.035 + .035 * s(t, 1, -.1)]
    p.corps[0] = -6 * f
    p.rot["dos"] = [7 * f, 0, 0]
    p.rot["poitrine"] = [5 * f, 0, 0]
    tete(p, 2, 0, cou=-15 - 5 * f)
    p.gueule = 6
    p.oreilles = [26, 2]
    p.queue = [-2, 0, 6 + 8 * f]
    for c in "LR":
        p.pattes["AV." + c].d[1] *= 1.12
        p.pattes["AR." + c].d[1] = p.pattes["AR." + c].d[1] * 1.1 + .03
    return p


def boite(t):
    """Blessé : l'antérieur droit à peine posé."""
    p = allure("boite", t)
    q = p.pattes["AV.R"]
    q.d = [0, q.d[1] * .5 + .02, .07 + q.d[2] * .3]
    q.pli = -30
    q.doigts = -20
    p.pos = [-.015, 0, -.035 + .02 * s(t, 1, .1)]
    p.corps[0] = -2 + 3 * s(t, 1, .1)
    tete(p, 0, 0, cou=-22 + 8 * s(t, 1, .1))
    p.oreilles = [26, 7]
    p.queue = [46, 3 * s(t), -4]
    return p


def rampe(t):
    """Avance ventre bas, craintif ou à l'affût."""
    p = allure("rampe", t)
    p.pos = [.006 * s(t), -.02, -.13]
    tete(p, 2, 2 * s(t), cou=-24)
    p.oreilles = [18, 4]
    p.queue = [40, 0, -4]
    return p


CLIPS = {
    "debout": (4.0, True, debout), "regarde": (5.0, True, regarde), "alerte": (2.0, True, alerte),
    "renifle": (3.0, True, renifle), "mange": (2.0, True, mange), "creuse": (2.0, True, creuse),
    "aboie": (0.9, False, aboie), "grogne": (2.0, True, grogne), "gemit": (2.0, True, gemit),
    "hurle": (4.0, False, hurle), "content": (1.2, True, content), "jeu": (2.0, True, jeu),
    "peur": (2.0, True, peur), "ebroue": (1.4, False, ebroue), "assis": (4.0, True, assis),
    "donne_patte": (2.6, False, donne_patte), "gratte": (2.2, False, gratte), "hurle_assis": (4.0, False, hurle_assis),
    "couche": (4.0, True, couche), "couche_tete": (4.0, True, couche_tete), "dort": (4.0, True, dort),
    "ventre": (2.4, True, ventre), "attaque": (1.3, False, attaque), "touche": (0.6, False, touche),
    "meurt": (2.2, False, meurt), "mort": (1.0, True, mort),
    "marche": (ALLURES["marche"][0], True, marche), "trot": (ALLURES["trot"][0], True, trot),
    "galop": (ALLURES["galop"][0], True, galop), "boite": (ALLURES["boite"][0], True, boite),
    "rampe": (ALLURES["rampe"][0], True, rampe),
}
