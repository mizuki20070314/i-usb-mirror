import SwiftUI
import ReplayKit

struct ContentView: View {
    @ObservedObject var demoService: DemoStreamService
    @State private var addresses: [NetworkInterfaceAddress] = NetworkInfo.ipv4Addresses()
    @State private var showCopiedAlert = false

    private let extensionBundleID = ContentView.resolveBroadcastExtensionBundleID()

    private static func resolveBroadcastExtensionBundleID() -> String {
        if let plugInsURL = Bundle.main.builtInPlugInsURL,
           let contents = try? FileManager.default.contentsOfDirectory(at: plugInsURL, includingPropertiesForKeys: nil) {
            for url in contents where url.pathExtension == "appex" {
                guard let pluginBundle = Bundle(url: url) else { continue }
                let info = pluginBundle.infoDictionary
                let ext = info?["NSExtension"] as? [String: Any]
                let point = ext?["NSExtensionPointIdentifier"] as? String
                if point == "com.apple.broadcast-services-upload",
                   let bundleID = pluginBundle.bundleIdentifier {
                    return bundleID
                }
            }
        }
        let mainID = Bundle.main.bundleIdentifier ?? "com.example.usbmirror"
        return mainID + ".broadcast"
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    statusCard
                    broadcastCard
                    demoCard
                    addressesCard
                    instructionsCard
                }
                .padding(16)
            }
            .navigationTitle("USB Mirror")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("更新") {
                        addresses = NetworkInfo.ipv4Addresses()
                    }
                }
            }
            .onAppear {
                addresses = NetworkInfo.ipv4Addresses()
            }
        }
        .navigationViewStyle(.stack)
    }

    private var statusCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 8) {
                Label("PCのブラウザでこのアドレスを開きます", systemImage: "display")
                    .font(.headline)
                Text("USBテザリング時のiPhoneは通常 172.20.10.1 です。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Text("http://172.20.10.1:8080")
                        .font(.system(.title3, design: .monospaced))
                        .bold()
                    Spacer()
                }
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var broadcastCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Label("画面配信（ReplayKit Broadcast）", systemImage: "dot.radiowaves.left.and.right")
                    .font(.headline)
                Text("下のボタンからシステムの画面収録ピッカーを開き、「USBMirror」を選んで配信を開始します。配信中もUSBテザリング経由でPCから見られます。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack {
                    BroadcastPickerView(preferredExtension: extensionBundleID)
                        .frame(width: 64, height: 64)
                        .clipped()
                    VStack(alignment: .leading, spacing: 4) {
                        Text("タップして配信を開始 / 停止")
                            .font(.subheadline)
                        Text("ピッカーが出ない場合はコントロールセンターの「画面収録」からUSBMirrorを選択してください。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var demoCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                Label("デモモード（アプリ内テスト配信）", systemImage: "play.rectangle")
                    .font(.headline)
                Text("画面収録を使わず、アプリ内でテスト画像を配信します。CIや動作確認に使えます。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                HStack(spacing: 12) {
                    Button {
                        if demoService.isRunning {
                            demoService.stop()
                        } else {
                            demoService.start()
                        }
                    } label: {
                        Text(demoService.isRunning ? "デモ配信を停止" : "デモ配信を開始")
                            .frame(minWidth: 140)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(demoService.isRunning ? .red : .blue)

                    if demoService.isRunning {
                        Label("配信中", systemImage: "circle.fill")
                            .foregroundStyle(.green)
                            .font(.subheadline)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var addressesCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("この端末のIPv4アドレス", systemImage: "network")
                        .font(.headline)
                    Spacer()
                    Button("再読み込み") {
                        addresses = NetworkInfo.ipv4Addresses()
                    }
                    .font(.caption)
                }
                Text("同じネットワーク上のPCからは、下のURLでもアクセスできます。")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                if addresses.isEmpty {
                    Text("アドレスが見つかりません。")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(addresses) { item in
                        HStack(alignment: .firstTextBaseline) {
                            Text(item.name)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .frame(width: 70, alignment: .leading)
                            Text(item.displayURL)
                                .font(.system(.subheadline, design: .monospaced))
                                .textSelection(.enabled)
                        }
                        Divider()
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var instructionsCard: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Label("使い方（USBでPCに表示）", systemImage: "info.circle")
                    .font(.headline)

                instructionRow(number: "1", text: "iPhoneの「設定」>「インターネット共有」をONにします。")
                instructionRow(number: "2", text: "iPhoneとPCをUSBケーブルで接続します。（WindowsはAppleデバイスアプリ/ iTunesのドライバが必要です）")
                instructionRow(number: "3", text: "このアプリで「デモ配信を開始」または上の配信ボタンから画面収録を開始します。")
                instructionRow(number: "4", text: "PCのブラウザで http://172.20.10.1:8080 を開きます。")

                Text("※ インターネット共有が使えない環境（SIMなし等）では、同じWi-Fiに接続して上に表示されるWi-FiのIPアドレスを開いてください。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func instructionRow(number: String, text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(number)
                .font(.caption.bold())
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor.opacity(0.2)))
            Text(text)
                .font(.subheadline)
        }
    }
}

struct BroadcastPickerView: UIViewRepresentable {
    let preferredExtension: String

    func makeUIView(context: Context) -> RPSystemBroadcastPickerView {
        let picker = RPSystemBroadcastPickerView(frame: CGRect(x: 0, y: 0, width: 64, height: 64))
        picker.preferredExtension = preferredExtension
        picker.showsMicrophoneButton = false
        return picker
    }

    func updateUIView(_ uiView: RPSystemBroadcastPickerView, context: Context) {
        uiView.preferredExtension = preferredExtension
        uiView.showsMicrophoneButton = false
    }
}
