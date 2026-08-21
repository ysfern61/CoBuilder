<div align="center">

# 📄 CoBuilder — Belge Üretim Asistanı

**Doğal dilde yaz, saniyeler içinde profesyonel bir belge al.**

Yapay zeka destekli, kural tabanlı, çoklu format (PDF · Word · Excel) belge üretim sistemi.

[Hızlı Başlangıç](#-hızlı-başlangıç-test-etmek-isteyenler-için) · [Mimari](#️-mimari) · [Kurulum](#-detaylı-kurulum) · [API](#-api-uç-noktaları)

</div>

---

## 🎯 Ne İşe Yarar?

> *"Şirketim için bir e-fatura oluştur, alıcı: ABC Ltd, tutar: 5000 TL"*

Bu tarz bir cümle yazman yeterli. CoBuilder;
1. İsteğinden **belge tipini** tanır (e-fatura, sözleşme, teklif, akademik makale, eğitim dokümantasyonu, maaş tablosu),
2. Belge tipine özel **kural setine** (biçim, zorunlu alanlar, hesaplama mantığı) uygun içerik üretir,
3. Bunu gerçek bir **PDF, Word veya Excel** dosyasına dönüştürüp sana teslim eder.

---

## ⚡ Hızlı Başlangıç (Test Etmek İsteyenler İçin)

Sadece backend'i denemek istiyorsan (mobil uygulama olmadan), 5 dakikada ayağa kaldırabilirsin:

```bash
# 1. Projeyi klonla
git clone https://github.com/ysfern61/CoBuilder.git
cd CoBuilder/agent

# 2. Sanal ortam oluştur
python3 -m venv venv
source venv/bin/activate

# 3. Bağımlılıkları kur
pip3 install -r requirements.txt

# 4. .env dosyasını oluştur
cp .env.example .env
# .env dosyasını aç, OPENROUTER_API_KEY=apinizi_girin satırındaki
# yere kendi ücretsiz OpenRouter anahtarını gir → openrouter.ai/keys

# 5. Sunucuyu başlat
uvicorn server:app --reload --host 0.0.0.0 --port 8000
```

Ayrı bir terminalde test et:

```bash
curl -X POST http://127.0.0.1:8000/api/v1/documents/generate \
  -H "Content-Type: application/json" \
  -d '{"prompt": "şirketim için bir e-fatura oluştur, alıcı: Test Ltd, tutar: 5000 TL", "output_format": "pdf", "user_id": "test_user"}'
```

Dönen `job_id` ile durumu kontrol et, `"status": "done"` olunca dosyanı indir:

```bash
curl http://127.0.0.1:8000/api/v1/documents/status/JOB_ID
curl -o belgem.pdf http://127.0.0.1:8000/api/v1/documents/download/JOB_ID
open belgem.pdf
```

Mobil uygulamayla (Swift/Xcode) uçtan uca denemek için [Detaylı Kurulum](#-detaylı-kurulum) bölümüne geç.

> **macOS'ta PDF üretimi çalışmıyorsa** (`libgobject` hatası alırsan), [Sorun Giderme](#-sorun-giderme) bölümüne bak.

---

## ✨ Özellikler

| | |
|---|---|
| 📱 **Mobil Arayüz** | Swift/SwiftUI ile geliştirilmiş sohbet tabanlı uygulama |
| 🧠 **Fine-Tuned SLM** | Microsoft Phi-4-mini, MLX ile Apple Silicon üzerinde eğitildi |
| ☁️ **Esnek Model Sağlayıcı** | OpenRouter (bulut, ücretsiz) veya local MLX — `.env` ile geçiş |
| 📐 **Kural Mimarisi** | Her belge tipi için sabit doğrulama/biçim kuralları |
| 🔍 **RAG Desteği** | Şirket/kullanıcı bilgisi ile zenginleştirilmiş üretim (opsiyonel) |
| 📑 **6 Belge Tipi** | E-Fatura, Teklif, Sözleşme, Akademik Makale, Eğitim Dokümantasyonu, Maaş Tablosu |
| 📤 **3 Format** | PDF (WeasyPrint) · DOCX (python-docx) · XLSX (openpyxl) |

---

## 🏗️ Mimari

```
┌──────────────┐   HTTP/JSON    ┌──────────────────────┐      ┌─────────────────┐
│   iOS App     │ ─────────────▶│   FastAPI Backend      │ ───▶ │   OpenRouter      │
│   (Swift)     │ ◀───────────── │   (server.py)           │      │   (ücretsiz SLM)  │
└──────────────┘  job/dosya     │                         │      └─────────────────┘
                                 │  agent.py                │
                                 │   1. belge tipi tespiti   │
                                 │   2. RAG (opsiyonel)       │
                                 │   3. kural seti + LLM      │
                                 │   4. JSON doğrulama        │
                                 │                          │
                                 │  render.py                │
                                 │   JSON → PDF/DOCX/XLSX     │
                                 └──────────────────────┘
```

**Tasarım prensibi:** LLM hiçbir zaman doğrudan dosya üretmez — sadece kural setine uygun **yapılandırılmış JSON** üretir. Dosyanın kendisini `render.py` oluşturur. Bu ayrım, format değişikliğinin (PDF↔DOCX↔XLSX) modele hiç dokunmadan yapılabilmesini sağlar.

---

## 📁 Proje Yapısı

```
CoBuilder/
├── MicrosoftCoBuilder/       # Swift iOS uygulaması
│   ├── AnaSayfa.swift          # Sohbet arayüzü
│   └── APIClient.swift         # Backend iletişim katmanı
├── agent/                    # Python backend
│   ├── agent.py                 # Kural mimarisi + RAG + LLM
│   ├── server.py                # FastAPI sunucusu
│   ├── render.py                # PDF/DOCX/XLSX render motoru
│   ├── generate_dataset.py      # Fine-tuning veri seti üretici
│   ├── CoBuilder.ipynb          # Fine-tuning notebook (Colab)
│   ├── requirements.txt
│   └── .env.example
└── README.md
```

---

## 🔧 Detaylı Kurulum

### Gereksinimler

- Python 3.9+
- Xcode 15+ (mobil uygulama için)
- Ücretsiz [OpenRouter](https://openrouter.ai/keys) hesabı

### Backend

```bash
cd CoBuilder/agent
python3 -m venv venv
source venv/bin/activate
pip3 install -r requirements.txt
```

**macOS'ta `weasyprint` için ek sistem kütüphaneleri gerekir:**
```bash
brew install cairo pango gdk-pixbuf libffi gobject-introspection
echo 'export DYLD_LIBRARY_PATH="/opt/homebrew/lib:$DYLD_LIBRARY_PATH"' >> ~/.zshrc
source ~/.zshrc
```

`.env` dosyasını oluştur:
```bash
cp .env.example .env
```

`.env` içeriğini düzenle:
```ini
LLM_PROVIDER=openrouter
OPENROUTER_API_KEY=apinizi_girin
OPENROUTER_MODEL=openrouter/free
```

Sunucuyu başlat:
```bash
uvicorn server:app --reload --host 0.0.0.0 --port 8000
```

`Application startup complete.` mesajını görünce hazırsın.

### Mobil Uygulama (Swift)

1. `MicrosoftCoBuilder.xcodeproj`'u Xcode ile aç.
2. `APIClient.swift` içindeki `baseURL`'i ortamına göre ayarla:

   | Ortam | `baseURL` |
   |---|---|
   | Simülatör | `http://127.0.0.1:8000` |
   | Gerçek cihaz (aynı Wi-Fi) | `http://<Mac-IP-adresin>:8000` (`ipconfig getifaddr en0`) |

3. `Info.plist`'te local ağ izninin tanımlı olduğundan emin ol:
   ```xml
   <key>NSAppTransportSecurity</key>
   <dict>
       <key>NSAllowsLocalNetworking</key>
       <true/>
   </dict>
   ```
4. `MicrosoftCoBuilder/GoogleService-Info.plist` dosyasını, kendi Firebase projenden indirip ekle:
   - [Firebase Console](https://console.firebase.google.com) → proje oluştur/seç → iOS uygulaması ekle → `GoogleService-Info.plist`'i indir → `MicrosoftCoBuilder/` klasörüne koy.
   - Bu dosya repoya dahil değildir (`.gitignore`'da), her geliştirici kendi Firebase projesiyle çalışır.
5. `Cmd + R` ile çalıştır.
6. **"Üretim"** sekmesinden bir istek yaz, formatı seç (PDF/Word/Excel), gönder.

---

## 🔌 API Uç Noktaları

| Method | Endpoint | Açıklama |
|---|---|---|
| `POST` | `/api/v1/documents/generate` | Üretim başlatır, `job_id` döner |
| `GET` | `/api/v1/documents/status/{job_id}` | Durumu sorgular |
| `GET` | `/api/v1/documents/download/{job_id}` | Dosyayı indirir |
| `GET` | `/api/v1/documents/types` | Desteklenen belge tiplerini listeler |
| `GET` | `/health` | Sağlık kontrolü |

---

## 🛠️ Teknoloji Yığını

`Swift` `SwiftUI` `Python` `FastAPI` `OpenRouter` `MLX` `MLX-LM` `Phi-4-mini` `Chroma` `WeasyPrint` `python-docx` `openpyxl`

---

## 🧪 Sorun Giderme

<details>
<summary><b>PDF üretirken <code>libgobject-2.0-0</code> hatası</b></summary>

`weasyprint`'in ihtiyaç duyduğu native kütüphaneler eksik:
```bash
brew install cairo pango gdk-pixbuf libffi gobject-introspection
echo 'export DYLD_LIBRARY_PATH="/opt/homebrew/lib:$DYLD_LIBRARY_PATH"' >> ~/.zshrc
source ~/.zshrc
```
Sonra sunucuyu yeniden başlat.
</details>

<details>
<summary><b>Xcode'da <code>Multiple commands produce Info.plist</code> hatası</b></summary>

**Build Phases → Copy Bundle Resources** listesinden `Info.plist`'i kaldır (`-` butonuyla).
</details>

<details>
<summary><b>Belge üretimi <code>processing</code> durumunda takılı kalıyor</b></summary>

`.env`'deki `OPENROUTER_MODEL` değerini `openrouter/free` yap — bu, OpenRouter'ın o an müsait olan ücretsiz bir modeli otomatik seçmesini sağlar.
</details>

<details>
<summary><b>iOS simülatöründen backend'e bağlanamıyorum</b></summary>

`Info.plist`'te `NSAllowsLocalNetworking` iznini kontrol et, sunucuyu `--host 0.0.0.0` ile başlattığından emin ol.
</details>

---

## ⚠️ Bilinen Sınırlamalar

- Job durumu in-memory tutuluyor — sunucu yeniden başlarsa geçmiş job'lar kaybolur.
- OpenRouter ücretsiz modeller günlük istek limitine tabidir.
- RAG (Chroma) kurulu değilse sistem context'siz çalışmaya devam eder (hata vermez).

---

## 🗺️ Yol Haritası

- [x] Kural mimarisi + RAG + LLM entegrasyonu
- [x] PDF/DOCX/XLSX render motoru
- [x] Swift mobil uygulama entegrasyonu
- [ ] Kalıcı job store (Redis/SQLite)
- [ ] Belge tipine özel görsel şablonlar
- [ ] Kullanıcı geçmişi / belge arşivi

---

## 📄 Lisans

[MIT Lisansı](LICENSE)

---

<div align="center">

Geliştirici: [@ysfern61](https://github.com/ysfern61)

Bir sorun mu buldun? [Issue aç](https://github.com/ysfern61/CoBuilder/issues)

</div>
