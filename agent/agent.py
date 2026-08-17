"""
agent.py — Belge Üretim Asistanı Ana Modülü

Sorumlulukları:
  1) Belge tipi tespiti (intent detection)
  2) RAG: şirket/kullanıcı bilgilerini local Chroma DB'den çekme
  3) Kural mimarisi: her belge tipi için sabit sistem talimatı
  4) OpenRouter üzerinden LLM çağrısı (API key .env'den okunur)
  5) JSON şema validasyonu

Kullanım:
    from agent import generate_document
    result = generate_document(
        prompt="şirketim için bir e-fatura oluştur, alıcı: ABC Ltd, tutar: 5000 TL",
        user_id="user_123",
    )
"""

import os
import json
import re
from typing import Optional

import requests
from dotenv import load_dotenv

# ------------------------------------------------------------------
# 0) Ortam değişkenlerini yükle (.env dosyasından)
# ------------------------------------------------------------------

load_dotenv()

LLM_PROVIDER = os.getenv("LLM_PROVIDER", "openrouter")  # "openrouter" veya "mlx_local"

# --- OpenRouter ayarları (LLM_PROVIDER=openrouter iken kullanılır) ---
OPENROUTER_API_KEY = os.getenv("OPENROUTER_API_KEY")
OPENROUTER_MODEL = os.getenv("OPENROUTER_MODEL", "openrouter/free")  # "openrouter/free" = otomatik yönlendirici, o an müsait ücretsiz modeli seçer
OPENROUTER_URL = "https://openrouter.ai/api/v1/chat/completions"

# openrouter/free bir sebeple başarısız olursa sırayla denenecek bilinen ücretsiz modeller
FALLBACK_FREE_MODELS = [
    "google/gemma-4-26b-a4b-it:free",
    "openai/gpt-oss-20b:free",
    "openai/gpt-oss-120b:free",
]

# --- Local MLX ayarları (LLM_PROVIDER=mlx_local iken kullanılır) ---
MLX_MODEL_PATH = os.getenv("MLX_MODEL_PATH", "./phi4-mini-belge-uretim-v2")

if LLM_PROVIDER == "openrouter" and not OPENROUTER_API_KEY:
    raise RuntimeError(
        "LLM_PROVIDER=openrouter seçili ama OPENROUTER_API_KEY bulunamadı. "
        ".env dosyana OPENROUTER_API_KEY=... satırını eklemelisin."
    )


# ------------------------------------------------------------------
# 1) Kural Mimarisi — her belge tipi için sabit sistem talimatı
#    (generate_dataset.py'deki KURALLAR sözlüğüyle birebir aynı,
#    tek kaynaktan yönetmek istersen bunu ayrı bir rules.py'ye taşıyabilirsin)
# ------------------------------------------------------------------

KURALLAR = {
    "e_fatura": """Bir e-fatura oluştururken şu kurallara kesinlikle uy:
1. Satıcı (unvan, vergi no) ve alıcı (unvan) bilgileri mutlaka yer almalı.
2. En az bir kalem (aciklama, miktar, birim_fiyat, kdv_orani) belirtilmeli.
3. KDV oranı yalnızca %1, %10 veya %20 olabilir, başka bir oran kullanma.
4. KDV tutarını (miktar x birim_fiyat x kdv_orani/100) formülüyle hesapla; ara_toplam, kdv_toplam ve genel_toplam matematiksel olarak tutarlı olmalı.
5. Yanıtını SADECE geçerli JSON olarak ver, başka hiçbir açıklama/metin ekleme.
Beklenen şema: {"belge_tipi": "e_fatura", "satici": {...}, "alici": {...}, "kalemler": [...], "ara_toplam": ..., "kdv_toplam": ..., "genel_toplam": ...}""",

    "teklif": """Bir teklif formu oluştururken şu kurallara kesinlikle uy:
1. Teklifi veren ve alıcı unvanları, hizmet açıklaması, teklif tutarı, geçerlilik süresi ve ödeme koşulları mutlaka yer almalı.
2. Geçerlilik süresi belirtilmemişse varsayılan olarak 30 gün kullan.
3. Teklif tutarı pozitif bir sayı olmalı.
4. Yanıtını SADECE geçerli JSON olarak ver, başka hiçbir açıklama/metin ekleme.
Beklenen şema: {"belge_tipi": "teklif", "teklifi_veren": {...}, "alici": {...}, "hizmet_aciklamasi": ..., "teklif_tutari": ..., "gecerlilik_suresi_gun": ..., "odeme_kosullari": ...}""",

    "sozlesme": """Bir sözleşme oluştururken şu kurallara kesinlikle uy:
1. Taraf A, taraf B, sözleşme konusu, süre (ay) ve toplam bedel mutlaka yer almalı.
2. En az 3 madde içermeli; maddelerden biri mutlaka fesih koşulunu düzenlemeli.
3. Maddeler net, hukuki dile uygun ve taraflar arasındaki yükümlülükleri açıkça tanımlayan ifadeler olmalı.
4. Yanıtını SADECE geçerli JSON olarak ver, başka hiçbir açıklama/metin ekleme.
Beklenen şema: {"belge_tipi": "sozlesme", "taraf_a": {...}, "taraf_b": {...}, "sozlesme_konusu": ..., "sure_ay": ..., "toplam_bedel": ..., "maddeler": [...]}""",

    "akademik_makale": """Bir akademik makale hazırlarken şu kurallara kesinlikle uy:
1. Yapısal bütünlük: Makale şu bölümlerden oluşmalı: Giriş, İlgili Literatür, Yöntem/Metodoloji, Bulgular, Tartışma, Sonuç.
2. Öz ve anahtar kelimeler: Çalışmanın amacını net ortaya koyan 200-250 kelimelik Türkçe (oz_tr) ve İngilizce (oz_en) bir öz/abstract yer almalı, ardından 5 adet anahtar kelime eklenmelidir.
3. Atıf ve kaynakça: Başka yazarlardan alınan fikir/veri/cümleler mutlaka kaynak gösterilerek alıntılanmalı; APA, MLA veya Chicago gibi evrensel bir referans sistemi kullanılmalıdır.
4. Biçim düzeni: Times New Roman veya Palatino Linotype yazı tipi, 10-12 punto, 1,0-1,5 satır aralığı kullanılmalıdır.
5. Yanıtını SADECE geçerli JSON olarak ver, başka hiçbir açıklama/metin ekleme.
Beklenen şema: {"belge_tipi": "akademik_makale", "baslik": ..., "yazarlar": [...], "oz_tr": ..., "oz_en": ..., "anahtar_kelimeler": [...], "citation_sistemi": ..., "bolumler": [...], "kaynakca": [...], "format_kurallari": {...}}""",

    "egitim_dokumantasyonu": """Bir eğitim dokümantasyonu hazırlarken şu kurallara kesinlikle uy:
1. Eğitim adı, hedef kitle, toplam süre (saat), en az 3 modül ve kazanımlar mutlaka yer almalı.
2. Modül sürelerinin toplamı, belirtilen toplam süreye eşit olmalı.
3. Kazanımlar ölçülebilir ve somut ifadelerle yazılmalı.
4. Yanıtını SADECE geçerli JSON olarak ver, başka hiçbir açıklama/metin ekleme.
Beklenen şema: {"belge_tipi": "egitim_dokumantasyonu", "egitim_adi": ..., "hedef_kitle": ..., "toplam_sure_saat": ..., "moduller": [...], "kazanimlar": [...]}""",

    "maas_tablosu": """Bir çalışan/maaş tablosu hazırlarken şu kurallara kesinlikle uy:
1. Şirket adı, dönem ve çalışan listesi (ad-soyad, departman, pozisyon, brüt maaş, SGK kesintisi, net maaş) mutlaka yer almalı.
2. SGK kesintisi, brüt maaşın %14'ü olarak hesaplanmalı; net maaş = brüt maaş - SGK kesintisi.
3. Toplam brüt maaş, tüm çalışanların brüt maaşlarının toplamına eşit olmalı.
4. Yanıtını SADECE geçerli JSON olarak ver, başka hiçbir açıklama/metin ekleme.
Beklenen şema: {"belge_tipi": "maas_tablosu", "sirket": ..., "donem": ..., "calisanlar": [...], "toplam_brut_maas": ..., "calisan_sayisi": ...}""",
}

# Her belge tipi için zorunlu JSON alanları (runtime validasyon için)
ZORUNLU_ALANLAR = {
    "e_fatura": ["satici", "alici", "kalemler", "ara_toplam", "kdv_toplam", "genel_toplam"],
    "teklif": ["teklifi_veren", "alici", "hizmet_aciklamasi", "teklif_tutari"],
    "sozlesme": ["taraf_a", "taraf_b", "sozlesme_konusu", "sure_ay", "maddeler"],
    "akademik_makale": ["baslik", "oz_tr", "oz_en", "anahtar_kelimeler", "bolumler", "kaynakca"],
    "egitim_dokumantasyonu": ["egitim_adi", "hedef_kitle", "toplam_sure_saat", "moduller"],
    "maas_tablosu": ["sirket", "donem", "calisanlar", "toplam_brut_maas"],
}


# ------------------------------------------------------------------
# 2) Intent Tespiti — prompt'tan belge tipini çıkarma
#    (basit anahtar kelime tabanlı; ileride bir sınıflandırma modeliyle
#    veya LLM'in kendisine sorarak da geliştirilebilir)
# ------------------------------------------------------------------

INTENT_ANAHTAR_KELIMELERI = {
    "e_fatura": ["e-fatura", "efatura", "fatura"],
    "teklif": ["teklif", "fiyat teklifi", "teklif formu"],
    "sozlesme": ["sözleşme", "sozlesme", "kontrat"],
    "akademik_makale": ["akademik makale", "makale", "bilimsel yazı"],
    "egitim_dokumantasyonu": ["eğitim dokümantasyonu", "eğitim programı", "kurs dokümantasyonu", "eğitim içeriği"],
    "maas_tablosu": ["maaş tablosu", "bordro", "çalışan dağılımı", "maaş bordrosu"],
}


def detect_belge_tipi(prompt: str) -> Optional[str]:
    """Kullanıcı promptundan belge tipini anahtar kelimelerle tespit eder."""
    prompt_lower = prompt.lower()
    for belge_tipi, anahtar_kelimeler in INTENT_ANAHTAR_KELIMELERI.items():
        for kelime in anahtar_kelimeler:
            if kelime in prompt_lower:
                return belge_tipi
    return None


# ------------------------------------------------------------------
# 3) RAG Katmanı — şirket/kullanıcı bilgilerini local'den çekme
#    (Chroma yoksa/kurulu değilse basit bir JSON dosyasına düşer)
# ------------------------------------------------------------------

_CHROMA_AVAILABLE = True
try:
    import chromadb
    from chromadb.utils import embedding_functions
except ImportError:
    _CHROMA_AVAILABLE = False

_chroma_client = None
_collection = None


def _init_rag():
    """Chroma DB istemcisini ve embedding fonksiyonunu başlatır (lazy init)."""
    global _chroma_client, _collection
    if not _CHROMA_AVAILABLE:
        return
    if _chroma_client is not None:
        return

    _chroma_client = chromadb.PersistentClient(path="./rag_db")
    embedding_fn = embedding_functions.SentenceTransformerEmbeddingFunction(
        model_name="paraphrase-multilingual-MiniLM-L12-v2"  # Türkçe destekli, hafif
    )
    _collection = _chroma_client.get_or_create_collection(
        name="sirket_bilgileri",
        embedding_function=embedding_fn,
    )


def index_user_context(user_id: str, belgeler: list[dict]) -> None:
    """
    Kullanıcının şirket/kişisel bilgilerini RAG index'ine ekler.

    belgeler örneği:
        [
            {"id": "sirket_bilgisi", "text": "Şirket unvanı: Örnek A.Ş., Vergi No: 1234567890, Adres: ..."},
            {"id": "onceki_fatura_1", "text": "..."},
        ]
    """
    _init_rag()
    if _collection is None:
        return  # Chroma kurulu değilse RAG sessizce atlanır

    for belge in belgeler:
        _collection.upsert(
            ids=[f"{user_id}:{belge['id']}"],
            documents=[belge["text"]],
            metadatas=[{"user_id": user_id}],
        )


def retrieve_context(user_id: str, prompt: str, n_results: int = 3) -> str:
    """Kullanıcının promptuna en ilgili context parçalarını RAG'den çeker."""
    _init_rag()
    if _collection is None:
        return ""  # Chroma kurulu değilse boş context döner, sistem yine çalışır

    try:
        results = _collection.query(
            query_texts=[prompt],
            n_results=n_results,
            where={"user_id": user_id},
        )
        docs = results.get("documents", [[]])[0]
        return "\n".join(docs)
    except Exception:
        return ""


# ------------------------------------------------------------------
# 4) LLM Çağrısı — sağlayıcıya göre yönlendirilir (mlx_local | openrouter)
# ------------------------------------------------------------------

# --- MLX local model lazy-loading ---
_mlx_model = None
_mlx_tokenizer = None


def _load_mlx_model():
    global _mlx_model, _mlx_tokenizer
    if _mlx_model is not None:
        return
    from mlx_lm import load
    _mlx_model, _mlx_tokenizer = load(MLX_MODEL_PATH)


def _call_mlx_local(system_prompt: str, user_prompt: str) -> str:
    from mlx_lm import generate

    _load_mlx_model()

    messages = [
        {"role": "system", "content": system_prompt},
        {"role": "user", "content": user_prompt},
    ]
    prompt = _mlx_tokenizer.apply_chat_template(messages, add_generation_prompt=True)

    return generate(
        _mlx_model,
        _mlx_tokenizer,
        prompt=prompt,
        max_tokens=1024,
        verbose=False,
    )


def _call_openrouter(system_prompt: str, user_prompt: str, model: Optional[str] = None) -> str:
    response = requests.post(
        OPENROUTER_URL,
        headers={
            "Authorization": f"Bearer {OPENROUTER_API_KEY}",
            "Content-Type": "application/json",
        },
        json={
            "model": model or OPENROUTER_MODEL,
            "messages": [
                {"role": "system", "content": system_prompt},
                {"role": "user", "content": user_prompt},
            ],
            "response_format": {"type": "json_object"},
            "temperature": 0.3,
        },
        timeout=45,
    )
    response.raise_for_status()
    return response.json()["choices"][0]["message"]["content"]


def _call_openrouter_with_fallback(system_prompt: str, user_prompt: str) -> str:
    """
    Önce OPENROUTER_MODEL'i (varsayılan: openrouter/free, otomatik yönlendirici) dener.
    Timeout/hata alırsa FALLBACK_FREE_MODELS listesindeki modelleri sırayla dener.
    """
    denenecekler = [OPENROUTER_MODEL] + [m for m in FALLBACK_FREE_MODELS if m != OPENROUTER_MODEL]

    son_hata = None
    for model in denenecekler:
        try:
            return _call_openrouter(system_prompt, user_prompt, model=model)
        except requests.RequestException as e:
            son_hata = e
            continue

    raise son_hata


def _call_llm(system_prompt: str, user_prompt: str) -> str:
    """LLM_PROVIDER ayarına göre local MLX modelini veya OpenRouter'ı çağırır."""
    if LLM_PROVIDER == "mlx_local":
        return _call_mlx_local(system_prompt, user_prompt)
    elif LLM_PROVIDER == "openrouter":
        return _call_openrouter_with_fallback(system_prompt, user_prompt)
    else:
        raise RuntimeError(f"Bilinmeyen LLM_PROVIDER: {LLM_PROVIDER} (mlx_local veya openrouter olmalı)")


def _extract_json(raw_text: str) -> dict:
    """Modelin çıktısından JSON'u güvenli şekilde çıkarır (bazen ekstra metin/markdown gelebilir)."""
    raw_text = raw_text.strip()
    # ```json ... ``` bloklarını temizle
    raw_text = re.sub(r"^```(json)?", "", raw_text).strip()
    raw_text = re.sub(r"```$", "", raw_text).strip()
    return json.loads(raw_text)


# ------------------------------------------------------------------
# 5) Validasyon
# ------------------------------------------------------------------

def validate_output(belge_tipi: str, output_json: dict) -> list[str]:
    """Zorunlu alanların eksik olup olmadığını kontrol eder, eksik alan listesini döner."""
    zorunlu = ZORUNLU_ALANLAR.get(belge_tipi, [])
    return [alan for alan in zorunlu if alan not in output_json]


# ------------------------------------------------------------------
# 6) Ana Fonksiyon — server.py bunu çağırır
# ------------------------------------------------------------------

class DocumentGenerationError(Exception):
    def __init__(self, error_code: str, message: str):
        self.error_code = error_code
        self.message = message
        super().__init__(message)


def generate_document(prompt: str, user_id: str, max_retry: int = 2) -> dict:
    """
    Uçtan uca belge üretim akışı:
      1) belge tipi tespiti
      2) RAG context toplama
      3) LLM çağrısı (kural seti + context ile)
      4) JSON parse + validasyon (gerekirse retry)

    Dönüş: {"belge_tipi": ..., ...LLM'in ürettiği JSON alanları...}
    """
    belge_tipi = detect_belge_tipi(prompt)
    if belge_tipi is None:
        raise DocumentGenerationError(
            "INTENT_NOT_RECOGNIZED",
            "Prompt'tan belge tipi tespit edilemedi. Lütfen 'e-fatura', 'teklif', 'sözleşme', "
            "'akademik makale', 'eğitim dokümantasyonu' veya 'maaş tablosu' gibi bir belge tipi belirtin.",
        )

    context = retrieve_context(user_id, prompt)
    sistem_talimati = KURALLAR[belge_tipi]
    if context:
        sistem_talimati += f"\n\nKullanıcıya ait ilgili bilgiler:\n{context}"

    son_hata = None
    for deneme in range(max_retry + 1):
        try:
            raw_output = _call_llm(sistem_talimati, prompt)
            output_json = _extract_json(raw_output)
        except (json.JSONDecodeError, requests.RequestException) as e:
            son_hata = str(e)
            continue

        eksik_alanlar = validate_output(belge_tipi, output_json)
        if not eksik_alanlar:
            output_json.setdefault("belge_tipi", belge_tipi)
            return output_json

        # Eksik alan varsa, modele düzeltme isteği göndererek tekrar dene
        sistem_talimati += (
            f"\n\nÖNCEKİ YANITINDA ŞU ALANLAR EKSİKTİ: {', '.join(eksik_alanlar)}. "
            f"Lütfen tüm zorunlu alanları eksiksiz içeren bir JSON üret."
        )
        son_hata = f"Eksik alanlar: {eksik_alanlar}"

    raise DocumentGenerationError(
        "SCHEMA_VALIDATION_FAILED",
        f"Model çıktısı {max_retry + 1} denemede de beklenen şemaya uymadı. Son hata: {son_hata}",
    )


# ------------------------------------------------------------------
# Hızlı manuel test (python agent.py ile doğrudan çalıştırılabilir)
# ------------------------------------------------------------------

if __name__ == "__main__":
    test_prompt = "şirketim için bir e-fatura oluştur, alıcı: Test Ltd, tutar: 5000 TL"
    try:
        sonuc = generate_document(test_prompt, user_id="test_user")
        print(json.dumps(sonuc, ensure_ascii=False, indent=2))
    except DocumentGenerationError as e:
        print(f"HATA [{e.error_code}]: {e.message}")