class_name AuthStore
extends RefCounted

const ACCOUNTS_PATH := "user://accounts.cfg"


static func _hash_password(password: String, salt: String) -> String:
	return (salt + ":" + password).sha256_text()


static func _default_profile(display_name: String) -> Dictionary:
	var char_xp := {}
	var char_levels := {}
	for cid in GameData.CHARACTER_ORDER:
		char_xp[cid] = 0
		char_levels[cid] = 1
	return {
		"display_name": display_name,
		"high_score": 0,
		"total_energon": 0,
		"total_kills": 0,
		"bosses_defeated": 0,
		"best_wave": 1,
		"pvp_wins": 0,
		"char_xp": char_xp,
		"char_levels": char_levels,
	}


static func _ensure_profile_fields(cfg: ConfigFile, key: String, fallback_name: String) -> Dictionary:
	var prof := _default_profile(str(cfg.get_value(key, "display_name", fallback_name)))
	prof["high_score"] = int(cfg.get_value(key, "high_score", 0))
	prof["total_energon"] = int(cfg.get_value(key, "total_energon", 0))
	prof["total_kills"] = int(cfg.get_value(key, "total_kills", 0))
	prof["bosses_defeated"] = int(cfg.get_value(key, "bosses_defeated", 0))
	prof["best_wave"] = int(cfg.get_value(key, "best_wave", 1))
	prof["pvp_wins"] = int(cfg.get_value(key, "pvp_wins", 0))

	var saved_xp = cfg.get_value(key, "char_xp", {})
	for cid in GameData.CHARACTER_ORDER:
		var xp := int(saved_xp.get(cid, 0)) if saved_xp is Dictionary else 0
		prof["char_xp"][cid] = xp
		prof["char_levels"][cid] = GameData.xp_to_level(xp)
	return prof


static func _write_profile(cfg: ConfigFile, key: String, prof: Dictionary) -> void:
	cfg.set_value(key, "display_name", str(prof["display_name"]))
	cfg.set_value(key, "high_score", int(prof["high_score"]))
	cfg.set_value(key, "total_energon", int(prof["total_energon"]))
	cfg.set_value(key, "total_kills", int(prof["total_kills"]))
	cfg.set_value(key, "bosses_defeated", int(prof["bosses_defeated"]))
	cfg.set_value(key, "best_wave", int(prof["best_wave"]))
	cfg.set_value(key, "pvp_wins", int(prof["pvp_wins"]))
	cfg.set_value(key, "char_xp", prof["char_xp"])


static func register(username: String, password: String) -> Dictionary:
	var uname := username.strip_edges()
	if uname.length() < 2 or uname.length() > 20:
		return {"ok": false, "msg": "Kullanıcı adı 2-20 karakter olmalı."}
	if password.length() < 3:
		return {"ok": false, "msg": "Şifre en az 3 karakter olmalı."}

	var cfg := ConfigFile.new()
	cfg.load(ACCOUNTS_PATH)
	var key := uname.to_lower()
	if cfg.has_section(key):
		return {"ok": false, "msg": "Bu kullanıcı adı zaten kayıtlı."}

	var salt := str(Time.get_unix_time_from_system()) + "_" + str(randi())
	var pw_hash := _hash_password(password, salt)
	cfg.set_value(key, "salt", salt)
	cfg.set_value(key, "password_hash", pw_hash)
	cfg.set_value(key, "created_at", Time.get_datetime_string_from_system())
	var prof := _default_profile(uname)
	_write_profile(cfg, key, prof)
	var err := cfg.save(ACCOUNTS_PATH)
	if err != OK:
		return {"ok": false, "msg": "Hesap dosyası kaydedilemedi."}
	return {"ok": true, "msg": "Hesap oluşturuldu!", "display_name": uname, "profile": prof}


static func login(username: String, password: String) -> Dictionary:
	var uname := username.strip_edges()
	if uname.is_empty() or password.is_empty():
		return {"ok": false, "msg": "Kullanıcı adı ve şifre girin."}

	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNTS_PATH) != OK:
		return {"ok": false, "msg": "Henüz kayıtlı hesap yok. Önce Kayıt Ol'a basın."}

	var key := uname.to_lower()
	if not cfg.has_section(key):
		return {"ok": false, "msg": "Hesap bulunamadı. Önce Kayıt Ol'a basın."}

	var salt := str(cfg.get_value(key, "salt", ""))
	var saved_hash := str(cfg.get_value(key, "password_hash", ""))
	if _hash_password(password, salt) != saved_hash:
		return {"ok": false, "msg": "Şifre hatalı!"}

	var prof := _ensure_profile_fields(cfg, key, uname)
	return {"ok": true, "msg": "Giriş başarılı!", "display_name": str(prof["display_name"]), "profile": prof}


static func get_or_create_local_profile(username: String) -> Dictionary:
	var uname := username.strip_edges()
	if uname.is_empty():
		uname = "Autobot"
	var cfg := ConfigFile.new()
	cfg.load(ACCOUNTS_PATH)
	var key := uname.to_lower()
	if cfg.has_section(key):
		return _ensure_profile_fields(cfg, key, uname)
	return _default_profile(uname)


static func get_profile(username: String) -> Dictionary:
	var uname := username.strip_edges()
	if uname.is_empty():
		return _default_profile("Autobot")
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNTS_PATH) != OK:
		return _default_profile(uname)
	var key := uname.to_lower()
	if not cfg.has_section(key):
		return _default_profile(uname)
	return _ensure_profile_fields(cfg, key, uname)


static func get_high_score(username: String) -> int:
	return int(get_profile(username).get("high_score", 0))


static func update_high_score(username: String, score: int) -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ACCOUNTS_PATH) != OK:
		return
	var key := username.strip_edges().to_lower()
	if not cfg.has_section(key):
		return
	var prev := int(cfg.get_value(key, "high_score", 0))
	if score > prev:
		cfg.set_value(key, "high_score", score)
		cfg.save(ACCOUNTS_PATH)


static func record_progress(username: String, char_id: String, add_xp: int = 0, add_energon: int = 0, add_kills: int = 0, add_bosses: int = 0, wave_reached: int = 0, add_pvp_win: int = 0, score_val: int = 0) -> Dictionary:
	var uname := username.strip_edges()
	if uname.is_empty():
		return {}
	var cfg := ConfigFile.new()
	cfg.load(ACCOUNTS_PATH)
	var key := uname.to_lower()
	if not cfg.has_section(key):
		# Auto-create lightweight local profile for Solo play if not registered yet
		cfg.set_value(key, "salt", "local")
		cfg.set_value(key, "password_hash", "")
		cfg.set_value(key, "created_at", Time.get_datetime_string_from_system())
	var prof := _ensure_profile_fields(cfg, key, uname)

	var old_level := int(prof["char_levels"].get(char_id, 1))
	if GameData.CHARACTERS.has(char_id) and add_xp > 0:
		var new_xp := int(prof["char_xp"].get(char_id, 0)) + add_xp
		prof["char_xp"][char_id] = new_xp
		prof["char_levels"][char_id] = GameData.xp_to_level(new_xp)
	var new_level := int(prof["char_levels"].get(char_id, 1))

	prof["total_energon"] = int(prof["total_energon"]) + maxi(0, add_energon)
	prof["total_kills"] = int(prof["total_kills"]) + maxi(0, add_kills)
	prof["bosses_defeated"] = int(prof["bosses_defeated"]) + maxi(0, add_bosses)
	prof["best_wave"] = maxi(int(prof["best_wave"]), wave_reached)
	prof["pvp_wins"] = int(prof["pvp_wins"]) + maxi(0, add_pvp_win)
	prof["high_score"] = maxi(int(prof["high_score"]), score_val)

	_write_profile(cfg, key, prof)
	cfg.save(ACCOUNTS_PATH)
	return {"profile": prof, "leveled_up": new_level > old_level, "new_level": new_level}
