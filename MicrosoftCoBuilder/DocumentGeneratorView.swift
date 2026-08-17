//
//  DocumentGeneratorView.swift
//  APIClient.swift'i kullanan örnek uçtan uca ekran.
//

import SwiftUI

struct DocumentGeneratorView: View {
    // Backend'in çalıştığı adres:
    //  - Simülatörde test: http://127.0.0.1:8000
    //  - Gerçek cihazda test: Mac'inin yerel ağ IP'si, örn. http://192.168.1.23:8000
    //    (Terminal'de `ipconfig getifaddr en0` ile Mac'inin IP'sini öğrenebilirsin)
    private let client = APIClient(baseURL: URL(string: "http://127.0.0.1:8000")!)

    @State private var prompt: String = ""
    @State private var selectedFormat: OutputFormat = .pdf
    @State private var stageText: String = ""
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var generatedFileURL: URL?
    @State private var showShareSheet = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Belge İsteği") {
                    TextField("Örn: şirketim için bir e-fatura oluştur, alıcı: ABC Ltd, tutar: 5000 TL", text: $prompt, axis: .vertical)
                        .lineLimit(3...6)

                    Picker("Çıktı Formatı", selection: $selectedFormat) {
                        Text("PDF").tag(OutputFormat.pdf)
                        Text("Word (DOCX)").tag(OutputFormat.docx)
                        Text("Excel (XLSX)").tag(OutputFormat.xlsx)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Button {
                        Task { await generate() }
                    } label: {
                        if isGenerating {
                            HStack {
                                ProgressView()
                                Text(stageText.isEmpty ? "Hazırlanıyor..." : stageText)
                            }
                        } else {
                            Text("Belgeyi Oluştur")
                        }
                    }
                    .disabled(prompt.trimmingCharacters(in: .whitespaces).isEmpty || isGenerating)
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .foregroundStyle(.red)
                    }
                }

                if generatedFileURL != nil {
                    Section {
                        Button("Belgeyi Paylaş / Kaydet") {
                            showShareSheet = true
                        }
                    }
                }
            }
            .navigationTitle("Belge Üretim Asistanı")
            .sheet(isPresented: $showShareSheet) {
                if let generatedFileURL {
                    ShareSheet(items: [generatedFileURL])
                }
            }
        }
    }

    private func generate() async {
        isGenerating = true
        errorMessage = nil
        generatedFileURL = nil
        stageText = ""

        do {
            // 1) Üretimi başlat
            let job = try await client.generateDocument(
                prompt: prompt,
                format: selectedFormat,
                userId: "user_123"   // gerçek uygulamada cihaz/kullanıcı kimliğiyle değiştir
            )

            // 2) Durumu tamamlanana kadar takip et (stage bilgisini ekrana yansıt)
            let status = try await client.pollUntilDone(jobId: job.jobId) { stage in
                Task { @MainActor in
                    stageText = stageDisplayName(stage)
                }
            }

            // 3) Dosyayı indir
            let fileURL = try await client.downloadFile(
                jobId: job.jobId,
                belgeTipi: status.belgeTipi ?? "belge",
                format: selectedFormat
            )
            generatedFileURL = fileURL

        } catch {
            errorMessage = error.localizedDescription
        }

        isGenerating = false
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
}

// MARK: - Paylaşım sayfası (UIActivityViewController wrapper)

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    DocumentGeneratorView()
}
