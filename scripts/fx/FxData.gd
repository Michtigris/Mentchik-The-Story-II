extends RefCounted
## Généré par tools/make_fx_sprites.py - ne pas modifier à la main.

const FX := {
	"ring_small": {
	 "w": 48,
	 "h": 48,
	 "frames": 7,
	 "fps": 16,
	 "loop": false
	},
	"ring_medium": {
	 "w": 96,
	 "h": 96,
	 "frames": 7,
	 "fps": 16,
	 "loop": false
	},
	"ring_large": {
	 "w": 176,
	 "h": 176,
	 "frames": 7,
	 "fps": 16,
	 "loop": false
	},
	"ring_huge": {
	 "w": 320,
	 "h": 320,
	 "frames": 9,
	 "fps": 12,
	 "loop": false
	},
	"impact_small": {
	 "w": 72,
	 "h": 20,
	 "frames": 7,
	 "fps": 14,
	 "loop": false
	},
	"impact_large": {
	 "w": 120,
	 "h": 30,
	 "frames": 7,
	 "fps": 14,
	 "loop": false
	},
	"slash": {
	 "w": 56,
	 "h": 56,
	 "frames": 6,
	 "fps": 18,
	 "loop": false
	},
	"warning_small": {
	 "w": 28,
	 "h": 8,
	 "frames": 6,
	 "fps": 10,
	 "loop": true
	},
	"warning_medium": {
	 "w": 76,
	 "h": 12,
	 "frames": 6,
	 "fps": 10,
	 "loop": true
	},
	"warning_large": {
	 "w": 116,
	 "h": 19,
	 "frames": 6,
	 "fps": 10,
	 "loop": true
	},
	"rock": {
	 "w": 20,
	 "h": 20,
	 "frames": 3,
	 "fps": 1,
	 "loop": true
	},
	"rock_break": {
	 "w": 40,
	 "h": 26,
	 "frames": 6,
	 "fps": 14,
	 "loop": false
	},
	"shard": {
	 "w": 12,
	 "h": 12,
	 "frames": 4,
	 "fps": 1,
	 "loop": true
	},
	"fireball": {
	 "w": 16,
	 "h": 16,
	 "frames": 4,
	 "fps": 12,
	 "loop": true
	},
	"wave": {
	 "w": 30,
	 "h": 24,
	 "frames": 4,
	 "fps": 12,
	 "loop": true
	},
	"orb": {
	 "w": 16,
	 "h": 16,
	 "frames": 6,
	 "fps": 12,
	 "loop": true
	},
	"bolt": {
	 "w": 20,
	 "h": 10,
	 "frames": 4,
	 "fps": 14,
	 "loop": true
	},
	"bolt_hit": {
	 "w": 20,
	 "h": 20,
	 "frames": 5,
	 "fps": 20,
	 "loop": false
	},
	"spark": {
	 "w": 22,
	 "h": 22,
	 "frames": 5,
	 "fps": 18,
	 "loop": false
	},
	"crescent": {
	 "w": 26,
	 "h": 40,
	 "frames": 6,
	 "fps": 1,
	 "loop": true
	},
	"flask": {
	 "w": 12,
	 "h": 15,
	 "frames": 4,
	 "fps": 10,
	 "loop": true
	},
	"explosion": {
	 "w": 76,
	 "h": 76,
	 "frames": 9,
	 "fps": 16,
	 "loop": false
	},
	"bolt_dark": {
	 "w": 20,
	 "h": 10,
	 "frames": 4,
	 "fps": 14,
	 "loop": true
	},
	"bolt_hit_dark": {
	 "w": 20,
	 "h": 20,
	 "frames": 5,
	 "fps": 20,
	 "loop": false
	},
	"crescent_dark": {
	 "w": 26,
	 "h": 40,
	 "frames": 6,
	 "fps": 1,
	 "loop": true
	},
	"flask_dark": {
	 "w": 12,
	 "h": 15,
	 "frames": 4,
	 "fps": 10,
	 "loop": true
	},
	"explosion_dark": {
	 "w": 76,
	 "h": 76,
	 "frames": 9,
	 "fps": 16,
	 "loop": false
	},
	"enemy_shot": {
	 "w": 14,
	 "h": 10,
	 "frames": 4,
	 "fps": 12,
	 "loop": true
	},
	"blood": {
	 "w": 26,
	 "h": 26,
	 "frames": 6,
	 "fps": 16,
	 "loop": false
	},
	"puff": {
	 "w": 28,
	 "h": 12,
	 "frames": 5,
	 "fps": 16,
	 "loop": false
	},
	"heal": {
	 "w": 20,
	 "h": 26,
	 "frames": 7,
	 "fps": 12,
	 "loop": false
	},
	"flame": {
	 "w": 40,
	 "h": 52,
	 "frames": 9,
	 "fps": 14,
	 "loop": false
	},
	"vent_flame_0": {
	 "w": 24,
	 "h": 35,
	 "frames": 6,
	 "fps": 12,
	 "loop": true
	},
	"vent_flame_1": {
	 "w": 30,
	 "h": 41,
	 "frames": 6,
	 "fps": 12,
	 "loop": true
	},
	"vent_flame_2": {
	 "w": 30,
	 "h": 87,
	 "frames": 6,
	 "fps": 12,
	 "loop": true
	},
	"wisp": {
	 "w": 8,
	 "h": 14,
	 "frames": 5,
	 "fps": 9,
	 "loop": false
	},
	"crystal_spike_0": {
	 "w": 19,
	 "h": 27,
	 "frames": 5,
	 "fps": 22,
	 "loop": false
	},
	"crystal_spike_1": {
	 "w": 21,
	 "h": 46,
	 "frames": 5,
	 "fps": 22,
	 "loop": false
	},
	"crystal_spike_2": {
	 "w": 23,
	 "h": 63,
	 "frames": 5,
	 "fps": 22,
	 "loop": false
	},
	"crystal_warn": {
	 "w": 19,
	 "h": 22,
	 "frames": 6,
	 "fps": 12,
	 "loop": true
	},
	"lava": {
	 "w": 44,
	 "h": 12,
	 "frames": 4,
	 "fps": 8,
	 "loop": true
	},
	"shield": {
	 "w": 72,
	 "h": 72,
	 "frames": 6,
	 "fps": 10,
	 "loop": true
	}
}
