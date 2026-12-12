import AppKit
import ApplicationServices

/// Ghép cửa sổ của một app khác (Zalo PC) phủ khít một vùng màn hình, dùng API Trợ năng.
/// macOS không cho nhúng cửa sổ của tiến trình khác, nên đây là cách "giả nhúng":
/// hai cửa sổ chồng khít lên nhau và di chuyển cùng nhau.
enum GhepCuaSo {
    /// App đã được cấp quyền Trợ năng chưa. `hoi: true` thì macOS hiện hộp thoại dẫn tới Cài đặt.
    static func coQuyen(hoi: Bool) -> Bool {
        let khoa = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        return AXIsProcessTrustedWithOptions([khoa: hoi] as CFDictionary)
    }

    /// Đưa đúng tiến trình Zalo lên trước theo pid. Không dùng thuộc tính Hidden/Frontmost của
    /// Trợ năng: nhiều bản Zalo chung bundle ID nên macOS có thể chuyển lệnh sang nhầm bản khác.
    /// App chính nhường quyền kích hoạt (macOS 14+) rồi kích hoạt Zalo, sau đó nâng cửa sổ chính.
    static func hienVaDuaLen(pid: pid_t) {
        guard let ung = NSRunningApplication(processIdentifier: pid) else { return }
        if ung.isHidden { ung.unhide() }
        NSApp.yieldActivation(to: ung)
        if !ung.activate(from: .current, options: [.activateAllWindows]) {
            ung.activate(options: [.activateAllWindows])
        }
        if coQuyen(hoi: false), let cs = cuaSoChinh(pid: pid) {
            AXUIElementSetAttributeValue(cs, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
            AXUIElementPerformAction(cs, kAXRaiseAction as CFString)
        }
    }

    /// Cửa sổ lớn của tiến trình `pid` có nằm trước cửa sổ app (`soCuaSoApp`) và trước cửa sổ lớn
    /// của các tiến trình `doiThu` (các bản Zalo khác) không, theo thứ tự thật trên màn hình.
    /// Danh sách của CoreGraphics xếp từ trước ra sau.
    static func dangNamTren(pid: pid_t, soCuaSoApp: Int, doiThu: Set<pid_t> = []) -> Bool {
        guard let ds = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                  kCGNullWindowID) as? [[String: Any]] else { return false }
        for w in ds {
            guard (w[kCGWindowLayer as String] as? Int) == 0 else { continue }
            if (w[kCGWindowNumber as String] as? Int) == soCuaSoApp { return false }
            guard let chu = w[kCGWindowOwnerPID as String] as? Int32,
                  let b = w[kCGWindowBounds as String] as? [String: CGFloat], (b["Width"] ?? 0) > 400 else { continue }
            if chu == pid { return true }
            if doiThu.contains(chu) { return false }
        }
        return false
    }

    /// Cất cửa sổ ra ngoài vùng nhìn thấy: dời tới góc dưới phải của màn hình xa nhất về bên phải,
    /// chỉ chừa 1 điểm ảnh. Dời vị trí qua Trợ năng luôn được thực hiện, khác với lệnh "đưa app lên
    /// trước" mà macOS 14+ có thể từ chối. Các trình quản lý cửa sổ như AeroSpace cũng làm cách này.
    @discardableResult
    static func cat(_ cuaSo: AXUIElement) -> Bool {
        guard let chinh = NSScreen.screens.first,
              let man = NSScreen.screens.max(by: { $0.frame.maxX < $1.frame.maxX }) else { return false }
        // Đổi sang tọa độ Trợ năng (gốc trên trái màn hình chính, y hướng xuống).
        var diem = CGPoint(x: man.frame.maxX - 1, y: chinh.frame.height - man.frame.minY - 1)
        guard let v = AXValueCreate(.cgPoint, &diem) else { return false }
        return AXUIElementSetAttributeValue(cuaSo, kAXPositionAttribute as CFString, v) == .success
    }

    /// Cửa sổ chính của tiến trình: cửa sổ chuẩn có diện tích lớn nhất.
    static func cuaSoChinh(pid: pid_t) -> AXUIElement? {
        let app = AXUIElementCreateApplication(pid)
        // Zalo bận thì không để app đứng chờ quá 1 giây.
        AXUIElementSetMessagingTimeout(app, 1.0)
        var giaTri: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &giaTri) == .success,
              let dsCuaSo = giaTri as? [AXUIElement] else { return nil }
        return dsCuaSo
            .filter { thuocTinhChuoi($0, kAXSubroleAttribute) == (kAXStandardWindowSubrole as String) }
            .max { dienTich($0) < dienTich($1) }
    }

    /// Đặt cửa sổ vào `khung` (tọa độ Cocoa của màn hình, gốc ở góc dưới trái màn hình chính).
    @discardableResult
    static func dat(_ cuaSo: AXUIElement, vao khung: NSRect) -> Bool {
        // Trợ năng dùng gốc ở góc trên trái màn hình chính, trục y hướng xuống.
        let caoManChinh = NSScreen.screens.first?.frame.height ?? 0
        var viTri = CGPoint(x: khung.minX, y: caoManChinh - khung.maxY)
        var kichThuoc = CGSize(width: khung.width, height: khung.height)
        guard let giaTriViTri = AXValueCreate(.cgPoint, &viTri),
              let giaTriKichThuoc = AXValueCreate(.cgSize, &kichThuoc) else { return false }
        // Đặt kích thước trước để cửa sổ không bị màn hình chặn khi dời, rồi đặt vị trí, rồi đặt lại kích thước.
        AXUIElementSetAttributeValue(cuaSo, kAXSizeAttribute as CFString, giaTriKichThuoc)
        let ok = AXUIElementSetAttributeValue(cuaSo, kAXPositionAttribute as CFString, giaTriViTri) == .success
        AXUIElementSetAttributeValue(cuaSo, kAXSizeAttribute as CFString, giaTriKichThuoc)
        return ok
    }

    /// Khung hiện tại của cửa sổ, đổi sang tọa độ Cocoa (gốc dưới trái màn hình chính).
    static func khung(_ cuaSo: AXUIElement) -> NSRect? {
        var vt: CFTypeRef?, kt: CFTypeRef?
        guard AXUIElementCopyAttributeValue(cuaSo, kAXPositionAttribute as CFString, &vt) == .success,
              AXUIElementCopyAttributeValue(cuaSo, kAXSizeAttribute as CFString, &kt) == .success,
              let vt, let kt, CFGetTypeID(vt) == AXValueGetTypeID(), CFGetTypeID(kt) == AXValueGetTypeID(),
              let chinh = NSScreen.screens.first else { return nil }
        var p = CGPoint.zero, s = CGSize.zero
        AXValueGetValue(vt as! AXValue, .cgPoint, &p)
        AXValueGetValue(kt as! AXValue, .cgSize, &s)
        return NSRect(x: p.x, y: chinh.frame.height - p.y - s.height, width: s.width, height: s.height)
    }

    private static var mucDock: AXUIElement?

    /// Chữ trên huy hiệu đỏ ở biểu tượng Dock của app tại `url` (ví dụ "3", "5+"); `nil` nếu không có.
    /// Đây là số tin chưa đọc mà chính Zalo công bố, nên không phải đọc nội dung cửa sổ Zalo.
    /// Chỉ bản Zalo có biểu tượng Dock mới có huy hiệu; bản mở thêm bằng nhà giả thì không.
    static func huyHieuDock(cuaApp url: URL) -> String? {
        guard coQuyen(hoi: false) else { return nil }
        func dungMuc(_ e: AXUIElement) -> Bool {
            var v: CFTypeRef?
            AXUIElementCopyAttributeValue(e, kAXURLAttribute as CFString, &v)
            return (v as? URL)?.standardizedFileURL.path == url.standardizedFileURL.path
        }
        if let m = mucDock, dungMuc(m) { return thuocTinhChuoi(m, "AXStatusLabel") }
        mucDock = nil
        guard let dock = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.dock").first else { return nil }
        let goc = AXUIElementCreateApplication(dock.processIdentifier)
        AXUIElementSetMessagingTimeout(goc, 1.0)
        func con(_ e: AXUIElement) -> [AXUIElement] {
            var v: CFTypeRef?
            AXUIElementCopyAttributeValue(e, kAXChildrenAttribute as CFString, &v)
            return v as? [AXUIElement] ?? []
        }
        for danhSach in con(goc) {
            if let m = con(danhSach).first(where: dungMuc) {
                mucDock = m
                return thuocTinhChuoi(m, "AXStatusLabel")
            }
        }
        return nil
    }

    private static func thuocTinhChuoi(_ e: AXUIElement, _ ten: String) -> String? {
        var v: CFTypeRef?
        AXUIElementCopyAttributeValue(e, ten as CFString, &v)
        return v as? String
    }

    private static func dienTich(_ e: AXUIElement) -> CGFloat {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, kAXSizeAttribute as CFString, &v) == .success,
              let v, CFGetTypeID(v) == AXValueGetTypeID() else { return 0 }
        var s = CGSize.zero
        AXValueGetValue(v as! AXValue, .cgSize, &s)
        return s.width * s.height
    }
}
