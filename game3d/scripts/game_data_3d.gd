class_name GameData3D
extends RefCounted

const CHARACTER_ORDER := ["bumblebee", "optimus", "ironhide", "jazz", "ratchet"]

const CHARACTERS := {
	"bumblebee": {
		"name": "Bumblebee",
		"role": "Hızlı Keşifçi",
		"accent": "#facc15",
		"primary_col": Color("#facc15"),
		"secondary_col": Color("#1e293b"),
		"glow_col": Color("#3cf2ff"),
		"vehicle_type": "sports_car",
		"max_health": 100,
		"robot_speed": 11.5,
		"vehicle_speed": 21.5,
		"dash_speed": 29.0,
		"dash_cooldown": 1.0,
		"shoot_cooldown": 0.15,
		"bolt_damage": 24,
		"bolt_speed": 34.0,
		"bolt_style": "plasma",
		"bolt_piercing": false,
		"ram_damage": 30,
		"robot_tex": "res://assets/bumblebee.svg",
		"vehicle_tex": "res://assets/bumblebee_car.svg",
		"vehicle_label": "SPOR ARABA",
		"special_name": "Stinger Plazma Bombası",
		"special_desc": "Patlayınca geniş alanda elektrik hasarı verir.",
		"special_kind": "stinger",
		"special_cd": 3.4,
		"special_damage": 72,
		"special_radius": 5.5,
		"special_color": "#facc15",
	},
	"optimus": {
		"name": "Optimus Prime",
		"role": "Autobot Lideri",
		"accent": "#3b82f6",
		"primary_col": Color("#dc2626"),
		"secondary_col": Color("#1d4ed8"),
		"glow_col": Color("#38bdf8"),
		"vehicle_type": "truck",
		"max_health": 160,
		"robot_speed": 9.2,
		"vehicle_speed": 17.5,
		"dash_speed": 24.5,
		"dash_cooldown": 1.35,
		"shoot_cooldown": 0.34,
		"bolt_damage": 54,
		"bolt_speed": 30.0,
		"bolt_style": "ion",
		"bolt_piercing": true,
		"ram_damage": 52,
		"robot_tex": "res://assets/optimus_robot.svg",
		"vehicle_tex": "res://assets/optimus_truck.svg",
		"vehicle_label": "ZIRHLI TIR",
		"special_name": "İyon Nova Bombası",
		"special_desc": "Ağır İyon topu patlaması ve geniş şok dalgası.",
		"special_kind": "ion_nova",
		"special_cd": 4.2,
		"special_damage": 105,
		"special_radius": 6.8,
		"special_color": "#38bdf8",
	},
	"ironhide": {
		"name": "Ironhide",
		"role": "Ağır Silah Uzmanı",
		"accent": "#ef4444",
		"primary_col": Color("#b91c1c"),
		"secondary_col": Color("#334155"),
		"glow_col": Color("#fb923c"),
		"vehicle_type": "pickup",
		"max_health": 175,
		"robot_speed": 8.6,
		"vehicle_speed": 17.0,
		"dash_speed": 23.0,
		"dash_cooldown": 1.45,
		"shoot_cooldown": 0.28,
		"bolt_damage": 42,
		"bolt_speed": 31.5,
		"bolt_style": "ion",
		"bolt_piercing": false,
		"ram_damage": 58,
		"robot_tex": "res://assets/ironhide_robot.svg",
		"vehicle_tex": "res://assets/ironhide_truck.svg",
		"vehicle_label": "ZIRHLI PİKAP",
		"special_name": "Üçlü Füze Barajı",
		"special_desc": "Yelpaze şeklinde 3 adet patlayıcı roket fırlatır.",
		"special_kind": "cluster",
		"special_cd": 4.5,
		"special_damage": 58,
		"special_radius": 4.5,
		"special_color": "#fb923c",
	},
	"jazz": {
		"name": "Jazz",
		"role": "Özel Operasyon",
		"accent": "#38bdf8",
		"primary_col": Color("#f1f5f9"),
		"secondary_col": Color("#2563eb"),
		"glow_col": Color("#38bdf8"),
		"vehicle_type": "sports_car",
		"max_health": 105,
		"robot_speed": 12.2,
		"vehicle_speed": 23.0,
		"dash_speed": 31.0,
		"dash_cooldown": 0.92,
		"shoot_cooldown": 0.13,
		"bolt_damage": 21,
		"bolt_speed": 36.0,
		"bolt_style": "plasma",
		"bolt_piercing": false,
		"ram_damage": 28,
		"robot_tex": "res://assets/jazz_robot.svg",
		"vehicle_tex": "res://assets/jazz_car.svg",
		"vehicle_label": "YARIŞ ARABASI",
		"special_name": "Sonik Şok Bombası",
		"special_desc": "Dev ses dalgası ile düşmanları hasarlar ve yavaşlatır.",
		"special_kind": "sonic",
		"special_cd": 3.8,
		"special_damage": 62,
		"special_radius": 7.8,
		"special_color": "#a78bfa",
	},
	"ratchet": {
		"name": "Ratchet",
		"role": "Savaş Doktoru",
		"accent": "#4ade80",
		"primary_col": Color("#f8fafc"),
		"secondary_col": Color("#84cc16"),
		"glow_col": Color("#4ade80"),
		"vehicle_type": "van",
		"max_health": 130,
		"robot_speed": 10.4,
		"vehicle_speed": 19.2,
		"dash_speed": 26.5,
		"dash_cooldown": 1.15,
		"shoot_cooldown": 0.21,
		"bolt_damage": 31,
		"bolt_speed": 33.0,
		"bolt_style": "plasma",
		"bolt_piercing": false,
		"ram_damage": 36,
		"robot_tex": "res://assets/ratchet_robot.svg",
		"vehicle_tex": "res://assets/ratchet_van.svg",
		"vehicle_label": "KURTARMA ARACI",
		"special_name": "Nano-Tamir & EMP Bombası",
		"special_desc": "Düşmanlara EMP hasarı verir, takım arkadaşlarını iyileştirir!",
		"special_kind": "nano_heal",
		"special_cd": 5.0,
		"special_damage": 55,
		"special_radius": 7.0,
		"special_color": "#4ade80",
	},
}

const BOSS_ORDER := ["barricade", "starscream", "soundwave", "shockwave", "megatron"]

const BOSSES := {
	"barricade": {
		"name": "BARRICADE",
		"short_name": "Barricade",
		"color": "#3b82f6",
		"primary_col": Color("#0f172a"),
		"secondary_col": Color("#f8fafc"),
		"glow_col": Color("#ef4444"),
		"alt_type": "police_car",
		"alt_label": "POLİS ARACI",
		"base_hp": 460,
		"speed": 6.4,
		"contact_damage": 22,
		"score": 600,
		"xp": 65,
	},
	"starscream": {
		"name": "STARSCREAM",
		"short_name": "Starscream",
		"color": "#ef4444",
		"primary_col": Color("#cbd5e1"),
		"secondary_col": Color("#dc2626"),
		"glow_col": Color("#f97316"),
		"alt_type": "jet",
		"alt_label": "SAVAŞ JETİ",
		"base_hp": 620,
		"speed": 7.0,
		"contact_damage": 24,
		"score": 800,
		"xp": 85,
	},
	"soundwave": {
		"name": "SOUNDWAVE",
		"short_name": "Soundwave",
		"color": "#38bdf8",
		"primary_col": Color("#1d4ed8"),
		"secondary_col": Color("#facc15"),
		"glow_col": Color("#38bdf8"),
		"alt_type": "recon_drone",
		"alt_label": "SONİK İHA",
		"base_hp": 780,
		"speed": 5.8,
		"contact_damage": 25,
		"score": 1000,
		"xp": 105,
	},
	"shockwave": {
		"name": "SHOCKWAVE",
		"short_name": "Shockwave",
		"color": "#e879f9",
		"primary_col": Color("#6b21a8"),
		"secondary_col": Color("#3b0764"),
		"glow_col": Color("#e879f9"),
		"alt_type": "laser_tank",
		"alt_label": "LAZER TANK",
		"base_hp": 960,
		"speed": 5.5,
		"contact_damage": 28,
		"score": 1250,
		"xp": 130,
	},
	"megatron": {
		"name": "MEGATRON",
		"short_name": "Megatron",
		"color": "#c084fc",
		"primary_col": Color("#475569"),
		"secondary_col": Color("#581c87"),
		"glow_col": Color("#ff2a55"),
		"alt_type": "fusion_tank",
		"alt_label": "FÜZYON TANK",
		"base_hp": 1250,
		"speed": 5.9,
		"contact_damage": 32,
		"score": 1800,
		"xp": 180,
	},
}

# Transformers: Galactic Trials inspired 3D Cybertronian biomes
const MAP_THEMES := [
	{
		"id": "galactic_circuit",
		"name": "Galactic Trials Pisti",
		"sky_top": Color("#070b1a"),
		"sky_horizon": Color("#132a4a"),
		"ground": Color("#161d2e"),
		"road": Color("#0b101d"),
		"neon": Color("#3cf2ff"),
		"accent": Color("#facc15"),
		"obstacle": Color("#26334d"),
	},
	{
		"id": "volcanic",
		"name": "Energon Dökümhanesi",
		"sky_top": Color("#1a0808"),
		"sky_horizon": Color("#4a180d"),
		"ground": Color("#2b1512"),
		"road": Color("#171110"),
		"neon": Color("#f97316"),
		"accent": Color("#facc15"),
		"obstacle": Color("#442823"),
	},
	{
		"id": "desert",
		"name": "Çöl Kanyon Otoyolu",
		"sky_top": Color("#2b4870"),
		"sky_horizon": Color("#d99a5b"),
		"ground": Color("#b87c45"),
		"road": Color("#2e3340"),
		"neon": Color("#facc15"),
		"accent": Color("#3cf2ff"),
		"obstacle": Color("#7c4a26"),
	},
	{
		"id": "arctic",
		"name": "Kutup Krio-Üssü",
		"sky_top": Color("#0c2442"),
		"sky_horizon": Color("#7dd3fc"),
		"ground": Color("#93c5fd"),
		"road": Color("#1e293b"),
		"neon": Color("#38bdf8"),
		"accent": Color("#e0f2fe"),
		"obstacle": Color("#475569"),
	},
	{
		"id": "citadel",
		"name": "Karanlık Energon Kalesi",
		"sky_top": Color("#0e051c"),
		"sky_horizon": Color("#3b0764"),
		"ground": Color("#1e0f33"),
		"road": Color("#10071c"),
		"neon": Color("#c084fc"),
		"accent": Color("#ff2a55"),
		"obstacle": Color("#3b1d5e"),
	},
]


static func get_char(char_id: String) -> Dictionary:
	return CHARACTERS.get(char_id, CHARACTERS["bumblebee"])


static func get_boss(boss_id: String) -> Dictionary:
	return BOSSES.get(boss_id, BOSSES["megatron"])


static func get_map_theme(wave_num: int) -> Dictionary:
	var idx := maxi(0, wave_num - 1) % MAP_THEMES.size()
	return MAP_THEMES[idx]


static func get_boss_for_wave(wave_num: int) -> Dictionary:
	if wave_num < 2 or wave_num % 2 != 0:
		return {}
	var boss_step := int(wave_num / 2) - 1
	if boss_step < BOSS_ORDER.size():
		var bid: String = BOSS_ORDER[boss_step]
		return {"boss_id": bid, "tier": 1, "step": boss_step}
	var extra_tier := boss_step - BOSS_ORDER.size() + 2
	return {"boss_id": "megatron", "tier": extra_tier, "step": boss_step}


static func get_megatron_tier_name(tier: int) -> String:
	match tier:
		1: return "MEGATRON"
		2: return "MEGATRON MK.II"
		3: return "GALVATRON"
		4: return "OMEGA MEGATRON"
		_: return "YÜCE MEGATRON MK.%d" % tier


static func xp_to_level(xp: int) -> int:
	return 1 + int(maxi(0, xp) / 100)


static func xp_progress_in_level(xp: int) -> float:
	return float(maxi(0, xp) % 100) / 100.0
