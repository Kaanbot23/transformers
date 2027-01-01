class_name GameData
extends RefCounted

const CHARACTER_ORDER := ["bumblebee", "optimus", "ironhide", "jazz", "ratchet"]

const CHARACTERS := {
	"bumblebee": {
		"name": "Bumblebee",
		"role": "Hızlı Keşifçi",
		"accent": "#facc15",
		"max_health": 100,
		"robot_speed": 325.0,
		"vehicle_speed": 560.0,
		"dash_speed": 810.0,
		"dash_cooldown": 1.0,
		"shoot_cooldown": 0.15,
		"bolt_damage": 24,
		"bolt_speed": 770.0,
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
		"special_radius": 145.0,
		"special_color": "#facc15",
	},
	"optimus": {
		"name": "Optimus Prime",
		"role": "Autobot Lideri",
		"accent": "#3b82f6",
		"max_health": 160,
		"robot_speed": 250.0,
		"vehicle_speed": 450.0,
		"dash_speed": 670.0,
		"dash_cooldown": 1.35,
		"shoot_cooldown": 0.34,
		"bolt_damage": 54,
		"bolt_speed": 690.0,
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
		"special_radius": 175.0,
		"special_color": "#38bdf8",
	},
	"ironhide": {
		"name": "Ironhide",
		"role": "Ağır Silah Uzmanı",
		"accent": "#ef4444",
		"max_health": 175,
		"robot_speed": 235.0,
		"vehicle_speed": 445.0,
		"dash_speed": 630.0,
		"dash_cooldown": 1.45,
		"shoot_cooldown": 0.28,
		"bolt_damage": 42,
		"bolt_speed": 720.0,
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
		"special_radius": 115.0,
		"special_color": "#fb923c",
	},
	"jazz": {
		"name": "Jazz",
		"role": "Özel Operasyon",
		"accent": "#38bdf8",
		"max_health": 105,
		"robot_speed": 345.0,
		"vehicle_speed": 590.0,
		"dash_speed": 850.0,
		"dash_cooldown": 0.92,
		"shoot_cooldown": 0.13,
		"bolt_damage": 21,
		"bolt_speed": 810.0,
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
		"special_radius": 205.0,
		"special_color": "#a78bfa",
	},
	"ratchet": {
		"name": "Ratchet",
		"role": "Savaş Doktoru",
		"accent": "#4ade80",
		"max_health": 130,
		"robot_speed": 285.0,
		"vehicle_speed": 500.0,
		"dash_speed": 730.0,
		"dash_cooldown": 1.15,
		"shoot_cooldown": 0.21,
		"bolt_damage": 31,
		"bolt_speed": 760.0,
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
		"special_radius": 185.0,
		"special_color": "#4ade80",
	},
}

# Decepticon Boss Progression Order leading up to Megatron (and Megatron's stronger forms after!)
const BOSS_ORDER := ["barricade", "starscream", "soundwave", "shockwave", "megatron"]

const BOSSES := {
	"barricade": {
		"name": "BARRICADE",
		"short_name": "Barricade",
		"title": "Decepticon Avcı Polisi",
		"color": "#3b82f6",
		"robot_tex": "res://assets/barricade_boss.svg",
		"alt_tex": "res://assets/barricade_car.svg",
		"alt_label": "POLİS ARACI",
		"base_hp": 460,
		"speed": 148.0,
		"contact_damage": 22,
		"score": 600,
		"xp": 65,
	},
	"starscream": {
		"name": "STARSCREAM",
		"short_name": "Starscream",
		"title": "Hava Komutanı",
		"color": "#ef4444",
		"robot_tex": "res://assets/starscream_boss.svg",
		"alt_tex": "res://assets/starscream_jet.svg",
		"alt_label": "SAVAŞ JETİ",
		"base_hp": 620,
		"speed": 162.0,
		"contact_damage": 24,
		"score": 800,
		"xp": 85,
	},
	"soundwave": {
		"name": "SOUNDWAVE",
		"short_name": "Soundwave",
		"title": "İstihbarat Şefi",
		"color": "#38bdf8",
		"robot_tex": "res://assets/soundwave_boss.svg",
		"alt_tex": "res://assets/soundwave_alt.svg",
		"alt_label": "SONİK İHA",
		"base_hp": 780,
		"speed": 135.0,
		"contact_damage": 25,
		"score": 1000,
		"xp": 105,
	},
	"shockwave": {
		"name": "SHOCKWAVE",
		"short_name": "Shockwave",
		"title": "Cybertron Bilim Lordu",
		"color": "#e879f9",
		"robot_tex": "res://assets/shockwave_boss.svg",
		"alt_tex": "res://assets/shockwave_tank.svg",
		"alt_label": "LAZER TANK",
		"base_hp": 960,
		"speed": 128.0,
		"contact_damage": 28,
		"score": 1250,
		"xp": 130,
	},
	"megatron": {
		"name": "MEGATRON",
		"short_name": "Megatron",
		"title": "Decepticon İmparatoru",
		"color": "#c084fc",
		"robot_tex": "res://assets/megatron_boss.svg",
		"alt_tex": "res://assets/megatron_tank.svg",
		"alt_label": "FÜZYON TANK",
		"base_hp": 1250,
		"speed": 136.0,
		"contact_damage": 32,
		"score": 1800,
		"xp": 180,
	},
}

const MAP_THEMES := [
	{
		"id": "desert",
		"name": "Çöl Otoyolu",
		"outer": Color("#8a4f2d"),
		"ground": Color("#d99a5b"),
		"band": Color(0.95, 0.76, 0.48, 0.25),
		"road_edge": Color("#c27e43"),
		"road": Color("#363b47"),
		"lane": Color("#3d4352"),
		"stripe": Color("#facc15"),
		"accent": Color("#3cf2ff"),
		"mote": Color(1.0, 0.92, 0.72, 1.0),
	},
	{
		"id": "cybertron",
		"name": "Cybertron Harabeleri",
		"outer": Color("#0f172a"),
		"ground": Color("#1e293b"),
		"band": Color(0.22, 0.74, 0.97, 0.14),
		"road_edge": Color("#0ea5e9"),
		"road": Color("#0f172a"),
		"lane": Color("#172554"),
		"stripe": Color("#38bdf8"),
		"accent": Color("#3cf2ff"),
		"mote": Color(0.38, 0.92, 1.0, 1.0),
	},
	{
		"id": "volcanic",
		"name": "Energon Dökümhanesi",
		"outer": Color("#2a0e0e"),
		"ground": Color("#3b1d1a"),
		"band": Color(0.98, 0.45, 0.09, 0.22),
		"road_edge": Color("#ea580c"),
		"road": Color("#1c1917"),
		"lane": Color("#292524"),
		"stripe": Color("#fb923c"),
		"accent": Color("#f97316"),
		"mote": Color(1.0, 0.58, 0.22, 1.0),
	},
	{
		"id": "arctic",
		"name": "Kutup Karakolu",
		"outer": Color("#1e3a5f"),
		"ground": Color("#bfdbfe"),
		"band": Color(0.93, 0.97, 1.0, 0.45),
		"road_edge": Color("#60a5fa"),
		"road": Color("#334155"),
		"lane": Color("#475569"),
		"stripe": Color("#38bdf8"),
		"accent": Color("#0284c7"),
		"mote": Color(0.95, 0.98, 1.0, 1.0),
	},
	{
		"id": "citadel",
		"name": "Karanlık Energon Kalesi",
		"outer": Color("#170a26"),
		"ground": Color("#27143d"),
		"band": Color(0.75, 0.52, 0.99, 0.16),
		"road_edge": Color("#9333ea"),
		"road": Color("#140d21"),
		"lane": Color("#1e1333"),
		"stripe": Color("#c084fc"),
		"accent": Color("#e879f9"),
		"mote": Color(0.84, 0.55, 1.0, 1.0),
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
	# Boss appears every 2nd wave: Wave 2=Barricade, 4=Starscream, 6=Soundwave, 8=Shockwave, 10=Megatron,
	# Wave 12+=Megatron stronger forms (Mk.II, Galvatron, Omega Megatron...)
	if wave_num < 2 or wave_num % 2 != 0:
		return {}
	var boss_step := int(wave_num / 2) - 1 # 0, 1, 2, 3, 4, 5, 6...
	if boss_step < BOSS_ORDER.size():
		var bid: String = BOSS_ORDER[boss_step]
		return {"boss_id": bid, "tier": 1, "step": boss_step}
	var extra_tier := boss_step - BOSS_ORDER.size() + 2 # 2, 3, 4...
	return {"boss_id": "megatron", "tier": extra_tier, "step": boss_step}


static func get_megatron_tier_name(tier: int) -> String:
	match tier:
		1: return "MEGATRON"
		2: return "MEGATRON MK.II (GÜÇLENDİRİLMİŞ)"
		3: return "GALVATRON (KARANLIK ENERGON)"
		4: return "OMEGA MEGATRON"
		_: return "YÜCE MEGATRON MK.%d" % tier


static func xp_to_level(xp: int) -> int:
	return 1 + int(maxi(0, xp) / 100)


static func xp_progress_in_level(xp: int) -> float:
	return float(maxi(0, xp) % 100) / 100.0
