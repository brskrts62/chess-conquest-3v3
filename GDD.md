# Chess Conquest 3v3 — Oyun Tasarım Dokümanı (GDD)

> **Proje Adı:** Chess Conquest 3v3  
> **Yerelleştirilmiş Başlıklar (`data/localization.csv`):** *Şah ve Bil* (TR) / *Chess & Conquer* (EN) / *Шах и Знание* (RU)  
> **Motor ve Sürüm:** Godot 4.7 (GDScript, `mobile` renderer)  
> **Tür:** 3v3 Çevrimiçi, Satranç Temalı Bilgi-Strateji Oyunu  
> **Hedef Maç Süresi:** 15–18 dakika  

---

## 1. Oyun Kimliği ve Mimari İlke

**Chess Conquest 3v3**, klasik satranç taş hareketlerini ve bölge kontrolü stratejisini gerçek zamanlı çok oyunculu bilgi yarışması ve satranç bulmacalarıyla birleştiren 3v3 takım tabanlı bir rekabetçi strateji oyunudur. İki takım (**Alfa** ve **Bravo**), **8x10** dikey satranç tahtası üzerinde kareleri fethederek ikmal hatlarını korur, özel güç karelerini ele geçirir ve rakibin 5 canlı **Şah Karesini (Ana Üs)** yıkmaya çalışır.

### Çalışma ve Kodlama Kuralı
- Tüm oyun kuralları, tahta durumu, taş hareket doğrulaması, hasar/sur hesaplamaları, ikmal hattı grafiği ve tur zamanlayıcıları **yalnızca saf `.gd` (GDScript) sınıflarında** (`scripts/core/`, `scripts/localization/`, `scripts/network/`) yazılır.
- `.tscn` sahne dosyaları yalnızca görsel sunum ve sahne ağacı bağlantısı için ayrılır; kural geliştirme aşamalarında `.tscn` dosyalarına dokunulmaz ve tüm çekirdek mantık sahneden bağımsız (headless) test edilebilir tutulur.

---

## 2. Harita ve Tahta Mimarisi (8x10 — 80 Kare)

Tahta **8 sütun (`x: 0..7`, `a..h`) × 10 satır (`y: 0..9`, `1..10`)** olmak üzere toplam **80 kare**den oluşur.

### Takım Yerleşimi
- **Alfa Takımı (Alt Cephe):** Arka sırası `y = 0` satırıdır. İleri yönü `+y` (yukarı) doğrultusudur.
- **Bravo Takımı (Üst Cephe):** Arka sırası `y = 9` satırıdır. İleri yönü `-y` (aşağı) doğrultusudur.
- Her takımda **3 oyuncu** bulunur. Oyuncular maç başında 5 seçilebilir taş rolünden birini seçer ve takımın kendi yarı alanındaki başlangıç karelerinden oyuna başlar.

### Tahta Şeması (8x10)
```text
y=9  [ ][ ][ ][ ][K_B][ ][ ][ ]   <- Bravo Ana Üs (Şah: e10 / x=4, y=9) | Piyon Terfi Hattı (Alfa için)
y=8  [ ][ ][ ][ ][   ][ ][ ][ ]
y=7  [ ][ ][ ][ ][   ][ ][ ][ ]
y=6  [ ][ ][ ][ ][   ][ ][ ][ ]
y=5  [ ][ ][★][ ][ ★ ][ ][★][ ]   <- Orta Hat & 3 Özel Güç Karesi (★)
y=4  [ ][ ][ ][ ][   ][ ][ ][ ]   <- Orta Hat (y=4..5 sınır bölgesi)
y=3  [ ][ ][ ][ ][   ][ ][ ][ ]
y=2  [ ][ ][ ][ ][   ][ ][ ][ ]
y=1  [ ][ ][ ][ ][   ][ ][ ][ ]
y=0  [ ][ ][ ][ ][K_A][ ][ ][ ]   <- Alfa Ana Üs (Şah: e1 / x=4, y=0) | Piyon Terfi Hattı (Bravo için)
      a  b  c  d   e   f  g  h
     x=0 1  2  3   4   5  6  7
```

### Ana Üs (Şah Karesi) Kuralları
- **Konum ve Can:** Her takımın arka sırasının ortasında (`x = 4, y = 0` Alfa; `x = 4, y = 9` Bravo) **5 HP**'ye sahip **Şah Karesi** bulunur.
- **Son Can — 6 Oyunculu (3v3) Ortak Final Sorusu:** Şah karesi **1 HP**'ye düştüğünde (veya 1 HP iken başarılı bir saldırı aldığında) maç doğrudan bitmez; **6 oyuncunun tamamının katıldığı 3v3 Ortak Final Sorusu** tetiklenir.
  - Saldıran takım (daha yüksek doğruluk / daha hızlı ortak yanıt skoru ile) kazanırsa Şah düşer ve maç biter.
  - Savunan takım kazanırsa Şah `1 HP` ile hayatta kalır, saldırgan taş başlangıç karesine geri itilir ve Şah karesine kısa süreli koruma uygulanır.
- **Kale ile Rok (Takım Başına Maçta 1 Kez):**
  - Takımda en az bir **Kale** rolü varsa ve Şah henüz Rok kullanmadıysa, Kale ile Şah arasında kalan kareler takım kontrolündeyken (veya engelsizken) **maçta 1 kez** Rok yapılabilir.
  - Rok yapıldığında Şah, Kale yönünde **2 kare** güvenli konuma kayar (`x = 4 → x = 6` veya `x = 2`), Kale ise Şah'ın üzerinden atlayarak bitişiğine geçer (`x = 5` veya `x = 3`) ve Şah karesine anında **+1 geçici sur** eklenir.

### Kare Tipleri
| Kare Tipi | Dağılım / Konum | Açılan Soru / Bulmaca Türü | Stratejik Rol |
| :--- | :--- | :--- | :--- |
| **Beyaz Kare** | Damalı düzende 40 kare (`(x + y) % 2 == 1`) | **Çoktan Seçmeli (4 şık)** ve **Görsel Sorular** (harita, bayrak, satranç pozisyonu, sembol) | Hızlı ilerleme ve alan genişletme |
| **Siyah Kare** | Damalı düzende 40 kare (`(x + y) % 2 == 0`) | **Sayısal Tahmin** (yakınlık bazlı) ve **1 Hamlede Mat** bulmacaları | Taktik kırılma, yüksek beceri ödülü |
| **Özel Güç Karesi (`★`)** | Orta bölgede **3 kare** (örn. `c6`, `e6`, `g6` veya `y=4..5` hattında simetrik 3 nokta) | Kontrol edildiğinde takım geneli pasif/aktif güçlendirme | Harita ortası kontrolü için ana çekişme noktası |

#### 3 Özel Güç Karesinin (`★`) Etkileri
1. **Sol Güç Karesi (★-1 — İkmal Feneri):** Kontrol eden takımın tüm kareleri ana üsse uzak olsa bile ikmal bağlantısı kopmaz (tek karelik köprü etkisi).
2. **Merkez Güç Karesi (★-2 — Savaş Sancağı):** Kontrol eden takımın tüm saldırıları mevcut turda ve sonraki turda **+1 ek hasar** vurur (veya soru süresine **+2 sn** bonus sağlar).
3. **Sağ Güç Karesi (★-3 — Taktik Kalkan):** Kontrol eden takımın Şah karesi ve bitişik savunma kareleri gelen ilk saldırıdan **-1 hasar** alır (minimum 1).

### İkmal Hattı (Supply Line) Mekaniği
- Bir kare veya taşın tam verimli kalabilmesi için takımın **Ana Üssü (Şah)** ile ortogonal/çapraz komşu dost kareler üzerinden kesintisiz bağlantısı bulunmalıdır.
- İkmal hattı kesilen bir taş veya kare bölgesi **İzole** durumuna düşer: İzole bölgedeki surlar onarılamaz ve taşlar bir sonraki turda yalnızca kendi etrafındaki 1 kareye saldırabilir (At hariç; At engel atlayabilir).

---

## 3. Seçilebilir 5 Taş Rolü ve Sayısal Değerler

Her oyuncu maç başında aşağıdaki **5 rolden** birini seçer. Takım kompozisyonu stratejiye göre serbestçe (ör. At + Kale + Vezir veya 2 At + Fil) kurulabilir.

| Taş | Hareket Kuralı | Menzil | Normal Hasar | Sur / Şah Hasarı | Ele Geçirilen Kare HP | Özel Yetenek | Yetenek Limiti / Bekleme |
| :--- | :--- | :--- | :---: | :---: | :---: | :--- | :--- |
| **At (Knight)** | L hamlesi (`2+1`), aradaki dost/düşman ve engel karelerinden atlar | Sabit L | 1 | 1 | 1 | **İkmal Kesme:** Düşman ikmal zincirindeki bir kareyi doğrudan vurup arkadaki kareleri izole eder | Her L hamlesinde pasif |
| **Kale (Rook)** | Yatay ve dikey düz hat | 1–4 kare (engelsiz) | 1 | 1 | **2 (`1 + 1 Sur`)** | **Sur İnşası & Rok:** Ele geçirdiği her kareye `+1` sur canı ekler; Şah ile Rok yapabilir | Sur pasif; **Rok maçta 1 kez** |
| **Fil (Bishop)** | Çapraz hat + 1 kare ortogonal (düz) adım (renk değişimi) | 1–4 çapraz / 1 düz (engelsiz) | 1 | 1 | 1 | **Şık Eleme Desteği:** Bir takım arkadaşı çoktan seçmeli soru çözerken 1 yanlış şıkkı eler | **2 tur** bekleme süresi |
| **Vezir (Queen)** | Yatay, dikey ve çapraz | 1–3 kare (engelsiz) | 1 | **2 (Çift Hasar)** | 1 | **Kuşatma Kırıcı:** Surlara ve Şah karesine **2x hasar** uygular | Pasif (her saldırıda aktif) |
| **Piyon (Pawn)** | 1 kare ileri (`+y` / `-y`); 1 kare ileri-çapraz saldırı | 1 kare | 1 | 1 | 1 (arka sırada terfi) | **Terfi:** Rakip arka sırasına (`y=9` veya `y=0`) ulaştığında kalıcı olarak **Vezir**'e dönüşür | Başarılı terfide **maçta 1 kez** |

### Ek Sayısal Denge Kuralları
- **Varsayılan Kare Canı (HP):** Boş kare ele geçirildiğinde `1 HP` ile başlar (Kale ele geçirirse `2 HP`).
- **Ana Üs (Şah) Canı:** `5 HP`.
- **Düello Durumu:** Aynı turda iki rakip oyuncu aynı kareyi seçerse **Kare Düellosu** başlar; soruyu doğru bilen (ikisi de bilirse daha hızlı yanıtlayan) kareyi kazanır, kaybeden bir önceki karesinde kalır.
- **Yanlış Cevap Cezası:** Saldırı başarısız olur, taş eski konumuna döner; karşı kare hasar almaz.

---

## 4. Tur Akışı ve 15–18 Dakika Süre Dengesi

Oyun eşzamanlı (simultaneous) tur tabanlıdır; tüm oyuncular aynı anda karar verir ve soruları çözer.

1. **Faz A — Kare Seçimi (7 saniye):**
   - Oyuncular taşlarının kurallarına göre hedef kareyi seçer.
   - Süre dolduğunda seçim yapmayan oyuncuya otomatik olarak güvenli komşu kare veya "Savun/Bekle" komutu atanır.
2. **Faz B — Soru / Bulmaca Çözümü (15 saniye):**
   - Seçilen karenin rengine göre Beyaz (çoktan seçmeli/görsel) veya Siyah (sayısal tahmin/1 hamlede mat) soru açılır.
   - Fil rolündeki takım arkadaşı varsa bu fazın ilk 5 saniyesinde **Şık Eleme Desteği** gönderebilir.
3. **Faz C — Çözümleme ve Tahta Güncellemesi (~3 saniye):**
   - Sunucu cevapları doğrular, düelloları çözer, hasar/sur/ikmal hattı güncellemelerini hesaplar ve tahtayı senkronize eder.

### Maç Süresi Matematiği
- **1 Tur Toplam Süresi:** `7 sn (Seçim) + 15 sn (Soru) + 3 sn (Çözümleme) = 25 saniye`.
- **Hedef Maç Süresi (15–18 dakika = 900–1080 saniye):**
  - `900 / 25 ≈ 36 tur`
  - `1080 / 25 ≈ 43 tur`
- **Uzama Önleyici (Ani Ölüm / Hızlandırma):** Eğer **40. tur** sonunda hiçbir Şah düşmemişse, tüm saldırılar `+1` ek hasar kazanır ve sur onarımları devre dışı kalır; böylece maç kesin olarak 18 dakika bandında sonuçlanır.

---

## 5. Soru Sistemi ve Anti-Cheat

- **Beyaz Kare Soruları:**
  - *Çoktan Seçmeli:* 4 seçenek (`A, B, C, D`), 15 saniye içinde sunucuya şık indeksi gönderilir.
  - *Görsel Soru:* Sıkıştırılmış görsel asset + 4 şıklı yanıt.
- **Siyah Kare Soruları:**
  - *Sayısal Tahmin:* Hedef sayıya mutlak/yüzdesel yakınlık ölçülür; tek başına çözülüyorsa belirlenen tolerans bandı içinde doğru sayılır, düelloda en yakın tahmin kazanır.
  - *1 Hamlede Mat (Mate-in-1):* Tahtadan bağımsız mini satranç pozisyonu (`FEN` dizesi) gösterilir; oyuncu doğru hamleyi (`başlangıç_kare -> hedef_kare`) seçer.
- **3v3 Ortak Final Sorusu:** Şah `1 HP` iken tetiklenir; 6 oyuncuya aynı soru/bulmaca gider, takımın toplam doğru sayısı ve ortalama yanıt süresi skoru belirler.
- **Sunucu Otoriterliği:** Doğru cevaplar istemciye önceden gönderilmez; istemci yalnızca soruyu ve seçenekleri alır, cevabı sunucu doğrular.

---

## 6. Üç Dilli Yerelleştirme Stratejisi (`tr`, `en`, `ru`)

Oyun **Türkçe (`tr`)**, **İngilizce (`en`)** ve **Rusça (`ru`)** dillerini tam olarak destekler.

### Teknik Altyapı
- **Merkezi Tablo:** Tüm sabit arayüz, taş, tahta, hata ve durum metinleri `data/localization.csv` dosyasında tutulur (`keys,tr,en,ru` sütun yapısı).
- **Godot `tr()` Sistemi:** `project.godot` içinde `res://data/localization.en.translation`, `res://data/localization.ru.translation` ve `res://data/localization.tr.translation` dosyaları tanımlıdır. Kod içinde tüm kullanıcıya dönük metinler `tr("KEY_NAME")` ile çekilir.
- **Autoload Yöneticisi (`scripts/localization/locale_manager.gd`):**
  - Açılışta önce `user://settings.cfg` içinde kayıtlı kullanıcı tercihini kontrol eder.
  - Kayıt yoksa `OS.get_locale()` ile cihaz dilini algılar ve `tr`, `en`, `ru` dışındaki tüm dillerde varsayılan olarak `en` (İngilizce) diline düşer (fallback).
  - Kullanıcı ayarlardan dil değiştirdiğinde `TranslationServer.set_locale()` çağrılır, tercih diske kaydedilir ve `locale_changed` sinyali ile açık UI bileşenleri anında güncellenir.

### Anahtar Adlandırma Standardı
- `GAME_*` — Oyun başlığı, modlar, maç sonu durumları (`GAME_TITLE`, `GAME_WIN_ALPHA`)
- `UI_*` — Butonlar, menüler, sekmeler (`UI_BTN_PLAY`, `UI_BTN_ATTACK`, `UI_BTN_DEFEND`)
- `PIECE_*` — Taş isimleri ve yetenek açıklamaları (`PIECE_KNIGHT_NAME`, `PIECE_ROOK_SKILL`)
- `BOARD_*` — Kare tipleri, ikmal hattı, Şah/Rok bildirimleri (`BOARD_SUPPLY_CUT`, `BOARD_CASTLE_READY`)
- `QUIZ_*` — Soru fazı uyarıları ve süre etiketleri (`QUIZ_FINAL_3V3_TITLE`)
- `ERR_*` — Ağ ve doğrulama hata mesajları (`ERR_CONNECTION_LOST`)

### Tipografi ve UI Tasarım Kuralları
- **Karakter Desteği:** Seçilecek fontlar hem Türkçe özel karakterleri (`ç, ğ, ı, İ, ö, ş, ü`) hem de Rusça Kiril alfabesini (`А–Я, а–я, Ё, ё`) eksiksiz içermelidir.
- **Metin Genişleme Payı:** Rusça ve Türkçe metinler İngilizceye kıyasla **%20–30 daha uzun** olabilir. Butonlar ve etiketler sabit piksel genişliği yerine esnek `Container` düzeni ve `autowrap_mode` ile tasarlanır.
- **Soru Havuzu Ayrımı:** Arayüz `data/localization.csv` üzerinden çevrilirken, bilgi yarışması soru bankası `tr`, `en`, `ru` dilleri için ayrı JSON/veri paketleri olarak yüklenir; böylece her dilde kültürel ve dilbilgisel olarak doğal sorular sunulur (1 hamlede mat bulmacaları ise dil bağımsız `FEN` formatını paylaşır).

---

## 7. Teknik Mimari ve Klasör Yapısı

```text
scripts/
├── core/            # Saf GDScript oyun kuralları (8x10 tahta, taşlar, ikmal, tur motoru, düello)
├── localization/    # LocaleManager autoload (tr/en/ru algılama, geçiş, kayıt)
├── network/         # 3v3 oda/lobi, RPC senkronizasyonu, sunucu otoriter doğrulama
└── ui/              # Sadece görsel bağlama ve kullanıcı girdi yönlendirmesi
```

---

## 8. 6 Fazlı Geliştirme Yol Haritası

### Faz 1: Temel Altyapı ve Yerelleştirme
- `GDD.md` ve teknik sözleşmelerin tamamlanması.
- `scripts/localization/locale_manager.gd` autoload betiğinin yazılması ve `data/localization.csv` anahtarlarının genişletilmesi.
- Başlangıç ayarları (`user://settings.cfg`) ve çekirdek sabitlerin (`GameConstants`) tanımlanması.

### Faz 2: 8x10 Tahta ve 5 Taş Kural Motoru (Saf `.gd`)
- `BoardState` (8x10 grid, beyaz/siyah kareler, 3 özel güç karesi, Şah kareleri, sur HP'leri).
- `PieceRules` ve 5 taş sınıfı/stratejisi (At L-hamlesi & ikmal kesme, Kale +1 sur & Rok, Fil çapraz & şık eleme, Vezir sura 2x hasar, Piyon terfisi).
- `SupplyLineCalculator` (BFS/DFS ile Şah bağlantısı ve izole kare tespiti).

### Faz 3: Tur Motoru, Soru ve Bulmaca Sistemi
- `TurnManager` (7 sn seçim + 15 sn soru + 3 sn çözümleme durum makinesi, 40. tur hızlandırma).
- `QuestionBank` veri modelleri: Çoktan seçmeli, görsel soru, sayısal tahmin ve `FEN` tabanlı 1 hamlede mat doğrulayıcısı.
- Düello çözümleyici ve son canda tetiklenen **3v3 Ortak Final Sorusu** akışı.

### Faz 4: 3v3 Online Ağ ve Eşleştirme
- Godot `MultiplayerAPI` / ENet veya WebSocket tabanlı sunucu-istemci mimarisi.
- 3v3 lobi, takım (Alfa/Bravo) ve taş rolü seçim senkronizasyonu.
- Sunucu otoriter tur kilidi, kopma/yeniden bağlanma yönetimi ve anti-cheat süre doğrulaması.

### Faz 5: Arayüz (UI), Görsel Efektler ve Çok Dilli Fontlar
- `.tscn` sahnelerinin saf `.gd` çekirdek sınıflarına bağlanması.
- Türkçe ve Kiril destekli font entegrasyonu, `LocaleManager.locale_changed` ile canlı dil değişimi.
- Tahta animasyonları, sur/Rok efektleri, 7 sn / 15 sn geri sayım göstergeleri ve 3v3 final ekranı.

### Faz 6: Dengeleme, Soru Bankası, QA ve Yayın
- 3 dilde (`tr`, `en`, `ru`) dengeli soru ve 1 hamlede mat havuzunun doldurulması.
- 15–18 dakikalık hedef maç süresi için simülasyon ve botlarla stres testleri.
- Mobil/masaüstü performans optimizasyonu (`mobile` renderer) ve sürüm paketleme.
