# Mentchik The Story II

Jeu de plateforme / action 2D (Godot 4.2.2). Suite de Mentchik The Story : gemmes à niveaux, sandevistan et boss de fin de niveau.

## Lancer le jeu

- **Jouer** : `build/Mentchik The Story II_vNN.exe` (le numéro le plus grand).
- **Ouvrir dans Godot** : double-clic sur `Ouvrir dans Godot.bat`, puis F5.
- **Nouvel .exe** : `export_next.ps1`. **Version web** : `tools/export_web.ps1`.

## Touches

| Touche | Action |
|---|---|
| Q / D ou flèches | Se déplacer |
| Espace | Sauter |
| J | Tir |
| K | Onde (aura) |
| H | Grenade |
| L | Pouvoir secondaire (soin de la gemme verte) |
| Shift | Dash (gemme violette) |
| U | Sandevistan (gemme du Temps), U à nouveau pour annuler |
| S / bas en l'air | Plongée (Écrasement « Météore ») |
| I | Menu des gemmes |
| Échap | Retour au hub |

## Gemmes

- 9 gemmes, 3 niveaux chacune. Niveau 1 : un effet. Niveau 2 : choix entre 2 options. Niveau 3 : choix entre 3. Le choix est définitif pour la partie.
- À la fin de chaque niveau, le boss lâche une gemme au hasard : elle se débloque, ou monte d'un niveau si tu l'as déjà. Une gemme niveau 3 ne retombe plus.
- 3 gemmes équipées au maximum, et la somme de leurs coûts ne doit pas dépasser le **budget** : +1 par niveau terminé, +1 par succès (finir le niveau sans mourir, ou battre le boss sans prendre de coup).

| Gemme | Niveau 1 |
|---|---|
| Temps (turquoise) | Sandevistan : ralentit le monde |
| Impulsion (rose) | +1 saut en l'air, révèle les plateformes invisibles |
| Réflexion (rouge) | Tes tirs renvoient les projectiles ennemis |
| Tir croisé (orange) | Tire aussi derrière toi |
| Accélération (verte) | Course et recharges plus rapides, soin |
| Écrasement (jaune) | Retomber sur un ennemi le blesse |
| Dash (violette) | Débloque le dash |
| Régénération (blanche) | Soin en tuant des ennemis |
| Corruption (noire) | Dégâts x2, mais 1 cœur |

Toutes les valeurs (effets, durées, coûts) sont dans `scripts/core/GemData.gd`.

## Boss

- Niveaux 1 à 7 : le **Colosse Gargouille**. Niveau 8 : **BOZ**.
- Le boss du niveau x reçoit x+1 types de gemmes (5 max), puis x tirages parmi eux (niveau 3 max), avec une option au hasard. Ses gemmes ont -20 % de durée et de recharge.
- Chaque attaque est annoncée (couleur, ombre rouge au sol). Après une attaque, il clignote : il prend double dégâts.
- Si tu meurs, tu repars du début du niveau : l'arène se rouvre et le boss se rendort avec toute sa vie (et les mêmes gemmes).

## Code

| Fichier | Rôle |
|---|---|
| `scripts/core/GemData.gd` | Données des gemmes (niveaux, options, coûts) |
| `scripts/core/GameState.gd` | Progression, budget, tirage, sauvegarde |
| `scripts/powers/PowerManager.gd` | Effets des gemmes équipées |
| `scripts/player/PlayerController.gd` | Joueur, sandevistan, caméra |
| `scripts/core/SandevistanTime.gd` | Parts de ralenti (joueur, recharges, munitions, caméra) |
| `scripts/enemies/BossColossus.gd` | Boss : attaques, phases, mort |
| `scripts/levels/LevelController.gd` | Niveau, arène, barre de vie du boss, récompense |
| `scripts/ui/` | Menu des gemmes, choix d'option, HUD |

## Tests

- `tools/run_tests.ps1` : tests automatiques (données, budget, sauvegarde, combat de boss complet, toutes les options de gemmes). Environ 1 minute.
- `tools/run_balance.ps1` : un bot combat le boss de chaque niveau sans gemme et affiche la durée et les coups reçus. Environ 10 minutes.

Les deux utilisent une sauvegarde de test : la vraie partie n'est jamais modifiée.

## Images générées

- `tools/make_platform_texture.py` → `img/plateforme.png`
- `tools/make_crate_texture.py` → `img/caisse.png`, `img/caisse_relief.png`
- `tools/make_colossus_sprites.py` → `img/colosse/`
