import SwiftUI
import FirebaseCore // ⚡️ Firebase'in çekirdeğini içeri alıyoruz

@main
struct MicrosoftCoBuilderApp: App {
    
    // ✨ UYGULAMA AÇILIRKEN İLK BURASI ÇALIŞIR
    init() {
        // Firebase veritabanını ve Auth sistemini uyandırır
        FirebaseApp.configure()
    }
    
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
