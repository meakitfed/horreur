---
name: monster-spec
description: Crée la spec d'un nouveau monstre pour le jeu d'horreur en interrogeant l'utilisateur sur son apparence, son comportement, sa perception, son attaque et sa place dans le jeu. À utiliser quand l'utilisateur veut ajouter, concevoir ou décrire un monstre (« nouveau monstre », « /monster-spec », « je veux une créature qui… »).
---

# Spec de monstre

But : produire **une spec par monstre**, écrite à partir des réponses de l'utilisateur, avant toute ligne de code.

## Règles
- N'invente aucun comportement, aucune mécanique ni aucune conséquence. Ce que l'utilisateur ne précise pas va dans « Questions ouvertes », pas dans la spec.
- Pose les questions par petits lots (2 à 4) avec AskUserQuestion. Propose des options concrètes inspirées du genre (Phasmophobia, Lethal Company, Amnesia, SCP…) et laisse toujours la réponse libre. N'enchaîne pas plus de 4 lots : regroupe.
- Avant de poser les questions, lis `CLAUDE.md` et les specs existantes (`monsters/*/SPEC.md`) pour éviter les doublons et pour signaler ce qui existe déjà dans le module de base `monsters/_base/` (états, perception, attaque, effet sur la lampe ; voir `monsters/_base/INTEGRATION.md`).

## Questions à couvrir
1. **Concept** : nom, apparence, silhouette, taille. Modèle procédural ou modèle importé (source ?).
2. **Rôle dans le jeu** : rôdeur permanent, apparition rare, gardien d'un lieu, événement scripté ? Combien d'exemplaires en même temps, et où apparaît-il (biome, intérieur ou extérieur, moment) ?
3. **Mouvement** : façon de se déplacer, vitesses (comparées au joueur, qui marche à 2,4 et sprinte à 4,2 m/s), capacités particulières (portes, plafonds, eau, téléportation…).
4. **Perception** : vue, ouïe, réaction à la lampe, autres sens. Ce qui le fait repérer le joueur et ce qui le fait perdre sa trace.
5. **Comportement** : états souhaités et transitions. Comment il fait monter la tension avant d'attaquer, et quels signaux préviennent le joueur (sons, lumière, visuel).
6. **Attaque** : déroulé, ce que voit et entend le joueur, et la conséquence. Si la conséquence n'est pas décidée, l'écrire dans « Questions ouvertes ».
7. **Contre-jeu** : comment le joueur peut l'éviter, le fuir ou le repousser, éventuellement ses faiblesses.
8. **Son et ambiance** : sons attendus, effets sur l'environnement.
9. **Hors périmètre** : ce qu'il ne doit surtout pas faire.

## Sortie
Écris `monsters/<nom_en_snake_case>/SPEC.md` avec ce gabarit (sections vides retirées) :

```markdown
# <Nom>
> Une phrase de pitch.

## Apparence
## Rôle et apparition
## Mouvement
## Perception
## Comportement (états → transitions)
## Signaux au joueur
## Attaque et conséquence
## Contre-jeu
## Son
## Paramètres (valeurs réglables, avec unités)
## Hors périmètre
## Questions ouvertes
```

Ensuite :
- Montre un résumé de la spec à l'utilisateur, en 10 lignes au plus.
- Indique ce qui réutilise le module de base des monstres et ce qui serait nouveau.
- Demande s'il veut lancer l'implémentation. Ne code rien sans son accord.
