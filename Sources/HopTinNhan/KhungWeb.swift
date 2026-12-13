import AppKit
import WebKit

/// Bọc một WKWebView cho một tài khoản: kho cookie riêng, mở liên kết ngoài bằng trình duyệt,
/// tải tệp về ~/Downloads, chọn tệp để gửi, đếm tin chưa đọc từ tiêu đề trang.
final class KhungWeb: NSObject, WKNavigationDelegate, WKUIDelegate, WKDownloadDelegate {
    let taiKhoan: TaiKhoan
    let webView: WKWebView
    /// Gọi khi số tin chưa đọc đổi.
    var khiDoiChuaDoc: ((Int) -> Void)?
    private(set) var chuaDoc = 0
    private var theoDoiTieuDe: NSKeyValueObservation?
    private var cuaSoPhu: [NSWindow] = []

    init(taiKhoan: TaiKhoan) {
        self.taiKhoan = taiKhoan

        let cauHinh = WKWebViewConfiguration()
        // Lõi của việc tách nick: mỗi tài khoản một kho dữ liệu (cookie, localStorage, IndexedDB) riêng.
        cauHinh.websiteDataStore = WKWebsiteDataStore(forIdentifier: taiKhoan.khoDuLieu)
        // Khai báo như Safari thật; thiếu đoạn này nhiều trang coi đây là trình duyệt lạ.
        cauHinh.applicationNameForUserAgent = "Version/26.0 Safari/605.1.15"
        cauHinh.preferences.isElementFullscreenEnabled = true
        if taiKhoan.dichVu == .teams {
            // Nút "Sign in" của Teams mở cửa sổ đăng nhập bằng window.open sau một bước chờ, không còn
            // nằm trong cú bấm của người dùng. Mặc định WebKit trên macOS chặn kiểu mở này nên bấm không ra gì.
            cauHinh.preferences.javaScriptCanOpenWindowsAutomatically = true
            // Teams gia hạn phiên bằng khung ẩn trỏ về login.microsoftonline.com, cần cookie bên thứ ba.
            // WebKit chặn cookie đó (chống theo dõi chéo trang) nên hết hạn là đòi đăng nhập lại.
            // Tắt riêng cho kho dữ liệu của Teams, bằng hàm nội bộ của WebKit; không có thì bỏ qua.
            let kho = cauHinh.websiteDataStore
            let sel = NSSelectorFromString("_setResourceLoadStatisticsEnabled:")
            if kho.responds(to: sel) {
                typealias Ham = @convention(c) (AnyObject, Selector, Bool) -> Void
                unsafeBitCast(kho.method(for: sel), to: Ham.self)(kho, sel, false)
                ghiNhatKy("Teams \(taiKhoan.ten): đã tắt chặn cookie chéo trang")
            } else {
                ghiNhatKy("Teams \(taiKhoan.ten): WebKit không có hàm tắt chặn cookie chéo trang")
            }
        }

        webView = WKWebView(frame: .zero, configuration: cauHinh)
        webView.allowsBackForwardNavigationGestures = false
        webView.allowsMagnification = true
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        theoDoiTieuDe = webView.observe(\.title, options: [.new]) { [weak self] wv, _ in
            self?.capNhatChuaDoc(tuTieuDe: wv.title ?? "")
        }
        webView.load(URLRequest(url: taiKhoan.dichVu.diaChi))
    }

    /// Zalo web chỉ cho một nơi dùng tại một lúc và tự khóa khi khung bị ẩn lâu, rồi hiện hộp
    /// "Nhấn kích hoạt để sử dụng trên Tab này". Khi người dùng chọn lại mục này thì bấm hộ nút đó.
    /// Chỉ làm lúc người dùng chủ động chọn mục, không tự bấm ngầm, để hai nơi không giành nhau liên tục.
    func kichHoatLaiNeuCan() {
        guard taiKhoan.dichVu == .zalo else { return }
        let js = """
        (function () {
          const ds = [...document.querySelectorAll('button, [role=button], a, div, span')]
            .filter(e => (e.innerText || '').trim() === 'Kích hoạt');
          if (!ds.length) return false;
          ds[ds.length - 1].click();
          return true;
        })()
        """
        let ten = taiKhoan.ten
        for tre in [0.3, 1.5, 4.0] {
            DispatchQueue.main.asyncAfter(deadline: .now() + tre) { [weak self] in
                guard let self, !self.webView.isHidden else { return }
                self.webView.evaluateJavaScript(js) { kq, _ in
                    if kq as? Bool == true { ghiNhatKy("tự bấm Kích hoạt cho \(ten)") }
                }
            }
        }
    }

    func taiLai() { webView.reload() }
    func veTrangChu() { webView.load(URLRequest(url: taiKhoan.dichVu.diaChi)) }

    // MARK: Tin chưa đọc

    /// Các trang chat ghi số tin chưa đọc ở đầu tiêu đề, dạng "(3) Zalo". Chỉ đọc tiêu đề,
    /// không đọc nội dung trang.
    static func soChuaDoc(tuTieuDe tieuDe: String) -> Int {
        guard let r = tieuDe.range(of: #"^\((\d+)\+?\)"#, options: .regularExpression) else { return 0 }
        return Int(tieuDe[r].filter(\.isNumber)) ?? 0
    }

    private func capNhatChuaDoc(tuTieuDe tieuDe: String) {
        let so = Self.soChuaDoc(tuTieuDe: tieuDe)
        if so != chuaDoc {
            chuaDoc = so
            khiDoiChuaDoc?(so)
        }
    }

    // MARK: Điều hướng

    func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        if action.shouldPerformDownload { decisionHandler(.download); return }
        // Liên kết người dùng bấm, trỏ ra ngoài dịch vụ: mở bằng trình duyệt mặc định.
        if action.navigationType == .linkActivated, action.targetFrame?.isMainFrame == true,
           !taiKhoan.dichVu.laNoiBo(action.request.url), let url = action.request.url {
            NSWorkspace.shared.open(url)
            decisionHandler(.cancel)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, decidePolicyFor response: WKNavigationResponse,
                 decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        decisionHandler(response.canShowMIMEType ? .allow : .download)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = self
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        let e = error as NSError
        guard e.code != NSURLErrorCancelled else { return }
        ghiNhatKy("\(taiKhoan.ten) nạp trang lỗi \(e.domain) \(e.code)")
    }

    /// Trang web có thể chết (hết bộ nhớ); tự nạp lại thay vì để khung trắng.
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        webView.reload()
    }

    // MARK: Cửa sổ bật lên (window.open, target=_blank)

    func webView(_ webView: WKWebView, createWebViewWith cauHinh: WKWebViewConfiguration,
                 for action: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        let url = action.request.url
        ghiNhatKy("cửa sổ bật lên của \(taiKhoan.ten): \(url?.host ?? "trống")")
        // Liên kết ngoài: trình duyệt mặc định.
        if let url, url.scheme?.hasPrefix("http") == true, !taiKhoan.dichVu.laNoiBo(url) {
            NSWorkspace.shared.open(url)
            return nil
        }
        // Trang nội bộ (xem ảnh, xác minh đăng nhập...): cửa sổ phụ dùng chung kho cookie.
        // Phải dùng đúng `cauHinh` WebKit đưa vào thì window.opener mới nối được.
        let wv = WKWebView(frame: NSRect(x: 0, y: 0, width: 900, height: 700), configuration: cauHinh)
        wv.navigationDelegate = self
        wv.uiDelegate = self
        let cs = NSWindow(contentRect: wv.frame, styleMask: [.titled, .closable, .resizable, .miniaturizable],
                          backing: .buffered, defer: false)
        cs.title = taiKhoan.ten
        cs.contentView = wv
        cs.isReleasedWhenClosed = false
        cs.center()
        cs.makeKeyAndOrderFront(nil)
        cuaSoPhu.append(cs)
        return wv
    }

    func webViewDidClose(_ webView: WKWebView) {
        if let cs = cuaSoPhu.first(where: { $0.contentView === webView }) {
            cs.close()
            cuaSoPhu.removeAll { $0 === cs }
        }
    }

    // MARK: Hộp thoại của trang

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        let a = NSAlert()
        a.messageText = taiKhoan.ten
        a.informativeText = message
        a.runModal()
        completionHandler()
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        let a = NSAlert()
        a.messageText = taiKhoan.ten
        a.informativeText = message
        a.addButton(withTitle: "OK")
        a.addButton(withTitle: "Hủy")
        completionHandler(a.runModal() == .alertFirstButtonReturn)
    }

    /// Chọn tệp để gửi.
    func webView(_ webView: WKWebView, runOpenPanelWith parameters: WKOpenPanelParameters,
                 initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping ([URL]?) -> Void) {
        let p = NSOpenPanel()
        p.allowsMultipleSelection = parameters.allowsMultipleSelection
        p.canChooseDirectories = parameters.allowsDirectories
        p.canChooseFiles = true
        completionHandler(p.runModal() == .OK ? p.urls : nil)
    }

    /// Micro, camera: để macOS hỏi người dùng.
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType,
                 decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(.prompt)
    }

    // MARK: Tải tệp

    func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                  suggestedFilename: String, completionHandler: @escaping (URL?) -> Void) {
        let thuMuc = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        let goc = (suggestedFilename as NSString)
        var dich = thuMuc.appendingPathComponent(suggestedFilename)
        var n = 1
        while FileManager.default.fileExists(atPath: dich.path) {
            let ten = goc.pathExtension.isEmpty
                ? "\(goc.deletingPathExtension) (\(n))"
                : "\(goc.deletingPathExtension) (\(n)).\(goc.pathExtension)"
            dich = thuMuc.appendingPathComponent(ten)
            n += 1
        }
        completionHandler(dich)
    }

    func downloadDidFinish(_ download: WKDownload) {
        NSSound(named: "Glass")?.play()
    }

    func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) {
        let a = NSAlert()
        a.messageText = "Tải tệp không thành công"
        a.informativeText = error.localizedDescription
        a.runModal()
    }
}
