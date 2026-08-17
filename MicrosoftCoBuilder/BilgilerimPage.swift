import SwiftUI

struct BilgilerimPage: View {
    // Tüm alanlar başlangıçta boş olarak ayarlandı
    @State private var adSoyad: String = ""
    @State private var telefon: String = ""
    @State private var konum: String = ""
    
    @State private var unvan: String = ""
    @State private var sirket: String = ""
    
    @State private var universite: String = ""
    @State private var bolum: String = ""
    
    var body: some View {
        Form {
            Section(header: Text("Temel Bilgiler")) {
                TextField("Ad Soyad", text: $adSoyad)
                TextField("Telefon Numarası", text: $telefon)
                    .keyboardType(.phonePad)
                TextField("Konum (Şehir/Ülke)", text: $konum)
            }
            
            Section(header: Text("Profesyonel Bilgiler")) {
                TextField("Meslek / Ünvan", text: $unvan)
                TextField("Şirket / Kurum", text: $sirket)
            }
            
            Section(header: Text("Eğitim Bilgileri")) {
                TextField("Üniversite", text: $universite)
                TextField("Bölüm", text: $bolum)
            }
            
            Section {
                Button(action: {
                    kaydet()
                }) {
                    Text("Bilgileri Kaydet")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .foregroundColor(.blue)
                }
            }
        }
        .navigationTitle("Kişisel Bilgilerim")
        .navigationBarTitleDisplayMode(.inline)
    }
    
    func kaydet() {
        // Klavyeyi kapat
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        
        // Formdaki boş alanları kontrol etme örneği
        guard !adSoyad.isEmpty else {
            print("Lütfen en azından adınızı girin.")
            return
        }
        
        // TODO: Girilen bu bilgiler Firestore veritabanına gönderilecek
        print("Kullanıcının girdiği veriler kaydediliyor...")
        print("İsim: \(adSoyad), Meslek: \(unvan), Okul: \(universite)")
    }
}

#Preview {
    NavigationStack {
        BilgilerimPage()
    }
}
