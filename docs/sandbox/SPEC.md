# Bac à sable — spécification

Une entrée du menu principal qui ouvre un petit lieu fermé où tout le contenu du jeu s'essaie tout de suite, seul, sans génération de monde.

## Exigences
- **BAC-1** Bouton « Bac à sable » au menu principal, partie solo. Chargement en quelques secondes : ni camionnette, ni monde généré.
- **BAC-2** Compact : un hall central, des salles autour, tout à moins de 30 s de marche ; panneau au-dessus de chaque salle.
- **BAC-3** **Salle des objets** : un exemplaire de chaque `SurvivalRegistry.ITEMS`, rangé par catégorie, nom affiché, qui réapparaît une fois pris.
- **BAC-4** **Salles des monstres** : une pièce fermée et vitrée par monstre de `MonsterRegistry.DEFS`, plus une pour un monstre procédural
  (coupés en jeu, mais essayables ici). Leviers dehors : faire apparaître, retirer, ouvrir la porte, endormir ou réveiller.
- **BAC-5** **Enclos du chien** : nouveau chien, relation réglée sur chaque palier, faim, peur, blessure, mort ; gamelle, balle, obstacles, porte ;
  affiche des ordres compris ; dernière phrase entendue et ordre reconnu affichés au mur.
- **BAC-6** **Salle des états** : essayer chaque effet, maladie, pilule et vaccin ; tout guérir.
- **BAC-7** **Atelier** : cuisson, barricade, maison type avec porte et interrupteurs.
- **BAC-8** **Ciel** : heure du jour, soleil, météo. Événements du directeur déclenchables un par un.
- **BAC-9** Joueur : invincible, faim et fatigue gelées, soin, retour au hall.
- **BAC-10** Rempli **depuis les registres** : un objet, un monstre, un effet ajouté au jeu y apparaît sans rien toucher ici.
- **BAC-11** Mêmes scripts que la vraie partie (survie, armes, chien, parole), jamais de copie : ce qui marche ici marche en jeu.
- **BAC-12** Un test vérifie que chaque entrée de chaque registre est présente et que la scène s'ouvre sans erreur.

## Dépend de
Le chien assemblé (`docs/compagnons/chien/TASKS.md`, T6).
