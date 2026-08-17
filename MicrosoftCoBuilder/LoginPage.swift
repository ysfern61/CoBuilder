import SwiftUI
import AuthenticationServices
import FirebaseAuth

struct LoginPage: View {
    
    // --- FIREBASE İÇİN DEĞİŞKENLER ---
    @State private var email = ""
    @State private var password = ""
    @State private var errorMessage = ""
    
    // ✨ YENİ: Oturumu açık tut seçeneği (Varsayılan olarak seçili gelir)
    // AppStorage sayesinde bu seçim uygulamanın hafızasına kazınır
    @AppStorage("BeniHatirla") private var beniHatirla: Bool = true
    
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack {
                    
                    // --- ÜST LOGO KISMI ---
                    Image("MicrosoftLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 150, height: 150)
                        .padding(.top, 40)
                    
                    // --- STANDART GİRİŞ FORMU ---
                    VStack(spacing: 20) {
                        Text("Giriş Yap")
                            .font(.title)
                            .bold()
                        
                        TextField("E-posta Adresi", text: $email)
                            .textFieldStyle(.roundedBorder)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.emailAddress)
                        
                        SecureField("Şifre", text: $password)
                            .textFieldStyle(.roundedBorder)
                        
                        // ✨ YENİ: Oturumu Açık Tut Kutucuğu (Checkbox)
                        HStack {
                            Button(action: {
                                beniHatirla.toggle()
                            }) {
                                HStack(spacing: 8) {
                                    Image(systemName: beniHatirla ? "checkmark.square.fill" : "square")
                                        .foregroundColor(beniHatirla ? .blue : .gray)
                                        .font(.system(size: 18))
                                    
                                    Text("Oturumu sürekli açık tut")
                                        .font(.footnote)
                                        .foregroundColor(.gray)
                                }
                            }
                            Spacer() // Sola yaslamak için
                        }
                        .padding(.horizontal, 5)
                        
                        // Hata Mesajı Alanı
                        if !errorMessage.isEmpty {
                            Text(errorMessage)
                                .foregroundColor(.red)
                                .font(.footnote)
                                .multilineTextAlignment(.center)
                        }
                        
                        // Giriş Butonu
                        Button(action: {
                            girisYap()
                        }) {
                            Text("Giriş Yap")
                                .font(.headline)
                                .frame(maxWidth: .infinity)
                                .padding()
                                .background(Color.blue)
                                .foregroundColor(.white)
                                .cornerRadius(10)
                        }
                    }
                    .padding(.horizontal, 30)
                    .padding(.top, 20)
                    
                    // --- AYIRICI ÇİZGİ ---
                    HStack {
                        VStack { Divider() }
                        Text("veya")
                            .font(.footnote)
                            .foregroundColor(.gray)
                        VStack { Divider() }
                    }
                    .padding(.horizontal, 30)
                    .padding(.vertical, 20)
                    
                    // --- SOSYAL GİRİŞ BUTONLARI ---
                    VStack(spacing: 15) {
                        SignInWithAppleButton(.signIn) { request in
                            request.requestedScopes = [.fullName, .email]
                        } onCompletion: { result in
                            // Apple Giriş Kodları
                        }
                        .frame(height: 50)
                        .cornerRadius(10)
                        
                        Button(action: {
                            // Microsoft Giriş
                        }) {
                            HStack {
                                Image("MicrosoftLogo2")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 20, height: 20)
                                Text("Microsoft ile devam et")
                                    .font(.headline)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.white)
                            .foregroundColor(.black)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            )
                        }
                        
                        Button(action: {
                            // Google Giriş
                        }) {
                            HStack {
                                Text("G")
                                    .font(.system(size: 20, weight: .bold))
                                    .foregroundColor(.blue)
                                Text("Google ile devam et")
                                    .font(.headline)
                            }
                            .frame(maxWidth: .infinity)
                            .padding()
                            .background(Color.white)
                            .foregroundColor(.black)
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            )
                        }
                    }
                    .padding(.horizontal, 30)
                    
                    Spacer(minLength: 30)
                    
                    // Kayıt Sayfasına Geçiş Linki
                    NavigationLink(destination: RegisterPage_()) {
                        HStack(spacing: 4) {
                            Text("Hesabın yok mu?")
                                .foregroundColor(.gray)
                            Text("Kayıt Ol")
                                .fontWeight(.bold)
                                .foregroundColor(.blue)
                        }
                    }
                    .padding(.bottom, 20)
                }
            }
        }
    }
    
    // --- ⚙️ FIREBASE GİRİŞ FONKSİYONU ---
    func girisYap() {
        guard !email.isEmpty, !password.isEmpty else {
            errorMessage = "Lütfen e-posta ve şifrenizi girin."
            return
        }
        
        Auth.auth().signIn(withEmail: email, password: password) { authResult, error in
            if let error = error {
                errorMessage = error.localizedDescription
                print("Giriş Başarısız: \(error.localizedDescription)")
            } else {
                errorMessage = ""
                print("Giriş Başarılı! Hatırla Seçimi: \(beniHatirla)")
            }
        }
    }
}

#Preview {
    LoginPage()
}
