# Archétypes de monstres procéduraux (phase 2)

La graine choisit d'abord un archétype (tirage pondéré), puis les gènes sont tirés dans ses plages.
Données : `monsters/procedural/archetypes/<id>.tres` (`PMArchetype`), registre `PMArchetypeRegistry.LIST`.
Chaque archétype = **une idée lisible** + 1 détail signature + au plus 2 détails secondaires.
Les noms de détails sont ceux de `PMDetails` (gènes) ou des pièces de la phase 4 (`jaw_teeth`,
`long_fingers`, `ball_joints`).

## Le Grand Maigre penché (`grand_maigre`, poids 1,2)
- **Silhouette** : bipède très grand et très maigre, voûté vers l'avant, bras trop longs, petite tête.
- **Signature** : doigts interminables (`long_fingers`, pièce phase 4) ; secondaires : haillons, cornes.
- **Matière / voix / démarche** : peau pâle, cendre ou écorce ; voix chuchotée ; marche lente, titube ou traîne, immobile longtemps.

## L'Écorché (`ecorche`, poids 1,2)
- **Silhouette** : quadrupède bas et nerveux, crâne long ou plat, gueule démesurée.
- **Signature** : mâchoire et dents (`jaw_teeth`, phase 4) ; secondaires : épines, queue.
- **Matière / voix / démarche** : chair à vif humide et ensanglantée, yeux rouges ou orange ; grognement rauque ; marche accroupie ou galop, bond.

## La Mère-araignée (`mere_araignee`, poids 1,0)
- **Silhouette** : corps gonflé sur huit longues pattes, une paire de bras repliés devant.
- **Signature** : grappe d'yeux noirs (`eyes`, 6 à 16) ; secondaires : excroissances (œufs), épines, bouche sur le corps.
- **Matière / voix / démarche** : pâle, moisie ou cendre ; cliquetis ; marche d'araignée, arrêts nets.

## Le Noyé (`noye`, poids 1,0)
- **Silhouette** : bipède (ou rampant) obèse, gonflé d'eau, tête bulbeuse, bras courts.
- **Signature** : cloques et boursouflures (`growths`) ; secondaires : haillons, tentacules ; combo signature « Remonté du fond ».
- **Matière / voix / démarche** : peau de noyé très humide et translucide, yeux laiteux ; gargouillis ; titube ou se traîne, balancement lourd.

## Le Rampant désarticulé (`rampant`, poids 1,0)
- **Silhouette** : rampant à bras, très asymétrique, voûté, bras longs, genoux à l'envers, jambes mortes traînées.
- **Signature** : membre surnuméraire (`extra_limb`) ; secondaires : haillons, épines, seconde tête.
- **Matière / voix / démarche** : pâle, cire, cendre ou chair à vif ; croassements et cliquetis chaotiques ; rampe, traîne ou se tord, tics.

## La Grappe de chair (`grappe`, poids 0,7)
- **Silhouette** : colonie de petits corps soudés, sans tête, qui sautillent ensemble.
- **Signature** : boursouflures (`growths`) ; secondaires : tentacules, yeux en nombre.
- **Matière / voix / démarche** : chair à vif ou moisissure, humide et veinée ; chœur de petites voix ; sautille, roule.

## Le Ver-gueule (`ver_gueule`, poids 0,8)
- **Silhouette** : long serpent aveugle, tête fendue en quatre, très grande mâchoire.
- **Signature** : gueule et dents (`jaw_teeth`) ; secondaires : épines, excroissances, seconde tête ; combo signature « Renifleur aveugle ».
- **Matière / voix / démarche** : chair à vif, moisie ou pâle, humide ; rugissement grave et rauque ; se tord ou rampe, détente brusque.

## Le Pantin de cire (`pantin_cire`, poids 0,8)
- **Silhouette** : bipède à taille humaine, tête ronde lisse, deux yeux noirs, genoux à l'envers.
- **Signature** : articulations de poupée (`ball_joints`, phase 4) ; secondaire : haillons ; combo signature « Pantin » (image par image). C'est le seul archétype à saccades.
- **Matière / voix / démarche** : cire translucide (« Cire fondante ») ou plastique (« Poupée ») ; rire aigu ; titube par à-coups, longues immobilités.

## Règles communes
- Lueur des yeux bornée bas (`eye_glow` ≤ 0,25) : les yeux reflètent, ils ne brillent pas (phase 1).
- Saccades (`jerk`) et tremblement bornés hors Pantin : bouger lourd et intentionnel.
- Teinte (`skin_hue`) resserrée autour de la matière : palette désaturée et cohérente.
- Gènes d'esprit (curiosité, agressivité...) jamais bornés : le directeur filtre encore dessus (rôdeur).
