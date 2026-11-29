import SwiftUI
import AppKit

final class RenewalModel: ObservableObject {
    @Published var busy = false
    @Published var status = "正在读取状态…"
    @Published var message = ""
    @Published var confirmEnable = false
    @Published var confirmRefresh = false

    func perform(_ operation: String) {
        guard !busy else { return }
        busy = true
        if operation != "status" { message = "" }
        DispatchQueue.global(qos: .userInitiated).async {
            let outcome = self.process(operation)
            let state = operation == "status" ? outcome : self.process("status")
            DispatchQueue.main.async {
                self.status = state
                if operation != "status" { self.message = outcome }
                self.busy = false
            }
        }
    }

    private func process(_ operation: String) -> String {
        guard let script = Bundle.main.url(forResource: "renewal", withExtension: "py") else {
            return "找不到续签组件。"
        }
        let cmd = Process()
        let pipe = Pipe()
        cmd.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
        cmd.arguments = [script.path, operation]
        cmd.standardOutput = pipe
        cmd.standardError = pipe
        do {
            try cmd.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            cmd.waitUntilExit()
            return String(decoding: data, as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return "无法启动续签组件。"
        }
    }
}

struct RenewalPanel: View {
    @StateObject private var m = RenewalModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Label("RoadDial 续签助手", systemImage: "signature")
                .font(.system(size: 25, weight: .semibold))
            Text("通过局域网更新已配对 iPhone 上的 RoadDial。不会卸载 App，也不会读取或重建 Tesla 只读钥匙。")
                .foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Text(m.status).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                if !m.message.isEmpty { Text(m.message).font(.callout).textSelection(.enabled) }
                if m.busy { ProgressView().controlSize(.small) }
            }
            .padding(14)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 12))
            HStack {
                Button("检查无线连接") { m.perform("check") }
                Button("立即续签…") { m.confirmRefresh = true }.buttonStyle(.borderedProminent)
                Button("重新读取状态") { m.perform("status") }
            }.disabled(m.busy)
            Divider()
            HStack {
                Button("启用自动续签…") { m.confirmEnable = true }
                Button("停用自动续签") { m.perform("disable") }
            }.disabled(m.busy)
            Text("Mac 需保持登录并在局域网内能找到 iPhone。只在到期前 24 小时内尝试续签。若 macOS 要求授权使用开发私钥，仍需你操作。")
                .font(.callout).foregroundStyle(.secondary)
        }
        .padding(24).frame(width: 555).fixedSize(horizontal: true, vertical: true)
        .task { m.perform("status") }
        .confirmationDialog("启用 RoadDial 自动续签？", isPresented: $m.confirmEnable) {
            Button("启用") { m.perform("enable") }
        } message: { Text("登录后在后台检查。不符合签名身份或钥匙串访问组时不会安装。") }
        .confirmationDialog("现在续签 RoadDial？", isPresented: $m.confirmRefresh) {
            Button("签名并覆盖安装") { m.perform("refresh") }
        } message: { Text("仅将签名有效期更长、应用身份一致的原版本覆盖安装到已配对设备。") }
    }
}

@main struct RoadDialRenewalApp: App {
    var body: some Scene {
        WindowGroup("RoadDial 续签助手") { RenewalPanel() }
            .windowResizability(.contentSize)
    }
}
