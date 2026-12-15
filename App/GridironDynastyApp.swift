import SwiftUI
import UIKit
import WebKit

@main
struct GridironDynastyApp: App {
    var body: some Scene {
        WindowGroup {
            GameView()
                .ignoresSafeArea()
                .background(Color(red: 11 / 255, green: 16 / 255, blue: 22 / 255).ignoresSafeArea())
                .preferredColorScheme(.dark)
        }
    }
}

/// Hosts the game (Web/index.html, bundled with the app) in a full-screen WKWebView.
struct GameView: UIViewRepresentable {
    func makeCoordinator() -> GameBridge { GameBridge() }

    func makeUIView(context: Context) -> WKWebView {
        let bridge = context.coordinator
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.setURLSchemeHandler(LocalFiles(root: GameBridge.webRoot), forURLScheme: GameBridge.scheme)

        let controller = WKUserContentController()
        controller.addUserScript(WKUserScript(source: bridge.bootScript(), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        for name in ["save", "clear", "haptic", "share"] { controller.add(bridge, name: name) }
        config.userContentController = controller

        let web = WKWebView(frame: .zero, configuration: config)
        web.isOpaque = false
        web.backgroundColor = UIColor(red: 11 / 255, green: 16 / 255, blue: 22 / 255, alpha: 1)
        web.scrollView.backgroundColor = web.backgroundColor
        web.scrollView.contentInsetAdjustmentBehavior = .never
        web.allowsBackForwardNavigationGestures = false
        web.allowsLinkPreview = false
        if #available(iOS 16.4, *) { web.isInspectable = true }
        bridge.webView = web
        web.load(URLRequest(url: URL(string: "\(GameBridge.scheme)://localhost/index.html")!))
        return web
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

/// Talks to the game: mirrors the save to a file in Documents, plays haptics, shares save codes.
final class GameBridge: NSObject, WKScriptMessageHandler {
    static let scheme = "gridiron"
    static let saveKey = "gridiron_dynasty_save_v4"
    static var webRoot: URL { Bundle.main.url(forResource: "Web", withExtension: nil) ?? Bundle.main.bundleURL }

    weak var webView: WKWebView?
    private let ioQueue = DispatchQueue(label: "gridiron.save", qos: .utility)
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notify = UINotificationFeedbackGenerator()

    private var saveURL: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return docs.appendingPathComponent("gridiron-save.json")
    }

    /// Runs before the game's own scripts. Restores the backup save if WebKit storage was wiped,
    /// then forwards every save to the app (debounced) and adds a light haptic to taps.
    func bootScript() -> String {
        var restore = "null"
        if let data = try? Data(contentsOf: saveURL), !data.isEmpty {
            restore = "\"" + data.base64EncodedString() + "\""
        }
        return """
        (function () {
          var KEY = '\(GameBridge.saveKey)';
          var backup = \(restore);
          try {
            if (backup && !localStorage.getItem(KEY)) {
              var bytes = Uint8Array.from(atob(backup), function (c) { return c.charCodeAt(0); });
              localStorage.setItem(KEY, new TextDecoder().decode(bytes));
            }
          } catch (e) {}
          var post = function (name, value) { try { window.webkit.messageHandlers[name].postMessage(value); } catch (e) {} };
          var pending = null, timer = null;
          var flush = function () { if (pending !== null) { post('save', pending); pending = null; } };
          var set = Storage.prototype.setItem, remove = Storage.prototype.removeItem;
          Storage.prototype.setItem = function (k, v) {
            set.apply(this, arguments);
            if (k === KEY) { pending = String(v); clearTimeout(timer); timer = setTimeout(flush, 1200); }
          };
          Storage.prototype.removeItem = function (k) {
            remove.apply(this, arguments);
            if (k === KEY) { pending = null; clearTimeout(timer); post('clear', ''); }
          };
          document.addEventListener('visibilitychange', function () { if (document.hidden) flush(); });
          window.addEventListener('pagehide', flush);
          document.addEventListener('click', function (e) {
            var el = e.target && e.target.closest ? e.target.closest('button,[data-a]') : null;
            if (el && !el.disabled) post('haptic', /^(pcall|qoff|qdef|play|trun|prun|endgame|simend)$/.test(el.getAttribute('data-a') || '') ? 'heavy' : 'light');
          }, true);
          window.GRIDIRON_APP = true;
        })();
        """
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        switch message.name {
        case "save":
            guard let text = message.body as? String, let data = text.data(using: .utf8) else { return }
            let url = saveURL
            ioQueue.async { try? data.write(to: url, options: .atomic) }
        case "clear":
            let url = saveURL
            ioQueue.async { try? FileManager.default.removeItem(at: url) }
        case "haptic":
            switch (message.body as? String) ?? "" {
            case "heavy": heavy.impactOccurred(intensity: 0.6)
            case "success": notify.notificationOccurred(.success)
            default: light.impactOccurred(intensity: 0.5)
            }
        case "share":
            guard let code = message.body as? String else { return }
            shareSaveCode(code)
        default:
            break
        }
    }

    /// Writes the save code to a file and opens the share sheet (Save to Files, AirDrop, Notes, Copy).
    private func shareSaveCode(_ code: String) {
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy-MM-dd"
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("Gridiron Dynasty save \(stamp.string(from: Date())).txt")
        try? code.data(using: .utf8)?.write(to: file, options: .atomic)
        DispatchQueue.main.async {
            guard let web = self.webView, let root = web.window?.rootViewController else { return }
            var top = root
            while let presented = top.presentedViewController { top = presented }
            let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
            sheet.popoverPresentationController?.sourceView = web
            sheet.popoverPresentationController?.sourceRect = CGRect(x: web.bounds.midX, y: web.bounds.midY, width: 1, height: 1)
            top.present(sheet, animated: true)
        }
    }
}

/// Serves the bundled Web folder at gridiron://localhost/ so the game has a stable origin
/// (and therefore persistent localStorage) inside the app.
final class LocalFiles: NSObject, WKURLSchemeHandler {
    private let root: URL
    init(root: URL) { self.root = root }

    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
        guard let url = task.request.url else { return }
        var path = url.path
        if path.isEmpty || path == "/" { path = "/index.html" }
        let file = root.appendingPathComponent(String(path.dropFirst()))
        guard file.standardizedFileURL.path.hasPrefix(root.standardizedFileURL.path),
              let data = try? Data(contentsOf: file) else {
            task.didFailWithError(NSError(domain: NSURLErrorDomain, code: NSURLErrorFileDoesNotExist))
            return
        }
        let headers = ["Content-Type": LocalFiles.mime(file.pathExtension), "Content-Length": String(data.count), "Cache-Control": "no-cache"]
        let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: "HTTP/1.1", headerFields: headers)!
        task.didReceive(response)
        task.didReceive(data)
        task.didFinish()
    }

    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}

    static func mime(_ ext: String) -> String {
        switch ext.lowercased() {
        case "html": return "text/html; charset=utf-8"
        case "js": return "text/javascript; charset=utf-8"
        case "css": return "text/css; charset=utf-8"
        case "json", "webmanifest": return "application/json"
        case "png": return "image/png"
        case "svg": return "image/svg+xml"
        default: return "application/octet-stream"
        }
    }
}
