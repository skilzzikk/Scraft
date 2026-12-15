import SwiftUI
import WebKit

struct WebImportView: View {
    let title: String
    @State var urlString: String
    let onUseURL: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var currentURL: String = ""

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "link")
                        .foregroundColor(.scraftMuted)
                    TextField("URL", text: $urlString, onCommit: {
                        currentURL = urlString
                    })
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 13))
                    Button("Go") { currentURL = urlString }
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.black)
                }
                .padding(10)
                .background(Color.scraftSurface)
                .overlay(Rectangle().frame(height: 1).foregroundColor(.scraftLine), alignment: .bottom)

                WebView(urlString: $currentURL)
                    .onAppear { currentURL = urlString }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }.foregroundColor(.black)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Использовать ссылку") {
                        let v = currentURL.isEmpty ? urlString : currentURL
                        onUseURL(v)
                        dismiss()
                    }
                    .foregroundColor(.black)
                }
            }
        }
    }
}

struct WebView: UIViewRepresentable {
    @Binding var urlString: String

    func makeUIView(context: Context) -> WKWebView {
        let web = WKWebView()
        web.navigationDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        load(urlString, in: web)
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        if let current = uiView.url?.absoluteString, current == urlString { return }
        load(urlString, in: uiView)
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    private func load(_ string: String, in web: WKWebView) {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), !trimmed.isEmpty else { return }
        if web.url?.absoluteString == trimmed { return }
        web.load(URLRequest(url: url))
    }

    class Coordinator: NSObject, WKNavigationDelegate {
        let parent: WebView
        init(_ parent: WebView) { self.parent = parent }
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            if let url = webView.url?.absoluteString {
                DispatchQueue.main.async { self.parent.urlString = url }
            }
        }
    }
}
