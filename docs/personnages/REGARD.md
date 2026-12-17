# Regard des personnages (`player/character/look/`)

Ce qu'un joueur regarde se voit sur son corps chez les autres : les yeux partent d'abord, puis la
tête, puis le buste, puis les pieds.

## Chemin du regard
1. `player.gd` : lacet du nœud et `_pitch`, envoyés 20 fois par seconde en un seul entier (`LookStream.pack`, 16 bits par angle).
2. Chez les autres, `LookStream` rejoue ces états avec 0,1 s de retard, sans à-coup, par le plus court chemin à ±180°.
3. `PlayerAvatar.update()` appelle `CharacterLook.update()`.
4. `LookMotor` (calcul pur, pas interne de 1/120 s) donne le lacet du corps et l'angle de chaque os.
5. `LookModifier` pose ces angles après l'animation et les pieds, avant les bras.
6. Les yeux comblent exactement l'écart entre la tête posée et le regard, dans leurs limites.

Rien d'autre ne passe sur le réseau : yeux, clignements et coups d'œil sont calculés chez chacun.

## Pour les autres modules (`PlayerAvatar.look`)
- `body_yaw_offset` (radians) : angle du corps affiché au regard, positif si le regard est à gauche du corps.
- `body_yaw_speed` (rad/s) et `turning` : rotation du corps en cours (pas sur place).
- `head_direction()`, `eye_direction()`, `eye_position()` : résultat de la dernière pose, dans le monde.
- `aim(delta, lacet, tangage)` : modèle posé, sans joueur (aperçu du menu).

Le corps suit en continu en marche et en l'air. À l'arrêt, il suit au-delà de 55°, ou après 1,6 s au-delà de 25°.

## Régler
- `look_default.tres` (`LookProfile`) : un `LookBone` par os (part, limites, temps de réponse), seuils du corps, yeux, attention, parole.
- `look_eyes.tres` (`LookEyeStyle`) : taille, place et paupières des yeux ; les couleurs sont dans `eye.gdshader`.

## Les yeux
Les quatre modèles n'ont ni os d'œil ni blanc d'œil : deux petits cubes bruns d'un seul matériau
(« Eye » ou « Brown »), soudés à la tête. Un iris déplacé sur ces cubes serait illisible. `LookEyes`
les masque et met à leur place deux globes attachés à l'os de la tête ; le shader y dessine blanc,
iris, pupille et paupières d'après la direction du regard. Aucun fichier de modèle n'est modifié, et
un nouveau personnage Quaternius marche sans réglage.

## Attention
Les yeux seuls (jamais la tête) se posent un instant sur un élément à moins de 9° du centre du
regard : visage d'un coéquipier en vue, objet visé à portée d'interaction. Ajouter une source : un
script dans `sources/` qui étend `LookSource` et surcharge `points()`, et une ligne dans `sources` de
`look_default.tres`, avec sa priorité.

## Parole
Pas d'os de mâchoire ni de forme de bouche : les lèvres ne bougent pas. La voix reçue
(`VoicePlayback.level`) donne un hochement de tête de 2° au plus, que les yeux compensent.

Tests : `test_look`. Planches à regarder, après accord : `tools/screenshots/look_shots.gd`.
