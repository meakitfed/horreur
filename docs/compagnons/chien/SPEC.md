# Le chien — spécification

Un berger allemand errant, craintif, que les joueurs peuvent apprivoiser. C'est la relation centrale du jeu :
elle se gagne lentement, se voit dans son corps (oreilles, queue, regard) avant de se lire à l'écran, et se paie.
Exigences numérotées : chaque test cite la sienne.

## 1. Promesse au joueur
1. Au début, il aboie sur tout le monde, et aboyer attire les monstres. **Être gentil avec lui rend la partie plus silencieuse.**
2. À force de temps passé, de nourriture et de caresses, il choisit **un maître**. Il le suit, à sa façon.
3. On lui parle : il comprend des ordres, plus ou moins bien, selon qui parle et son humeur.
4. Il sent les ennemis avant les joueurs et les prévient. S'il aime assez quelqu'un, il se jette sur le monstre à sa place.
5. Il peut mourir, pour de bon. On peut le sauver si l'on fait vite.

## 2. Relation (REL)
- **REL-1** Relation propre à chaque joueur : `affection` (−100..100), `confiance` (0..100), `familiarité` (0..100, temps passé près de lui).
- **REL-2** Tout ce qui la change est un **événement de soin** décrit en données : caresse, nourriture, soin, jeu, félicitations,
  présence calme, ordre réussi, protection ; coup, cri, abandon, vol de nourriture. Chacun a son effet sur les trois valeurs.
- **REL-3** Répéter un même geste rapporte de moins en moins (rendement décroissant, récupère avec le temps). On ne devient pas
  son ami en martelant une touche : **le temps passé près de lui compte toujours** (la familiarité plafonne l'affection utile).
- **REL-7** Rien n'est obligatoire : ni nourriture ni caresse. Rythmes visés, vérifiés par simulation : bons gestes, il se détend en 1 min,
  ami vers 3 min, maître en 3 à 4 min ; sans nourriture, maître vers 4 à 5 min ; **simple habituation** (rester à portée de vue,
  à 6 m ou moins), il se détend en 2 min, maître en 6 min au plus.
- **REL-4** Paliers, en données : `hostile`, `inconnu`, `connu`, `ami`, `intime`. Ils règlent aboiement à la vue, distance de fuite,
  caresses acceptées, ordres écoutés, protection.
- **REL-5** L'oubli est lent : sans contact, affection et confiance reviennent peu à peu vers un plancher gagné ; la familiarité baisse à peine.
- **REL-6** Une brutalité pèse plus lourd que dix caresses. Un ami qui le frappe est d'abord fui avec tristesse, pas mordu.

## 3. Maître (MAI)
- **MAI-1** Le premier joueur à atteindre le palier et le score requis devient maître. Un seul maître à la fois, ou aucun.
- **MAI-2** Score d'attachement = affection, confiance, familiarité + **soins récents** (moyenne qui s'efface en quelques minutes).
- **MAI-3** Le maître change si un autre le dépasse d'une marge **pendant une durée soutenue** (pas de va-et-vient).
- **MAI-4** Un maître qui ne s'en occupe plus voit son score baisser ; sous un seuil, le chien n'a plus de maître.
- **MAI-5** Maître mort ou parti : le chien le pleure (gémit, reste près du lieu), puis se rapproche du joueur qu'il aime le plus.
- **MAI-6** Le changement se voit et se dit : le chien va vers le nouveau maître ; message court aux deux joueurs concernés.

## 4. Comportement (CMP)
- **CMP-1** Il suit son maître **sans être collé** : distance variable, passe devant, traîne, s'arrête renifler, rattrape au trot ou au galop.
- **CMP-2** Chaotique mais crédible : petites envies tirées au hasard (renifler, creuser, se gratter, s'ébrouer, courir en rond, inviter au
  jeu, fixer le noir) dont la fréquence dépend de son humeur, de ses besoins et de sa personnalité.
- **CMP-3** Besoins : faim, énergie, attention, peur. Affamé, il mendie, écoute moins et va vers celui qui a de la nourriture en main.
- **CMP-4** Personnalité tirée au début (courage, obéissance, joueur, gourmand, bavard), visible sur la durée.
- **CMP-5** Accueil : selon le palier du joueur aperçu, il aboie, grogne, recule, observe, remue la queue ou court lui faire la fête.
- **CMP-6** Immobile, il choisit une attitude qui se tient : debout, assis, couché, endormi près du maître à l'abri.
- **CMP-7** Il passe les portes ouvertes ; devant une porte fermée entre lui et son maître, il gratte et gémit.
- **CMP-8** Il n'est jamais bloqué longtemps : perdu loin et hors de vue de tous, il rejoint son maître.
- **CMP-9** Réactions au monde : sursaute aux coups et au tonnerre, s'écarte si on lui court dessus, regarde qui lui parle.

## 5. Ordres et parole (ORD)
- **ORD-1** Module générique « parler à un PNJ », indépendant du chien : phrase → intention (ordre, destinataire, ton, cible, confiance).
- **ORD-2** Trois entrées, une seule chaîne : **la voix** (voix vers texte), **le clavier** (Entrée : dire une phrase), le **sifflet** (B : rappel).
  Tout est donc jouable sans micro.
- **ORD-3** Ordres en données : motifs (expressions régulières), exemples positifs et négatifs vérifiés par les tests. Tolère accents,
  politesse, hésitations et fautes de la reconnaissance vocale. Français, avec les mots anglais courants (« sit », « good boy »).
- **ORD-4** Ordres du chien : viens · suis-moi · reste · assis · couché · debout · donne la patte · fais le mort / roule · va là-bas (point visé) ·
  cherche (nourriture, objet) · rapporte · lâche · garde · attaque · aboie · chut · doucement (ventre à terre) · va voir <joueur> · va-t'en · stop.
- **ORD-5** Paroles sans ordre : félicitations, gronderie, appel par son nom, douceur. Elles touchent la relation et l'humeur.
- **ORD-6** On peut le **nommer** : « tu t'appelles Rex » (maître seulement). Il répond ensuite à ce nom, même mal transcrit.
- **ORD-7** Obéissance = palier, confiance, personnalité, besoins, peur, distance, ordre adressé par son nom. Un refus **se voit** : il regarde,
  penche la tête, bâille, gémit. Répéter l'ordre agace ; féliciter après un ordre réussi l'ancre (il apprend).
- **ORD-8** « Attaque » n'est obéi que par confiance forte, jamais contre un joueur.
- **ORD-9** Portée : la voix porte à une distance réaliste ; le sifflet beaucoup plus loin, mais les monstres l'entendent aussi.

## 6. Interactions (INT)
- **INT-1** E sur le chien, selon la situation : Caresser · Gratter le ventre (s'il est sur le dos) · Donner <aliment en main> · Soigner
  (bandage en main) · Prendre la balle · Calmer (s'il a peur) · Dire adieu (s'il est mort).
- **INT-2** Caresser un chien qui n'en veut pas : il grogne, puis **claque des dents** (avertissement, petits dégâts), la relation recule.
- **INT-3** Aliment posé au sol près de lui : il vient le manger de lui-même ; le bénéfice va à celui qui l'a posé. C'est la façon d'approcher un chien méfiant.
- **INT-4** Balle : lancée, il la rapporte (s'il joue le jeu). S'accroupir près de lui et ne pas bouger le met en confiance.
- **INT-5** Objets nouveaux : croquettes, balle, bandage ; trouvables dans les maisons.
- **INT-6** Frapper le chien avec une arme est possible, et a les conséquences de REL-6.

## 7. Danger et sacrifice (DAN)
- **DAN-1** Il sent un monstre plus loin que les joueurs et sans ligne de vue. Alerte graduée : oreilles et regard fixés vers la menace →
  grognement → aboiement. **Son corps pointe la direction.**
- **DAN-2** Avec un maître, il préfère grogner à aboyer (moins de bruit) ; « chut » le fait taire, au prix de sa tension.
- **DAN-3** Aboyer attire les monstres à portée (bruit réel transmis à leur ouïe).
- **DAN-4** Selon courage et relation : fuir, se cacher derrière le maître, s'interposer, attaquer pour faire diversion.
- **DAN-5** **Sacrifice** : si un joueur assez aimé est saisi, ou va l'être, le chien à portée se jette sur le monstre, **interrompt la saisie**,
  l'étourdit et le fait fuir. Il en sort gravement blessé.
- **DAN-6** Blessé grave : il gît et gémit ; quelques minutes pour le soigner au bandage. Sinon il meurt. Sauvé, il boite puis guérit.
- **DAN-7** Mort : définitive pour la partie. Le corps reste ; on peut lui dire adieu. Celui qu'il a sauvé le sait.
- **DAN-8** Se sacrifier n'arrive jamais à moitié par hasard : palier `ami` au moins, et la probabilité monte avec l'affection (certaine pour un maître intime).

## 8. Présentation (PRE)
- **PRE-1** L'état se lit d'abord sur le corps : queue, oreilles, regard, posture, voix. Pas de jauge permanente.
- **PRE-2** Texte minimal : nom et humeur dans l'invite quand on le vise, message court aux grands moments (l'ami, le maître, le sacrifice).
- **PRE-3** Réaliste : modèle de berger allemand photoréaliste, une trentaine d'animations, transitions fondues, tête qui suit du regard.

## 9. Technique (TEC)
- **TEC-1** Hôte = autorité (cerveau, relation, ordres) ; ailleurs, marionnette interpolée. Même vue chez tous, arrivée tardive comprise.
- **TEC-2** Toute valeur de jeu en `.tres` ; ajouter un ordre, un comportement, un soin, un palier ou une espèce = 1 fichier + 1 ligne.
- **TEC-3** Aucune modification de `core/` ni `procgen/` (les 50 mondes livrés restent valables).
- **TEC-4** Budget : moins de 0,5 ms par image en moyenne pour un chien chez l'hôte.
- **TEC-5** Module communication réutilisable tel quel par un futur PNJ humain.

## 10. Hors périmètre (prévu, pas fait)
Plusieurs chiens, reproduction, dressage par récompense multi-étapes, sauvegarde entre parties, PNJ humains qui parlent.
