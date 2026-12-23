import SwiftUI
import VisionKit

struct PairStation: View {
    let origin: URL
    let submit: (Enrollment) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var payload = ""
    @State private var password = ""
    @State private var error: String?
    @State private var scanning = false

    var body: some View {
        NavigationStack {
            Form {
                if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                    Button("扫描工作站二维码", systemImage: "qrcode.viewfinder") { scanning = true }
                }
                Section {
                    SecureField(NSLocalizedString("六位配对码或二维码内容", comment: ""), text: $payload)
                    if !payload.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("{") {
                        SecureField(NSLocalizedString("一次性 PSK", comment: ""), text: $password)
                    }
                } footer: {
                    Text("在工作站生成配对码。一次性密钥只用于本机握手。")
                }
                .autocorrectionDisabled().textInputAutocapitalization(.never).privacySensitive()
                if let error { Text(error).foregroundStyle(.red) }
                Button("验证并连接") {
                    do {
                        submit(try Enrollment(payload: payload, password: password, origin: origin))
                        dismiss()
                    } catch RelayFailure.origin {
                        error = NSLocalizedString("二维码中的中继与当前账号不一致。", comment: "")
                    } catch { self.error = NSLocalizedString("请检查配对码和一次性密钥，或重新扫码。", comment: "") }
                }.disabled(payload.isEmpty)
            }
            .navigationTitle("配对工作站").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
            }
            .sheet(isPresented: $scanning) {
                NavigationStack {
                    QRScanner { result in
                        if let result { payload = result; error = nil }
                        else { error = NSLocalizedString("无法使用相机，请允许相机访问或手动输入。", comment: "") }
                        scanning = false
                    }
                    .toolbar { Button("取消") { scanning = false } }
                }
            }
        }
    }
}

private struct QRScanner: UIViewControllerRepresentable {
    let result: (String?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(result) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])])
        scanner.delegate = context.coordinator
        Task { @MainActor in
            do { try scanner.startScanning() } catch { result(nil) }
        }
        return scanner
    }

    func updateUIViewController(_ scanner: DataScannerViewController, context: Context) {}

    @MainActor final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let result: (String?) -> Void
        init(_ result: @escaping (String?) -> Void) { self.result = result }

        func dataScanner(_ scanner: DataScannerViewController, didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for case .barcode(let barcode) in addedItems {
                if let text = barcode.payloadStringValue {
                    scanner.stopScanning()
                    result(text)
                    return
                }
            }
        }
    }
}
