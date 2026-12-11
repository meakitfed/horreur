# Horreur

Horreur coop à la 1re personne (Godot 4.7), jouable à plusieurs via Steam (P2P), avec vocal de proximité.

## Jouer
1. Télécharger le zip de la dernière version dans **Releases** et le dézipper.
2. Lancer Steam (connecté), puis `Horreur.exe`.
3. **Héberger une partie**, puis **Inviter des amis** (ou Maj+Tab dans le jeu).
   Ton ami : **Rejoindre un ami**, ou accepter l'invitation Steam.
4. L'hôte lance la partie. Échap : pause / options (micro ouvert ou push-to-talk sur V).

Tout le monde doit avoir la même version. Steam affiche « Spacewar » : c'est l'App ID de test de Valve (480).

## Développer
- Ouvrir le dossier dans Godot 4.7. Tests : voir `CLAUDE.md`.
- Tester à deux sur un seul PC : lancer deux instances avec l'argument `--net-enet` (boutons [dev] du menu).
- Publier : `powershell -ExecutionPolicy Bypass -File tools/release.ps1 0.1.1`.
