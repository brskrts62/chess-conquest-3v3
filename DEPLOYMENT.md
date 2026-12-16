# Chess Conquest 3v3 — Web (HTML5) Yayın ve Test Rehberi

Bu rehber, projenin Godot 4.7 ile tek iş parçacıklı Web (HTML5) çıktısı olarak derlenmesi, yerel ağda test edilmesi ve headless WebSocket sunucusuyla çalıştırılması adımlarını özetler.

---

## 1. Godot Export Şablonlarının Yüklenmesi

Web dışa aktarımı için Godot 4.7.x export şablonlarının kurulu olması gerekir:

1. Godot Editöründe **Editor → Manage Export Templates...** menüsünü açın.
2. **Download and Install** seçeneği ile mevcut Godot sürümüne (`4.7.2.stable`) uygun şablonları indirin.
3. Alternatif olarak resmi `.tpz` şablon paketini **Install from File** üzerinden yükleyebilirsiniz.

---

## 2. Web (HTML5) Build Alma (`build/web/`)

`export_presets.cfg` içinde hazır **Web** profili tek iş parçacıklı (`variant/thread_support=false`) ve COOP/COEP başlığı gerektirmeyen (`ensure_cross_origin_isolation_headers=false`) biçimde yapılandırılmıştır. Böylece çıktılar GitHub Pages ve itch.io gibi statik barındırma platformlarında ek sunucu başlığı olmadan çalışır.

### CLI ile Derleme
```bash
mkdir -p build/web
godot --headless --path . --export-release "Web" build/web/index.html
```

### Editör ile Derleme
1. **Project → Export...** menüsünü açın.
2. **Web** profilini seçin (`build/web/index.html`).
3. **Export Project...** düğmesine tıklayıp dışa aktarımı tamamlayın.

---

## 3. Yerel HTTP Sunucusuyla Bilgisayarda ve Telefonda Test

WebGL2 / WASM çıktısı `file://` protokolü üzerinden çalışmaz; basit bir HTTP sunucusuyla sunulmalıdır:

```bash
python3 -m http.server 8000 --directory build/web
```

- **Bilgisayarda test:** Tarayıcıdan `http://127.0.0.1:8000` adresini açın.
- **Aynı Wi-Fi ağındaki telefonda test:**
  1. Bilgisayarınızın yerel IP adresini öğrenin (`ip a` veya `hostname -I`).
  2. Telefon tarayıcısından `http://<LAN_IP>:8000` adresine girin.
  3. Tarayıcı ses politikası gereği ses efektleri ilk dokunma/tıklama sonrasında otomatik olarak etkinleşir.

---

## 4. Headless WebSocket Sunucusunu Çalıştırma

Web istemcileri tarayıcı kısıtlamaları nedeniyle yalnızca **İnternet (WebSocket)** üzerinden **Odaya Katıl (Join)** akışını kullanır. Oda kurmak için projeyi headless sunucu modunda başlatın:

```bash
godot --headless --path . -- --server --port=8765 --room=TEST --locale=tr
```

### Faydalı Sunucu Parametreleri
- `--port=8765`: WebSocket dinleme portu (varsayılan `8765`).
- `--room=TEST`: 4 karakterli sabit oda kodu (belirtilmezse rastgele üretilir).
- `--locale=tr`: Sunucu soru havuzu dili (`tr`, `en`, `ru`).
- `--auto-start=2`: Belirtilen sayıda gerçek oyuncu bağlandığında maçı otomatik başlatır.

### Üretim Ortamı (`wss://`) Notu
Oyun **HTTPS** üzerinden yayınlandığında (GitHub Pages, itch.io vb.), tarayıcılar güvensiz `ws://` bağlantılarını engeller. Bu durumda WebSocket sunucunuzun önüne Nginx veya Caddy ile TLS reverse proxy koyarak `wss://alanadiniz.com` üzerinden yayınlayın; istemci HTTPS sayfasından açıldığında `wss://` ön ekini varsayılan olarak kullanır.
