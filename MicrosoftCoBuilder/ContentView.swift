import SwiftUI
import FirebaseAuth

struct ContentView: View {
    @State private var isLoading = true
    @State private var isUserLoggedIn = false
    
    var body: some View {
        // Yönlendirme mantığını Group ile kurmak ekranların birbirine karışmasını engeller
        Group {
            if isLoading {
                // --- 1. YÜKLEME EKRANI ---
                VStack {
                    ZStack {
                        VStack(spacing: 10) {
                            HStack {
                                Rectangle().fill(Color.red).frame(width: 50, height: 50)
                                Rectangle().fill(Color.green).frame(width: 50, height: 50)
                            }
                            HStack {
                                Rectangle().fill(Color.blue).frame(width: 50, height: 50)
                                Rectangle().fill(Color.yellow).frame(width: 50, height: 50)
                            }
                        }
                    }
                    Text("Microsoft CoBuilder Loading...")
                        .font(Font.system(size: 20, weight: .bold, design: .rounded))
                        .padding(.top, 20)
                    
                    ProgressView().scaleEffect(1.5).padding(20)
                }
            } else if isUserLoggedIn {
                // --- 2. ANA SAYFA (SEKMELER) ---
                MainTabView()
            } else {
                // --- 3. GİRİŞ YAP EKRANI ---
                LoginPage()
            }
        }
        .onAppear {
            // ✨ SİHİRLİ DİNLEYİCİ: Uygulama açıldığı an Firebase'i dinlemeye başlar
            Auth.auth().addStateDidChangeListener { auth, user in
                if user != nil {
                    // Kullanıcı varsa anında Ana Sayfaya geçir
                    isUserLoggedIn = true
                } else {
                    // Kullanıcı yoksa Giriş ekranına at
                    isUserLoggedIn = false
                }
            }
            
            // Sadece ilk açılışta yükleme animasyonunu 2.5 saniye göster ve kapat
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) {
                withAnimation(.easeInOut) {
                    isLoading = false
                }
            }
        }
    }
}

#Preview {
    ContentView()
}
