import Foundation
import UIKit
import PDFKit

class BelgeUretici {
    static let shared = BelgeUretici()
    
    // Metni alır ve istenen formatta fiziksel bir dosya oluşturup, dosyanın cihazdaki yolunu (URL) geri döndürür.
    func dosyaOlustur(metin: String, format: String) -> URL? {
        // Cihazın geçici klasörüne benzersiz bir dosya adı oluşturuyoruz
        let dosyaAdi = "CoBuilder_\(UUID().uuidString.prefix(5))"
        let geciciKlasor = FileManager.default.temporaryDirectory
        
        switch format {
        case "PDF":
            let pdfURL = geciciKlasor.appendingPathComponent("\(dosyaAdi).pdf")
            // A4 boyutlarında bir PDF tuvali açıyoruz
            let format = UIGraphicsPDFRendererFormat()
            let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595.2, height: 841.8), format: format)
            
            do {
                try renderer.writePDF(to: pdfURL) { context in
                    context.beginPage()
                    let attributes: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 14)
                    ]
                    // Metni PDF'in içine çiziyoruz (Ölçeklendirilmiş basit çizim)
                    metin.draw(in: CGRect(x: 40, y: 40, width: 515, height: 760), withAttributes: attributes)
                }
                return pdfURL
            } catch {
                print("PDF Oluşturma Hatası: \(error)")
                return nil
            }
            
        case "Word":
            // iOS'ta Word için en stabil çıktı Zengin Metin Formatıdır (.rtf). MS Word bunu doğal olarak açar.
            let wordURL = geciciKlasor.appendingPathComponent("\(dosyaAdi).rtf")
            do {
                let attributedString = NSAttributedString(string: metin, attributes: [.font: UIFont.systemFont(ofSize: 12)])
                let rtfData = try attributedString.data(from: NSRange(location: 0, length: attributedString.length), documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
                try rtfData.write(to: wordURL)
                return wordURL
            } catch {
                print("Word Oluşturma Hatası: \(error)")
                return nil
            }
            
        case "Excel":
            // Excel için en temiz ve hızlı çıktı Virgülle Ayrılmış Değerler (.csv) formatıdır.
            let excelURL = geciciKlasor.appendingPathComponent("\(dosyaAdi).csv")
            do {
                try metin.write(to: excelURL, atomically: true, encoding: .utf8)
                return excelURL
            } catch {
                print("Excel Oluşturma Hatası: \(error)")
                return nil
            }
            
        default:
            return nil
        }
    }
}
