import AppKit

final class UngDung: NSObject, NSApplicationDelegate {
    var cuaSo: CuaSoChinh!
    private var nguonTinHieu: [DispatchSourceSignal] = []

    /// Nhật ký chẩn đoán không được lớn mãi: quá 300 KB thì chỉ giữ 100 KB cuối.
    private func gonNhatKy() {
        let tep = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/HopTinNhan.log")
        guard let du = try? Data(contentsOf: tep), du.count > 300_000 else { return }
        try? du.suffix(100_000).write(to: tep)
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        gonNhatKy()
        dungMenu()
        cuaSo = CuaSoChinh()
        // macOS chỉ cho app đang đứng trước nhường quyền đứng trước cho app khác. Lúc bấm phím tắt, app
        // đứng trước có thể là bất kỳ app nào, nên app tự lên trước (được phép vì vừa nhận phím tắt)
        // rồi mới chọn mục; nhờ vậy Zalo được đưa lên và nhận bàn phím ngay.
        PhimTatToanCuc.khiBam = { [weak self] i in
            NSApp.activate(ignoringOtherApps: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { self?.cuaSo.chon(thuTu: i) }
        }
        PhimTatToanCuc.dangKy()
        // Bị yêu cầu dừng (đăng xuất, lệnh kill): vẫn thoát đúng cách để trả các cửa sổ Zalo về màn hình.
        for s in [SIGTERM, SIGINT, SIGHUP] {
            signal(s, SIG_IGN)
            let nguon = DispatchSource.makeSignalSource(signal: s, queue: .main)
            nguon.setEventHandler { NSApp.terminate(nil) }
            nguon.resume()
            nguonTinHieu.append(nguon)
        }
        cuaSo.cuaSo.makeKeyAndOrderFront(nil)
        NSApp.activate()
        // Chẩn đoán, mặc định tắt: ghi mọi cú nhấn chuột trái tới được app, để so với số lần đổi mục.
        // Bật bằng: defaults write local.hoptinnhan nhatKyChuot -bool YES
        guard UserDefaults.standard.bool(forKey: "nhatKyChuot") else { return }
        NSEvent.addLocalMonitorForEvents(matching: .leftMouseDown) { e in
            // Không đổi sang Int: sự kiện không gắn cửa sổ có tọa độ vô hạn, Int(...) làm sập app.
            let p = e.locationInWindow
            ghiNhatKy(String(format: "chuột xuống x=%.0f y=%.0f appActive=%d", p.x, p.y, NSApp.isActive ? 1 : 0))
            return e
        }
    }

    /// Bấm biểu tượng Dock khi cửa sổ đang ẩn thì hiện lại.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        cuaSo.hienLai()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        cuaSo?.traCacZaloPC()  // không để Zalo nào kẹt ngoài màn hình
        cuaSo?.raCheDoCot()    // để khung cửa sổ được lưu ở dạng đầy đủ
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        cuaSo?.khiAppKichHoat()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    // MARK: Menu

    private func dungMenu() {
        let thanh = NSMenu()

        let app = NSMenu()
        app.addItem(withTitle: "Ẩn MultiChat", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        app.addItem(.separator())
        app.addItem(withTitle: "Thoát MultiChat", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        themMenu(app, vao: thanh)

        // Thiếu menu Sửa thì ⌘C, ⌘V, ⌘A không chạy trong khung web.
        let sua = NSMenu(title: "Sửa")
        sua.addItem(withTitle: "Hoàn tác", action: Selector(("undo:")), keyEquivalent: "z")
        sua.addItem(withTitle: "Làm lại", action: Selector(("redo:")), keyEquivalent: "Z")
        sua.addItem(.separator())
        sua.addItem(withTitle: "Cắt", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        sua.addItem(withTitle: "Sao chép", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        sua.addItem(withTitle: "Dán", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        sua.addItem(withTitle: "Chọn tất cả", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        themMenu(sua, vao: thanh)

        let tk = NSMenu(title: "Tài khoản")
        tk.addItem(withTitle: "Thêm tài khoản…", action: #selector(themTaiKhoan), keyEquivalent: "n").target = self
        tk.addItem(withTitle: "Tải lại", action: #selector(taiLai), keyEquivalent: "r").target = self
        tk.addItem(withTitle: "Về trang chủ dịch vụ", action: #selector(veTrangChu), keyEquivalent: "H").target = self
        tk.addItem(.separator())
        for i in 1...9 {
            let m = tk.addItem(withTitle: "Tài khoản thứ \(i)", action: #selector(chonThuTu(_:)), keyEquivalent: "\(i)")
            m.toolTip = "Ở mọi app: ⌃⌥\(i)"
            m.target = self
            m.tag = i - 1
        }
        themMenu(tk, vao: thanh)

        let cs = NSMenu(title: "Cửa sổ")
        cs.addItem(withTitle: "Thu nhỏ", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        cs.addItem(withTitle: "Đóng", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        themMenu(cs, vao: thanh)
        NSApp.windowsMenu = cs

        NSApp.mainMenu = thanh
    }

    private func themMenu(_ menu: NSMenu, vao thanh: NSMenu) {
        let m = NSMenuItem()
        m.submenu = menu
        thanh.addItem(m)
    }

    @objc private func themTaiKhoan() { cuaSo.themTaiKhoan() }
    @objc private func taiLai() { cuaSo.khungDangChon?.taiLai() }
    @objc private func veTrangChu() { cuaSo.khungDangChon?.veTrangChu() }
    @objc private func chonThuTu(_ m: NSMenuItem) { cuaSo.chon(thuTu: m.tag) }
}

let app = NSApplication.shared
let uyQuyen = UngDung()
app.delegate = uyQuyen
app.setActivationPolicy(.regular)
app.run()
