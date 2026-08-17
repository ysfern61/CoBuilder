import SwiftUI
import FirebaseAuth

// MARK: - SOHBET MESAJI MODELİ
struct Mesaj: Identifiable {
    let id = UUID()
    let metin: String
    let isUser: Bool
    var dosyaURL: URL? = nil
}

struct MainTabView: View {
    var body: some View {
        TabView {
            // 1. SEKME: Belge Üretim Merkezi
            AnaSayfa()
                .tabItem {
                    Image(systemName: "wand.and.stars")
                    Text("Üretim")
                }
            
            // 2. SEKME: Eski Belgeler
            GecmisSayfasi()
                .tabItem {
                    Image(systemName: "clock.fill")
                    Text("Geçmiş")
                }
            
            // 3. SEKME: Kullanıcı Ayarları
            ProfilSayfasi()
                .tabItem {
                    Image(systemName: "person.circle.fill")
                    Text("Profil")
                }
        }
        .tint(.blue)
    }
}

// MARK: - 1. SEKME (ÜRETİM MERKEZİ - CHAT ARAYÜZÜ)
struct AnaSayfa: View {
    // Backend'in (agent.py + server.py) çalıştığı adres:
    //  - Simülatörde test: http://127.0.0.1:8000
    //  - Gerçek cihazda test: Mac'inin yerel ağ IP'si, örn. http://192.168.1.23:8000
    //    (Terminal'de `ipconfig getifaddr en0` ile öğrenebilirsin)
    private let client = APIClient(baseURL: URL(string: "http://127.0.0.1:8000")!)

    @State private var promptText: String = ""
    @State private var selectedFormat: String = "PDF"
    let formats = ["PDF", "Word", "Excel"]
    
    @State private var isGenerating: Bool = false
    
    // Sohbet başlangıç mesajı
    @State private var mesajlar: [Mesaj] = [
        Mesaj(metin: "Merhaba! Ben CoBuilder Belge Asistanı. Bugün hangi formatta bir belge oluşturmak istersin?", isUser: false)
    ]
    
    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                
                // --- ÜST BİLGİ (HEADER) ---
                HStack {
                    Image("MicrosoftLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                    Text("CoBuilder AI")
                        .font(.title3)
                        .fontWeight(.bold)
                    Spacer()
                }
                .padding()
                .background(Color.white.shadow(color: .black.opacity(0.05), radius: 5, x: 0, y: 2))
                
                // --- SOHBET ALANI ---
                ScrollViewReader { proxy in
                    ScrollView {
                        VStack(spacing: 15) {
                            ForEach(mesajlar) { mesaj in
                                MesajBalonu(mesaj: mesaj)
                            }
                            
                            if isGenerating {
                                HStack {
                                    ProgressView()
                                        .padding()
                                        .background(Color.gray.opacity(0.1))
                                        .cornerRadius(15)
                                    Spacer()
                                }
                                .padding(.horizontal)
                                .id("YUKLENIYOR")
                            }
                        }
                        .padding(.vertical)
                    }
                    .onChange(of: mesajlar.count) { _, _ in
                        withAnimation { proxy.scrollTo(mesajlar.last?.id, anchor: .bottom) }
                    }
                    .onChange(of: isGenerating) { _, _ in
                        withAnimation { proxy.scrollTo("YUKLENIYOR", anchor: .bottom) }
                    }
                }
                
                // --- ALT KISIM (KULLANICI GİRİŞİ) ---
                VStack(spacing: 10) {
                    Picker("Format", selection: $selectedFormat) {
                        ForEach(formats, id: \.self) { format in
                            Text(format)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    HStack(alignment: .bottom) {
                        TextField("Bir görev ver...", text: $promptText, axis: .vertical)
                            .lineLimit(1...5)
                            .padding(12)
                            .background(Color.gray.opacity(0.1))
                            .cornerRadius(20)
                        
                        Button(action: mesajGonder) {
                            Image(systemName: "arrow.up.circle.fill")
                                .font(.system(size: 35))
                                .foregroundColor(promptText.isEmpty ? .gray : .blue)
                        }
                        .disabled(promptText.isEmpty || isGenerating)
                    }
                }
                .padding()
                .background(Color.white)
            }
            .navigationBarHidden(true)
        }
    }

    /// UI'daki "PDF" / "Word" / "Excel" etiketlerini APIClient'ın beklediği OutputFormat'a çevirir.
    private func outputFormat(from label: String) -> OutputFormat {
        switch label {
        case "Word": return .docx
        case "Excel": return .xlsx
        default: return .pdf
        }
    }

    private func stageDisplayName(_ stage: String) -> String {
        switch stage {
        case "intent_detection": return "Belge tipi belirleniyor..."
        case "rag_retrieval": return "İlgili bilgiler toplanıyor..."
        case "llm_generation": return "İçerik oluşturuluyor..."
        case "schema_validation": return "Doğrulanıyor..."
        case "rendering": return "Dosya hazırlanıyor..."
        default: return "İşleniyor..."
        }
    }
    
    // --- ⚙️ BACKEND İLE İLETİŞİM (APIClient üzerinden) ---
    func mesajGonder() {
        guard !promptText.isEmpty else { return }
        
        let kullaniciMetni = promptText
        let format = outputFormat(from: selectedFormat)
        
        // Kullanıcı mesajını ekle ve kutuyu boşalt
        mesajlar.append(Mesaj(metin: kullaniciMetni, isUser: true))
        promptText = ""
        isGenerating = true
        
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        
        Task {
            do {
                // 1) Üretimi başlat
                let job = try await client.generateDocument(
                    prompt: kullaniciMetni,
                    format: format,
                    userId: Auth.auth().currentUser?.uid ?? "anonim_kullanici"
                )

                // 2) Tamamlanana kadar takip et
                let status = try await client.pollUntilDone(jobId: job.jobId)

                // 3) Dosyayı indir
                let uretilenDosya = try await client.downloadFile(
                    jobId: job.jobId,
                    belgeTipi: status.belgeTipi ?? "belge",
                    format: format
                )

                await MainActor.run {
                    let aiMsg = Mesaj(
                        metin: "İşte belgen hazır! Aşağıdan paylaşabilir veya cihazına indirebilirsin.",
                        isUser: false,
                        dosyaURL: uretilenDosya
                    )
                    mesajlar.append(aiMsg)
                    isGenerating = false
                }
            } catch {
                await MainActor.run {
                    mesajlar.append(Mesaj(metin: "Hata: \(error.localizedDescription)", isUser: false))
                    isGenerating = false
                }
            }
        }
    }
}

// MARK: - SOHBET BALONU TASARIMI
struct MesajBalonu: View {
    let mesaj: Mesaj
    
    var body: some View {
        HStack {
            if mesaj.isUser { Spacer() }
            
            VStack(alignment: mesaj.isUser ? .trailing : .leading, spacing: 8) {
                Text(mesaj.metin)
                    .foregroundColor(mesaj.isUser ? .white : .primary)
                    .padding()
                    .background(mesaj.isUser ? Color.blue : Color.gray.opacity(0.15))
                    .cornerRadius(15)
                
                // Belge üretilmişse Paylaş/İndir butonu çıkar
                if let dosyaURL = mesaj.dosyaURL {
                    ShareLink(item: dosyaURL) {
                        HStack {
                            Image(systemName: "square.and.arrow.up")
                            Text("\(dosyaURL.pathExtension.uppercased()) Kaydet / Paylaş")
                        }
                        .font(.footnote)
                        .bold()
                        .foregroundColor(.blue)
                        .padding(10)
                        .background(Color.blue.opacity(0.1))
                        .cornerRadius(10)
                    }
                }
            }
            .padding(.horizontal)
            
            if !mesaj.isUser { Spacer() }
        }
        .id(mesaj.id)
    }
}

// MARK: - 2. SEKME (GEÇMİŞ)
struct GecmisSayfasi: View {
    var body: some View {
        NavigationStack {
            VStack {
                Image(systemName: "tray.fill")
                    .font(.system(size: 60))
                    .foregroundColor(.gray.opacity(0.5))
                Text("Henüz bir belge oluşturmadınız.")
                    .foregroundColor(.gray)
                    .padding(.top, 10)
            }
            .navigationTitle("Geçmiş Belgeler")
        }
    }
}

// MARK: - 3. SEKME (PROFİL VE ÇIKIŞ)
struct ProfilSayfasi: View {
    @State private var userEmail: String = Auth.auth().currentUser?.email ?? "Kullanıcı"
    
    var body: some View {
        NavigationStack {
            List {
                Section(header: Text("Hesap Bilgileri")) {
                    HStack {
                        Image(systemName: "envelope.fill")
                            .foregroundColor(.gray)
                        Text(userEmail)
                    }
                }
                
                Section {
                    Button(action: cikisYap) {
                        HStack {
                            Spacer()
                            Text("Çıkış Yap")
                                .bold()
                                .foregroundColor(.red)
                            Spacer()
                        }
                    }
                }
            }
            .navigationTitle("Profilim")
        }
    }
    
    func cikisYap() {
        do {
            try Auth.auth().signOut()
        } catch let error as NSError {
            print("Çıkış hatası: \(error.localizedDescription)")
        }
    }
}

#Preview {
    MainTabView()
}
