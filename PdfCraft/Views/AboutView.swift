import SwiftUI

struct AboutView: View {
    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Laidfolio")
                        .font(.title2.bold())
                    Text("Version \(versionText)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("Read PDFs on this iPhone or iPad. Files stay on the device. There is no account and nothing is uploaded.")
                        .font(.body)
                }
                .padding(.vertical, 4)
            }

            Section("This build") {
                LabeledContent("Reading", value: "Scroll, zoom, links, text selection")
                LabeledContent("Find", value: "In the open document")
                LabeledContent("Library", value: "Recent and starred")
                LabeledContent("Renderer", value: RustEngineBridge.rendererName)
            }

            Section("Not in this build yet") {
                Text("Comments, forms, signatures, editing text, organizing pages, scan, compress, and the Rust engine from the Android app.")
                    .foregroundStyle(.secondary)
            }

            Section("Upstream") {
                Text("The Android app and its Rust engine are separate open-source projects. This iOS app is a new SwiftUI reader, not a copy of the Kotlin code.")
                    .foregroundStyle(.secondary)
                if let android = URL(string: RustEngineBridge.upstreamRepository) {
                    Link("PdfCraft for Android", destination: android)
                }
                if let engine = URL(string: RustEngineBridge.engineRepository) {
                    Link("PdfCraft engine", destination: engine)
                }
            }

            Section("License") {
                Text("The Swift code in this project is MIT. PdfCraft for Android is MIT or Apache-2.0. PDFKit is part of iOS. This app is not affiliated with Adobe. Acrobat is a trademark of Adobe Inc.")
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var versionText: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.1.0"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
        return "\(short) (\(build))"
    }
}
