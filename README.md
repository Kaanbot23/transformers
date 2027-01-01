# Bumblebee & Optimus Co-op / PvP (Godot 4)

2 boyutlu, çok oyunculu (**2 kişilik Co-op + Boss** ve **1v1 Savaş Modu**) bir Transformers aksiyon oyunu!  
**Bumblebee** veya **Optimus Prime** seç, robot ↔ araç moduna dönüş (`E` / `T`), Energon topla ve **Megatron Komutanı**na veya arkadaşına karşı savaş!

---

## Özellikler

- **Karakter Seçimi & Araç Dönüşümü (`E` / `T`)**
  | Karakter | Can | Robot Silahı | Özel Yetenek | Araç Modu (`E`/`T`) |
  | --- | --- | --- | --- | --- |
  | **Bumblebee** | `100 HP` | Seri Plazma (`24` hasar, `0.15s`) | Çevik Dash (`Space`) | **Sarı Spor Araba** (`545` hız, `30` çarpma hasarı) |
  | **Optimus Prime** | `160 HP` | Ağır İyon Topu (`54` hasar, **2 düşmanı deler**) | Dash **Şok Dalgası** (`26` alan hasarı) | **Zırhlı Tır** (`435` hız, `52` çarpma hasarı) |
- **Oyun Modları**
  - **CO-OP + BOSS Modu**: İki oyuncu birlikte Decepticon dron dalgalarına karşı savaşır. **Her 3. dalgada** (3, 6, 9...) **Megatron Komutanı Boss** çıkar!
  - **1v1 Savaş Modu (PvP)**: Arkadaşınla doğrudan kapış! İlk **5 skora** ulaşan maçı kazanır.
- **Çok Oyunculu (ENet UDP) + Hesap Sistemi**
  - Ayarlanabilir **IP ve Port** (varsayılan `127.0.0.1:7777`).
  - Sunucu taraflı **Kayıt Ol / Giriş Yap** sistemi (`user://accounts.cfg`, tuzlanmış **SHA-256** şifre hashleme).
  - Tüm oyuncuların ateşleri, düşmanlar, boss ve toplanabilir eşyalar **tam senkronize** edilir.
  - **Otomatik Yeniden Doğuş & İzleyici Kamera**: Öldüğünde kamera otomatik olarak hayattaki takım arkadaşını/rakibi takip eder ve süre dolunca yeniden doğarsın!
- **Otomatik Güncelleme Sistemi (GitHub Releases)**
  - Oyun açılışında arka planda `Kaanbot23/transformers` deposunun son sürümünü (`releases/latest`) kontrol eder.
  - Yeni bir `.exe` sürümü yayınlandığında tek tıkla **İNDİR**, indirince kendini otomatik güncelleyip yeniden başlatır!
- **Kodla Üretilmiş Ses Efektleri & Efektler**: Harici ses dosyası gerekmez (lazer, iyon topu, dönüşüm, dash, çarpma, patlama, tamir, dalga ve oyun sonu sesleri).

---

## Kontroller

| Tuş | İşlev |
| --- | --- |
| `W / A / S / D` veya `Ok Tuşları` | Hareket |
| `Fare` | Nişan alma (Robot modunda) |
| `Sol Tık` / `F` / `J` | Ateş etme |
| `Space` / `Shift` | Dash (Atılma / Optimus Şok Dalgası) |
| `E` / `T` | Robot ↔ Araba / Tır Dönüşümü |
| `R` | Yeniden başlat (Host / Solo) |
| `Esc` | Duraklat (Solo) |

---

## 2 Kişilik Kurulum & Bağlantı

1. **Host (Sunucu Kuran)**:
   - Giriş ekranında oyun modunu (**CO-OP** veya **1v1 PvP**) ve karakterini seç.
   - Port olarak `7777` bırak, kullanıcı adı/şifre gir ve **`SUNUCU KUR (HOST)`** butonuna bas.
   - *Aynı bilgisayarda test:* `127.0.0.1` kullanabilirsin.
   - *Farklı bilgisayardan bağlantı:* Windows'ta `ipconfig` yazıp **IPv4** adresini arkadaşına ver (güvenlik duvarında `UDP 7777` izni verilmeli).
2. **Client (Katılan)**:
   - Host'un IP adresini (veya localhost için `127.0.0.1`) ve portu (`7777`) gir.
   - İlk kez giriyorsan **`KAYIT OL & BAĞLAN`**, hesabın varsa **`BAĞLAN (GİRİŞ)`** butonuna bas.

---

## Otomatik Güncelleme Nasıl Yayınlanır? (Drive'a Gerek Kalmadan!)

1. [scripts/auto_updater.gd](scripts/auto_updater.gd) içindeki `APP_VERSION` değerini artır (örnek: `"1.2.0"`).
2. Godot'da **Project → Export → Windows Desktop → Export Project...** ile tek dosya `.exe` al (`build/BumblebeeOptimusCoop.exe`).
3. GitHub'da **Releases → Draft a new release** oluştur:
   - Tag: **`v1.2.0`**
   - Alttaki dosya alanına ürettiğin **`.exe`** dosyasını sürükleyip bırak ve yayınla!
4. Oyunu açan herkeste otomatik olarak **`İNDİR (v1.2.0)`** butonu çıkacaktır.

---

## Proje Yapısı

- `main.gd` / `main.tscn` — Ana oyun yöneticisi, ENet çok oyunculu senkronizasyon, HUD, PvP, Boss & menüler
- `scripts/bumblebee.gd` — Bumblebee & Optimus Prime karakter sistemi, araç dönüşümü, çarpma ve yeniden doğuş
- `scripts/enemy.gd` — Scout, Rammer ve **Megatron Boss** yapay zekâsı
- `scripts/projectile.gd` — Plazma, delen İyon Topu ve PvP/senkronize mermi sistemi
- `scripts/pickup.gd` — Energon küpü ve Tamir/Enerji kutusu
- `scripts/arena_bg.gd` — Çöl otoyolu ve Autobot iniş pisti çizimi
- `scripts/auth_store.gd` — Hesap kayıt/giriş (SHA-256 + salt)
- `scripts/auto_updater.gd` — GitHub Releases otomatik güncelleme sistemi
- `scripts/sound_fx.gd` — Prosedürel ses efektleri
- `assets/` — Şeffaf vektörel SVG sprite'lar
- `export_presets.cfg` / `build_exe.bat` — Tek dosya Windows `.exe` dışa aktarma ayarları
