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

- Niveaux 1 à 7 : un **Colosse**. Niveau 8 : **BOZ**.
- Le boss du niveau x reçoit x+1 types de gemmes (5 max), puis x tirages parmi eux (niveau 3 max).
- Sa gemme de plus haut niveau (au hasard en cas d'égalité) choisit son **apparence** et son nom : Colosse du Temps (avant-bras flottant), Ailé (pattes d'oiseau), Miroir (bouclier), Bicéphale (bras-canon), Molosse de pierre (quatre pattes), Titan, Faucheur (bras-lames), Colosse de marbre (sans jambes, sur un socle) ou Démon (quatre bras).
- Chaque gemme lui donne des **capacités** : 3 au niveau 1 (une au corps, une à distance, une qui agit sur les sbires déjà présents), une 4e au niveau 2, une 5e au niveau 3. Il tire ses attaques au hasard parmi ses attaques de base (griffe, plongeon, éboulis, frappe au sol, invocation) et ses capacités. La liste est dans `ABILITIES` (`scripts/enemies/BossColossus.gd`).
- Chaque attaque est annoncée (pose, couleur, marque au sol). Après une attaque, il clignote : il prend double dégâts.
- Sous 25 % de vie il devient **furieux** (une fois) : +20 % de vie, lave dans les fissures, ondes de choc et flaques de lave.
- Si tu meurs, tu repars du début du niveau : l'arène se rouvre et un nouveau boss est tiré (nouvelles gemmes, nouvelle apparence).

## Gardien (semi-boss) et golem

- Au milieu de chaque niveau attend un **Gardien** : une grosse gargouille, bien plus solide qu'une gargouille ordinaire (12 + 3 par niveau, contre 3), moins qu'un boss. Il frappe de près, arme son coup (il rougeoie) puis charge ; à partir du niveau 2 il bondit aussi et lance une onde de choc de chaque côté.
- À sa mort il lâche un butin à ramasser : 40 % **+1 point de coût**, 30 % un **bonus** (+1 cœur, +1 attaque, vitesse d'attaque x2 — la recharge du tir, de l'onde et de la grenade est divisée par 2 — ou le golem, à chances égales), 15 % un **vitrail** au hasard (équipé tout de suite), 15 % rien.
- Les bonus et le golem durent jusqu'à la fin du niveau ou la prochaine mort. Le point de coût et le vitrail ne sont gardés que si le niveau est terminé. Si tu meurs, le Gardien revient et son butin est retiré au sort.
- Le **golem de pierre** suit Mentchik : plus lent que lui, il presse le pas quand il est distancé (et passe sous terre s'il est coincé ou vraiment trop loin), saute sur les murets et les caisses, prend l'aggro d'un seul ennemi à la fois (jamais d'un boss ni d'un Gardien), a 14 points de vie et frappe 1 dégât toutes les 0,75 s. À l'entrée de la salle du boss il passe le portail juste avant la fermeture, puis frappe aussi le boss.
- Code : `scripts/enemies/MiniBoss.gd`, `scripts/companions/StoneGolem.gd`, butin dans `scripts/levels/LevelController.gd` (`miniboss_loot`), butin provisoire dans `scripts/core/GameState.gd`. Sprites : `tools/make_semiboss_sprites.py`.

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
- `tools/make_boss_sprites.py` → `img/boss/<apparence>/` (9 apparences, 22 animations)
- `tools/make_fx_sprites.py` → `img/fx/` (effets, icônes)
- `tools/make_enemy_sprites.py` → `img/enemies/` (gargouilles volante, sauteuse, tireuse)
