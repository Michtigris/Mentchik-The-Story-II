extends RefCounted
## Généré par tools/make_boss_sprites.py - ne pas modifier à la main.

const FRAME_SIZE := Vector2i(128, 104)
const ORIGIN := Vector2(60, 100)   # point au sol entre les pieds
## Apparences : dossier dans img/boss/ -> nom affiché.
const SKINS := {
	"temps": "COLOSSE DU TEMPS",
	"impulsion": "COLOSSE AILÉ",
	"reflexion": "COLOSSE MIROIR",
	"tir": "COLOSSE BICÉPHALE",
	"acceleration": "MOLOSSE DE PIERRE",
	"ecrasement": "COLOSSE TITAN",
	"dash": "COLOSSE FAUCHEUR",
	"regeneration": "COLOSSE DE MARBRE",
	"corruption": "COLOSSE DÉMON"
}
const ANIMS := {
	"sleep": {
	 "frames": 1,
	 "fps": 1,
	 "loop": true
	},
	"wake": {
	 "frames": 6,
	 "fps": 8,
	 "loop": false
	},
	"idle": {
	 "frames": 4,
	 "fps": 5,
	 "loop": true
	},
	"walk": {
	 "frames": 6,
	 "fps": 8,
	 "loop": true
	},
	"recover": {
	 "frames": 2,
	 "fps": 5,
	 "loop": true
	},
	"claw_ready": {
	 "frames": 4,
	 "fps": 10,
	 "loop": false
	},
	"claw_hit": {
	 "frames": 4,
	 "fps": 14,
	 "loop": false
	},
	"jump_ready": {
	 "frames": 4,
	 "fps": 10,
	 "loop": false
	},
	"jump_up": {
	 "frames": 2,
	 "fps": 10,
	 "loop": true
	},
	"hover": {
	 "frames": 4,
	 "fps": 10,
	 "loop": true
	},
	"fall": {
	 "frames": 2,
	 "fps": 12,
	 "loop": true
	},
	"land": {
	 "frames": 3,
	 "fps": 12,
	 "loop": false
	},
	"roar": {
	 "frames": 8,
	 "fps": 10,
	 "loop": false
	},
	"guard": {
	 "frames": 4,
	 "fps": 10,
	 "loop": false
	},
	"inhale": {
	 "frames": 2,
	 "fps": 6,
	 "loop": true
	},
	"spit": {
	 "frames": 3,
	 "fps": 10,
	 "loop": false
	},
	"charge_ready": {
	 "frames": 4,
	 "fps": 10,
	 "loop": false
	},
	"charge": {
	 "frames": 2,
	 "fps": 14,
	 "loop": true
	},
	"throw": {
	 "frames": 7,
	 "fps": 10,
	 "loop": false
	},
	"slam_ready": {
	 "frames": 4,
	 "fps": 10,
	 "loop": false
	},
	"slam": {
	 "frames": 4,
	 "fps": 12,
	 "loop": false
	},
	"death": {
	 "frames": 6,
	 "fps": 9,
	 "loop": false
	}
}
