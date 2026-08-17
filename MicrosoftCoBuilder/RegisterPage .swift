import SwiftUI
import FirebaseAuth

struct RegisterPage_: View {
    // --- TEMEL BİLGİLER ---
    @State private var ad: String = ""
    @State private var soyad: String = ""
    @State private var sifre: String = ""
    @State private var mailAdress: String = ""
    
    // --- YENİ EKLENEN BİLGİLER ---
    @State private var secilenMeslek: String = "Öğrenci" // Varsayılan değer
    let meslekler = ["Öğrenci", "Yazılım Geliştirici", "Mühendis", "Yönetici", "Akademisyen", "Diğer"]
    @State private var sozlesmeOnay: Bool = false
    
    // --- DURUM KONTROLLERİ ---
    @State private var errorMessage: String = ""
    @State private var isSuccess: Bool = false
    
    var body: some View {
        ScrollView {
            VStack(spacing: 15) {
                
                Image("MicrosoftLogo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 150, height: 150)
                    .padding(3)
                
                Text("Kayıt Ol")
                    .font(.largeTitle.bold())
                    .padding(.bottom, 10)
                
                VStack(spacing: 15) {
                    
                    // Ad & Soyad
                    HStack(spacing: 15) {
                        TextField("Adınız", text: $ad)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                        
                        TextField("Soyadınız", text: $soyad)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                    }
                    
                    // E-posta
                    TextField("Mail Adres", text: $mailAdress)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .keyboardType(.emailAddress)
                        .textInputAutocapitalization(.never)
                    
                    // Şifre
                    SecureField("Şifre", text: $sifre)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    // ✨ YENİ: Meslek Seçici (Picker)
                    HStack {
                        Text("Meslek / Ünvan:")
                            .foregroundColor(.gray)
                        Spacer()
                        Picker("Meslek", selection: $secilenMeslek) {
                            ForEach(meslekler, id: \.self) { meslek in
                                Text(meslek)
                            }
                        }
                        .tint(.blue) // Seçim rengini mavi yapar
                    }
                    .padding(.horizontal, 5)
                    .padding(.top, 5)
                    
                    // ✨ YENİ: Sözleşme Onayı (Toggle)
                    Toggle(isOn: $sozlesmeOnay) {
                        Text("Kullanım Sözleşmesi ve Gizlilik Politikası'nı okudum, onaylıyorum.")
                            .font(.footnote)
                            .foregroundColor(.gray)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: .blue))
                    .padding(.horizontal, 5)
                    .padding(.top, 5)
                }
                
                // --- UYARI VE BAŞARI MESAJLARI ---
                if !errorMessage.isEmpty {
                    Text(errorMessage)
                        .foregroundColor(.red)
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                        .padding(.top, 5)
                }
                
                if isSuccess {
                    Text("Kayıt Başarılı! E-postanız ile giriş yapabilirsiniz.")
                        .foregroundColor(.green)
                        .font(.headline)
                        .multilineTextAlignment(.center)
                        .padding(.top, 5)
                }
                
                // --- KAYIT BUTONU ---
                Button(action: {
                    kayitOl()
                }) {
                    Text("Kaydol")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding()
                        .background(Color.blue)
                        .foregroundColor(.white)
                        .cornerRadius(10)
                }
                .padding(.top, 10)
                
            }
            .padding(.horizontal, 30)
            .padding(.bottom, 50)
        }
    }
    
    // --- ⚙️ FIREBASE KAYIT FONKSİYONU ---
    func kayitOl() {
        // 1. Boş alan kontrolü
        guard !mailAdress.isEmpty, !sifre.isEmpty, !ad.isEmpty, !soyad.isEmpty else {
            errorMessage = "Lütfen ad, soyad, e-posta ve şifre alanlarını doldurun."
            isSuccess = false
            return
        }
        
        // ✨ 2. YENİ: Sözleşme onayı kontrolü
        guard sozlesmeOnay else {
            errorMessage = "Kayıt olabilmek için sözleşmeyi onaylamanız gerekmektedir."
            isSuccess = false
            return
        }
        
        // 3. Firebase Authentication Kayıt İşlemi
        Auth.auth().createUser(withEmail: mailAdress, password: sifre) { authResult, error in
            if let error = error {
                errorMessage = error.localizedDescription
                isSuccess = false
                print("Firebase Kayıt Hatası: \(error.localizedDescription)")
            } else {
                errorMessage = ""
                isSuccess = true
                print("Kayıt Başarılı! Kullanıcı UID: \(authResult?.user.uid ?? "")")
                
                // NOT: Ad, Soyad ve Meslek bilgileri Firebase Authentication'da tutulmaz.
                // Bu ekstra verileri bir sonraki aşamada Firebase Firestore (Veritabanı) içine kaydedeceğiz!
                
                // Başarılı kayıttan sonra formu temizle
                ad = ""
                soyad = ""
                sifre = ""
                mailAdress = ""
                sozlesmeOnay = false
                secilenMeslek = "Öğrenci"
            }
        }
    }
}

#Preview {
    RegisterPage_()
}
