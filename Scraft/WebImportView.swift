import SwiftUI
import WebKit

struct WebImportView: View {
    let title: String
    @State var urlString: String
    let onUseURL: (String) -> Void
    let onImportPage: ((String, String) -> Void)? // (url, htmlOrText)
    @Environment(\.dismiss) private var dismiss
    @State private var currentURL: String = ""
    @State private var webViewRef: WKWebView? = nil
    @State private var isExtracting = false

    init(title: String, urlString: String, onUseURL: @escaping (String) -> Void, onImportPage: ((String, String) -> Void)? = nil) {
        self.title = title
        self._urlString = State(initialValue: urlString)
        self.onUseURL = onUseURL
        self.onImportPage = onImportPage
    }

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

                WebView(urlString: $currentURL, webViewRef: $webViewRef)
                    .onAppear { currentURL = urlString }

                if let onImportPage {
                    VStack(spacing: 8) {
                        Text("Войдите в аккаунт, откройте нужную страницу (расписание/ДЗ), затем нажмите кнопку ниже.")
                            .font(.system(size: 12))
                            .foregroundColor(.scraftMuted)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 10) {
                            ScraftGhostButton("Использовать ссылку", systemImage: "link") {
                                let v = currentURL.isEmpty ? urlString : currentURL
                                onUseURL(v)
                                dismiss()
                            }
                            ScraftPrimaryButton(isExtracting ? "Импорт..." : "Взять с этой страницы", systemImage: "square.and.arrow.down") {
                                extractAndImport(onImportPage: onImportPage)
                            }
                            .disabled(isExtracting)
                        }
                    }
                    .padding(12)
                    .background(Color.scraftBackground)
                    .overlay(Rectangle().frame(height: 1).foregroundColor(.scraftLine), alignment: .top)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Закрыть") { dismiss() }.foregroundColor(.scraftInk).foregroundColor(.black)
                }
                if onImportPage == nil {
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

    private func extractAndImport(onImportPage: @escaping (String, String) -> Void) {
        guard let web = webViewRef else { return }
        isExtracting = true
        let js = """
        (function() {
            function textOf(el) { return (el.innerText || el.textContent || '').trim(); }
            var url = location.href;
            var bodyText = textOf(document.body).slice(0, 200000);
            var html = document.documentElement.outerHTML.slice(0, 300000);
            // Try to capture JSON blobs from common app roots
            var jsonCandidates = [];
            document.querySelectorAll('script[type="application/json"], script#__NEXT_DATA__').forEach(function(s){
                var t=(s.textContent||'').trim(); if(t.length>2 && t.length<500000) jsonCandidates.push(t);
            });
            // also try window globals commonly used by school.mos.ru
            try {
                var g = {};
                ['__INITIAL_STATE__','__NEXT_DATA__','initialState','APP_INITIAL_STATE'].forEach(function(k){ if(window[k]) g[k]=window[k]; });
                if(Object.keys(g).length) jsonCandidates.push(JSON.stringify(g));
            } catch(e) {}
            return JSON.stringify({url:url, text:bodyText, html:html, json:jsonCandidates});
        })();
        """
        web.evaluateJavaScript(js) { result, _ in
            DispatchQueue.main.async {
                isExtracting = false
                let payload = (result as? String) ?? ""
                let v = web.url?.absoluteString ?? (currentURL.isEmpty ? urlString : currentURL)
                onImportPage(v, payload)
            }
        }
    }
}

struct WebView: UIViewRepresentable {
    @Binding var urlString: String
    @Binding var webViewRef: WKWebView?

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        let web = WKWebView(frame: .zero, configuration: config)
        web.navigationDelegate = context.coordinator
        web.allowsBackForwardNavigationGestures = true
        load(urlString, in: web)
        DispatchQueue.main.async { self.webViewRef = web }
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {
        DispatchQueue.main.async { if self.webViewRef !== uiView { self.webViewRef = uiView } }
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
