import AppKit
import WebKit

/// Cửa sổ chính: cột tài khoản bên trái, khung web của tài khoản đang chọn bên phải.
/// Mọi khung web đều được nạp ngay khi mở app và giữ sống khi bị ẩn, để tài khoản nào cũng
/// nhận tin và đếm tin chưa đọc.
final class CuaSoChinh: NSObject, NSWindowDelegate {
    let cuaSo: NSWindow
    private let so = SoTaiKhoan()
    private var khung: [UUID: KhungWeb] = [:]
    /// Các dòng tài khoản xếp dọc; mỗi dòng tự bắt cú bấm (xem `OTaiKhoan`).
    private let cotDong = NSStackView()
    private var dong: [UUID: OTaiKhoan] = [:]
    private let rongCot: CGFloat = 232
    /// Các tài khoản Zalo PC đang chạy, để biết khi nào cần vẽ lại chấm xanh.
    private var zaloDangChay: Set<UUID> = []
    private var dongHo: Timer?
    /// Chế độ cột: khi chọn mục Zalo PC, cửa sổ app thu lại chỉ còn cột tài khoản và cửa sổ Zalo
    /// đặt sát bên phải, hai cửa sổ cạnh nhau chứ không chồng lên nhau.
    private var cheDoCot = false
    /// Bề rộng đầy đủ của cửa sổ app, để giãn lại khi chọn mục web.
    private var rongDay: CGFloat = 1280
    private let vungNoiDung = NSView()
    private var dangChon: UUID?
    /// Tấm nền hiện ở vùng bên phải khi chọn mục Zalo PC (nằm dưới cửa sổ Zalo được ghép).
    private let tamZalo = TamZaloPC()
    /// Lượt ghép đang chờ cửa sổ Zalo hiện ra; tăng lên để hủy lượt cũ.
    private var luotGhep = 0
    /// Cửa sổ Zalo đang nằm trong ô, giữ lại để lúc kéo cửa sổ app không phải hỏi lại Zalo từ đầu.
    private var boNhoCuaSo: (pid: pid_t, cs: AXUIElement)?
    /// pid của từng bản Zalo PC ở lần xem gần nhất, để nhận ra bản nào vừa mở hay tự khởi động lại.
    private var pidZalo: [UUID: pid_t] = [:]
    /// Chữ huy hiệu Dock của Zalo chính (số tin chưa đọc do Zalo tự công bố).
    private var nhanZalo: [UUID: String] = [:]
    /// Theo dõi cửa sổ Zalo đang nằm trong ô: người dùng kéo hay đổi cỡ Zalo thì cột đi theo, để hai
    /// cửa sổ hành xử như một.
    private var quanSat: AXObserver?
    private var cuaSoQuanSat: AXUIElement?
    /// Sau khi app tự dời Zalo, bỏ qua tin "Zalo đã dời" tới mốc này (đó là tiếng vọng của chính app).
    private var boQuaTinZaloDen = Date.distantPast
    /// Khi cột đang đi theo Zalo, không dời ngược Zalo theo cột tới mốc này, kẻo hai bên giằng nhau.
    private var dangTheoZaloDen = Date.distantPast

    override init() {
        cuaSo = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820),
                         styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                         backing: .buffered, defer: false)
        super.init()
        cuaSo.title = "MultiChat"
        cuaSo.titlebarAppearsTransparent = true
        cuaSo.titleVisibility = .hidden
        cuaSo.minSize = NSSize(width: 800, height: 500)
        cuaSo.delegate = self
        cuaSo.setFrameAutosaveName("CuaSoChinh")
        if !cuaSo.setFrameUsingName("CuaSoChinh") { cuaSo.center() }
        // Lần trước thoát khi đang ở chế độ cột thì khung lưu lại là dạng hẹp: lấy bề rộng đầy đủ đã ghi.
        let rongLuu = UserDefaults.standard.double(forKey: "rongDay")
        if rongLuu >= 800 {
            var f = cuaSo.frame; f.size.width = rongLuu; cuaSo.setFrame(f, display: false)
        }
        rongDay = cuaSo.frame.width

        dungGiaoDien()
        for tk in so.danhSach where tk.dichVu.laWeb { taoKhung(tk) }
        dungLaiCot()
        if let dau = so.danhSach.first { chon(dau.id) }
        batDongHo()
        // Zalo của mục đang chọn được đưa lên trước (bấm vào nó, ⌘Tab, biểu tượng Dock): đưa cột lên
        // theo mà không giành bàn phím, để cột không bị cửa sổ khác che mất.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] tin in
            guard let self, self.cheDoCot, self.cuaSo.isVisible, !self.cuaSo.isMiniaturized,
                  let app = tin.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
                  app.processIdentifier == self.boNhoCuaSo?.pid else { return }
            self.cuaSo.orderFrontRegardless()
        }
        // Cắm, rút màn hình ngoài: chỗ cất và ô đặt Zalo đều đổi, xếp lại.
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { self?.sapXepLai() }
        }
    }

    // MARK: Dựng giao diện

    private func dungGiaoDien() {
        cotDong.orientation = .vertical
        cotDong.alignment = .leading
        cotDong.spacing = 2
        cotDong.edgeInsets = NSEdgeInsets(top: 0, left: 8, bottom: 8, right: 8)
        cotDong.translatesAutoresizingMaskIntoConstraints = false
        let hop = HopLat()
        hop.translatesAutoresizingMaskIntoConstraints = false
        hop.addSubview(cotDong)

        let cuon = NSScrollView()
        cuon.documentView = hop
        NSLayoutConstraint.activate([
            hop.widthAnchor.constraint(equalTo: cuon.contentView.widthAnchor),
            cotDong.leadingAnchor.constraint(equalTo: hop.leadingAnchor),
            cotDong.trailingAnchor.constraint(equalTo: hop.trailingAnchor),
            cotDong.topAnchor.constraint(equalTo: hop.topAnchor),
            cotDong.bottomAnchor.constraint(equalTo: hop.bottomAnchor),
        ])
        cuon.hasVerticalScroller = true
        cuon.autohidesScrollers = true
        cuon.scrollerStyle = .overlay
        cuon.drawsBackground = false

        let nen = NSVisualEffectView()
        nen.material = .sidebar
        nen.blendingMode = .behindWindow
        nen.addSubview(cuon)

        let tieuDeCot = NSTextField(labelWithString: "TÀI KHOẢN")
        tieuDeCot.font = .systemFont(ofSize: 11, weight: .semibold)
        tieuDeCot.textColor = .tertiaryLabelColor
        nen.addSubview(tieuDeCot)

        let duongKe = NSBox()
        duongKe.boxType = .separator
        nen.addSubview(duongKe)

        let nutThem = NutBamDau(title: " Thêm tài khoản", image: NSImage(systemSymbolName: "plus.circle.fill", accessibilityDescription: nil)!,
                                target: self, action: #selector(themTaiKhoan))
        nutThem.isBordered = false
        nutThem.imagePosition = .imageLeading
        nutThem.contentTintColor = .controlAccentColor
        nutThem.font = .systemFont(ofSize: 13, weight: .medium)
        nutThem.toolTip = "Thêm tài khoản (⌘N)"
        nen.addSubview(nutThem)

        let goc = NSView()
        goc.addSubview(nen)
        goc.addSubview(vungNoiDung)
        cuaSo.contentView = goc
        tamZalo.frame = vungNoiDung.bounds
        tamZalo.autoresizingMask = [.width, .height]
        tamZalo.isHidden = true
        tamZalo.khiBamMo = { [weak self] in self?.dangChon.map { self?.chon($0) } }
        tamZalo.khiBamThoat = { [weak self] in
            guard let self, let tk = self.taiKhoanDangChon, tk.dichVu.laUngDungGoc else { return }
            ZaloGoc.thoat(tk)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { self.capNhatTamZalo() }
        }
        vungNoiDung.addSubview(tamZalo)

        for v in [nen, cuon, nutThem, vungNoiDung, tieuDeCot, duongKe] { v.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            nen.leadingAnchor.constraint(equalTo: goc.leadingAnchor),
            nen.topAnchor.constraint(equalTo: goc.topAnchor),
            nen.bottomAnchor.constraint(equalTo: goc.bottomAnchor),
            nen.widthAnchor.constraint(equalToConstant: rongCot),

            tieuDeCot.leadingAnchor.constraint(equalTo: nen.leadingAnchor, constant: 18),
            tieuDeCot.topAnchor.constraint(equalTo: nen.topAnchor, constant: 44),
            duongKe.leadingAnchor.constraint(equalTo: nen.leadingAnchor),
            duongKe.trailingAnchor.constraint(equalTo: nen.trailingAnchor),
            duongKe.bottomAnchor.constraint(equalTo: nutThem.topAnchor, constant: -10),

            cuon.leadingAnchor.constraint(equalTo: nen.leadingAnchor),
            cuon.trailingAnchor.constraint(equalTo: nen.trailingAnchor),
            cuon.topAnchor.constraint(equalTo: tieuDeCot.bottomAnchor, constant: 6),
            cuon.bottomAnchor.constraint(equalTo: duongKe.topAnchor),

            nutThem.leadingAnchor.constraint(equalTo: nen.leadingAnchor, constant: 16),
            nutThem.bottomAnchor.constraint(equalTo: nen.bottomAnchor, constant: -12),

            vungNoiDung.leadingAnchor.constraint(equalTo: nen.trailingAnchor),
            vungNoiDung.trailingAnchor.constraint(equalTo: goc.trailingAnchor),
            vungNoiDung.topAnchor.constraint(equalTo: goc.topAnchor),
            vungNoiDung.bottomAnchor.constraint(equalTo: goc.bottomAnchor),
        ])
    }

    private func taoKhung(_ tk: TaiKhoan) {
        let k = KhungWeb(taiKhoan: tk)
        k.khiDoiChuaDoc = { [weak self] _ in self?.capNhatSoChuaDoc() }
        k.webView.isHidden = true
        k.webView.autoresizingMask = [.width, .height]
        k.webView.frame = vungNoiDung.bounds
        vungNoiDung.addSubview(k.webView)
        khung[tk.id] = k
    }

    // MARK: Chọn tài khoản

    private var lanChonCuoi = Date.distantPast

    func chon(_ id: UUID) {
        lanChonCuoi = Date()
        ghiNhatKy("chọn \(so.danhSach.first { $0.id == id }?.ten ?? "?") appActive=\(NSApp.isActive)")
        dangChon = id
        luotGhep += 1
        for (kid, k) in khung { k.webView.isHidden = (kid != id) }
        guard let tk = so.danhSach.first(where: { $0.id == id }) else { return }
        cuaSo.subtitle = tk.dichVu.ten

        if let k = khung[id] {
            catCacZaloPC(truKhoan: nil)
            raCheDoCot()
            tamZalo.isHidden = true
            k.webView.frame = vungNoiDung.bounds
            NSApp.activate()
            cuaSo.makeKeyAndOrderFront(nil)
            cuaSo.makeFirstResponder(k.webView)
            k.kichHoatLaiNeuCan()
        } else if tk.dichVu.laUngDungGoc {
            tamZalo.isHidden = false
            if ZaloGoc.tienTrinh(cua: tk) == nil {
                // Nick này chưa mở: cất nick đang nằm trong ô và hiện màn chờ, để không nhìn nhầm nick.
                catCacZaloPC(truKhoan: tk.id)
                raCheDoCot()
            }
            moVaGhep(tk)
        }
        for (did, d) in dong { d.duocChon = (did == id) }
    }

    /// Dựng lại các dòng theo danh sách tài khoản. Gọi khi thêm, xóa, đổi tên.
    private func dungLaiCot() {
        for v in cotDong.arrangedSubviews { cotDong.removeArrangedSubview(v); v.removeFromSuperview() }
        dong.removeAll()
        for tk in so.danhSach {
            let d = OTaiKhoan(frame: .zero)
            let id = tk.id
            d.khiBam = { [weak self] in self?.chon(id) }
            d.taoMenu = { [weak self] in self?.menuCho(id) }
            cotDong.addArrangedSubview(d)
            d.widthAnchor.constraint(equalTo: cotDong.widthAnchor, constant: -16).isActive = true
            dong[id] = d
        }
        capNhatCot()
    }

    /// Cập nhật nội dung từng dòng tại chỗ (số chưa đọc, chấm đang chạy, dòng được chọn).
    private func capNhatCot() {
        for tk in so.danhSach {
            dong[tk.id]?.hien(tk, chuaDoc: khung[tk.id]?.chuaDoc ?? 0, nhan: nhanZalo[tk.id],
                              dangChay: zaloDangChay.contains(tk.id))
            dong[tk.id]?.duocChon = (tk.id == dangChon)
        }
    }

    func chon(thuTu i: Int) {
        guard i < so.danhSach.count else { return }
        if !cuaSo.isVisible { cuaSo.orderFront(nil) }
        chon(so.danhSach[i].id)
    }

    /// Hiện lại cửa sổ sau khi bị đóng (bấm biểu tượng Dock) và đặt lại Zalo của mục đang chọn.
    func hienLai() {
        cuaSo.makeKeyAndOrderFront(nil)
        if let id = dangChon { chon(id) }
    }

    /// Xếp lại các cửa sổ Zalo mà không giành bàn phím: nick đang chọn vào ô, nick khác cất đi.
    /// Dùng khi có bản Zalo vừa mở, tự khởi động lại, hoặc khi cấu hình màn hình đổi.
    private func sapXepLai() {
        guard cuaSo.isVisible, !cuaSo.isMiniaturized, GhepCuaSo.coQuyen(hoi: false) else { return }
        if let tk = taiKhoanDangChon, tk.dichVu.laUngDungGoc {
            if !ghepNgay(tk, duaLen: false) { catCacZaloPC(truKhoan: tk.id) }
        } else {
            catCacZaloPC(truKhoan: nil)
        }
    }

    var khungDangChon: KhungWeb? { dangChon.flatMap { khung[$0] } }
    var taiKhoanDangChon: TaiKhoan? { so.danhSach.first { $0.id == dangChon } }

    // MARK: Zalo PC ghép cửa sổ

    /// Chuyển nick bằng VỊ TRÍ chứ không bằng thứ tự chồng cửa sổ: Zalo của nick đang chọn nằm ở ô
    /// bên phải cột, Zalo của mọi nick khác bị cất ra ngoài màn hình. Không có hai cửa sổ Zalo nào
    /// chồng nhau nên không cần xin macOS đưa cửa sổ nào lên trước.
    private func catCacZaloPC(truKhoan: UUID?) {
        if truKhoan == nil { boTheoDoiZalo() }
        for tk in so.danhSach where tk.dichVu.laUngDungGoc && tk.id != truKhoan {
            guard let app = ZaloGoc.tienTrinh(cua: tk),
                  let cs = GhepCuaSo.cuaSoChinh(pid: app.processIdentifier) else { continue }
            GhepCuaSo.cat(cs)
        }
    }

    /// Trả mọi cửa sổ Zalo về chỗ nhìn thấy được. Gọi khi thoát app, để không Zalo nào kẹt ngoài màn hình.
    func traCacZaloPC() {
        let o = NSRect(x: cuaSo.frame.minX + rongCot, y: cuaSo.frame.minY,
                       width: max(rongDay - rongCot, 600), height: cuaSo.frame.height)
        for tk in so.danhSach where tk.dichVu.laUngDungGoc {
            guard let app = ZaloGoc.tienTrinh(cua: tk),
                  let cs = GhepCuaSo.cuaSoChinh(pid: app.processIdentifier) else { continue }
            GhepCuaSo.dat(cs, vao: o)
        }
    }

    /// Chỗ đặt cửa sổ Zalo: sát cạnh phải cửa sổ app ở chế độ cột, rộng bằng vùng nội dung cũ.
    private var vungZalo: NSRect {
        let f = cuaSo.frame
        return NSRect(x: f.minX + rongCot, y: f.minY, width: max(rongDay - rongCot, 600), height: f.height)
    }

    private func vaoCheDoCot() {
        guard !cheDoCot else { return }
        rongDay = cuaSo.frame.width
        UserDefaults.standard.set(Double(rongDay), forKey: "rongDay")
        cheDoCot = true
        vungNoiDung.isHidden = true  // vùng nội dung co về 0, giấu màn chờ để khỏi tràn sang cột
        cuaSo.minSize = NSSize(width: rongCot, height: 500)
        cuaSo.maxSize = NSSize(width: rongCot, height: .greatestFiniteMagnitude)
        var f = cuaSo.frame; f.size.width = rongCot
        cuaSo.setFrame(f, display: true)
    }

    func raCheDoCot() {
        guard cheDoCot else { return }
        cheDoCot = false
        vungNoiDung.isHidden = false
        cuaSo.minSize = NSSize(width: 800, height: 500)
        cuaSo.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        var f = cuaSo.frame; f.size.width = rongDay
        cuaSo.setFrame(f, display: true)
    }

    private func moVaGhep(_ tk: TaiKhoan) {
        do {
            try ZaloGoc.moHoacDuaLen(tk)
        } catch {
            tamZalo.hien(ten: tk.ten, trangThai: error.localizedDescription, dangChay: false)
            return
        }
        guard GhepCuaSo.coQuyen(hoi: true) else {
            tamZalo.hien(ten: tk.ten, trangThai: "Cần cấp quyền Trợ năng cho MultiChat (Cài đặt hệ thống > Quyền riêng tư & Bảo mật > Trợ năng) để ghép cửa sổ \(tk.dichVu == .viber ? "Viber" : "Zalo") vào đây. Hiện nó mở thành cửa sổ riêng.", dangChay: true)
            return
        }
        tamZalo.hien(ten: tk.ten, trangThai: "Đang mở \(tk.dichVu == .viber ? "Viber" : "Zalo")…", dangChay: true)
        let luot = luotGhep
        // Zalo mới mở cần vài giây mới có cửa sổ; thử lại mỗi 0,3 giây, tối đa khoảng 20 giây.
        func thu(_ conLai: Int) {
            guard luot == luotGhep else { return }
            if ghepNgay(tk) { capNhatTamZalo(); ghiNhatKy("đã đặt \(tk.ten) vào ô"); return }
            guard conLai > 0 else { capNhatTamZalo(); return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { thu(conLai - 1) }
        }
        thu(66)
    }

    /// Đặt cửa sổ Zalo của tài khoản phủ vùng bên phải. Trả `false` nếu chưa thấy cửa sổ.
    @discardableResult
    private func ghepNgay(_ tk: TaiKhoan, duaLen: Bool = true) -> Bool {
        guard let app = ZaloGoc.tienTrinh(cua: tk),
              let cs = GhepCuaSo.cuaSoChinh(pid: app.processIdentifier) else { return false }
        boNhoCuaSo = (app.processIdentifier, cs)
        boTheoDoiZalo()
        vaoCheDoCot()
        boQuaTinZaloDen = Date().addingTimeInterval(0.4)
        // Đặt nick được chọn vào ô TRƯỚC rồi mới cất các nick khác, để ô không bị trống giữa chừng.
        GhepCuaSo.dat(cs, vao: vungZalo)
        catCacZaloPC(truKhoan: tk.id)
        // Xin đưa lên trước chỉ để nhận bàn phím ngay; bị từ chối cũng không sao vì ô không còn gì che.
        if duaLen { GhepCuaSo.hienVaDuaLen(pid: app.processIdentifier) }
        theoDoiZalo(pid: app.processIdentifier, cs: cs)
        return true
    }

    private func theoDoiZalo(pid: pid_t, cs: AXUIElement) {
        var o: AXObserver?
        let goi: AXObserverCallback = { _, _, _, thamChieu in
            guard let thamChieu else { return }
            Unmanaged<CuaSoChinh>.fromOpaque(thamChieu).takeUnretainedValue().zaloDaDoiKhung()
        }
        guard AXObserverCreate(pid, goi, &o) == .success, let o else { return }
        let thamChieu = Unmanaged.passUnretained(self).toOpaque()
        AXObserverAddNotification(o, cs, kAXMovedNotification as CFString, thamChieu)
        AXObserverAddNotification(o, cs, kAXResizedNotification as CFString, thamChieu)
        CFRunLoopAddSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .commonModes)
        quanSat = o
        cuaSoQuanSat = cs
    }

    private func boTheoDoiZalo() {
        if let o = quanSat {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), AXObserverGetRunLoopSource(o), .commonModes)
        }
        quanSat = nil
        cuaSoQuanSat = nil
    }

    /// Người dùng kéo hoặc đổi cỡ cửa sổ Zalo: dời cột tới sát cạnh trái Zalo, cao bằng Zalo.
    private func zaloDaDoiKhung() {
        guard cheDoCot, Date() > boQuaTinZaloDen, cuaSo.isVisible, !cuaSo.isMiniaturized,
              let cs = cuaSoQuanSat, let k = GhepCuaSo.khung(cs) else { return }
        // Cửa sổ đang ở chỗ cất (góc ngoài màn hình) thì không phải do người dùng kéo.
        let mepPhai = NSScreen.screens.map(\.frame.maxX).max() ?? 0
        guard k.minX < mepPhai - 4 else { return }
        let moi = NSRect(x: k.minX - rongCot, y: k.minY, width: rongCot, height: max(k.height, 500))
        let cu = cuaSo.frame
        guard abs(moi.minX - cu.minX) > 0.5 || abs(moi.minY - cu.minY) > 0.5 || abs(moi.height - cu.height) > 0.5
                || abs(k.width + rongCot - rongDay) > 0.5 else { return }
        dangTheoZaloDen = Date().addingTimeInterval(0.4)
        rongDay = max(k.width + rongCot, 800)
        UserDefaults.standard.set(Double(rongDay), forKey: "rongDay")
        cuaSo.setFrame(moi, display: true)
    }

    private func capNhatTamZalo() {
        guard let tk = taiKhoanDangChon, tk.dichVu.laUngDungGoc else { return }
        let chay = ZaloGoc.tienTrinh(cua: tk) != nil
        tamZalo.hien(ten: tk.ten,
                     trangThai: !chay ? "\(tk.dichVu == .viber ? "Viber" : "Zalo của tài khoản này") chưa mở."
                        : GhepCuaSo.coQuyen(hoi: false) ? "\(tk.dichVu == .viber ? "Viber" : "Zalo") đang chạy. Nếu không thấy, bấm \"Mở / đưa lên\"."
                        : "\(tk.dichVu == .viber ? "Viber" : "Zalo") đang chạy nhưng app chưa có quyền Trợ năng nên không ghép được. Cấp quyền trong Cài đặt hệ thống > Quyền riêng tư & Bảo mật > Trợ năng.",
                     dangChay: chay)
    }

    /// Cửa sổ chính di chuyển, đổi cỡ: kéo Zalo theo.
    private func ghepLaiNeuCan() {
        guard cheDoCot, Date() > dangTheoZaloDen,
              let tk = taiKhoanDangChon, tk.dichVu.laUngDungGoc, cuaSo.isVisible, !cuaSo.isMiniaturized,
              let app = ZaloGoc.tienTrinh(cua: tk) else { return }
        let pid = app.processIdentifier
        boQuaTinZaloDen = Date().addingTimeInterval(0.4)
        // Lúc kéo cửa sổ, hàm này chạy liên tục: dùng lại cửa sổ đã biết, hỏng mới tìm lại.
        if let b = boNhoCuaSo, b.pid == pid, GhepCuaSo.dat(b.cs, vao: vungZalo) { return }
        guard let cs = GhepCuaSo.cuaSoChinh(pid: pid) else { boNhoCuaSo = nil; return }
        boNhoCuaSo = (pid, cs)
        GhepCuaSo.dat(cs, vao: vungZalo)
    }

    func windowDidMove(_ notification: Notification) { ghepLaiNeuCan() }
    func windowDidResize(_ notification: Notification) { ghepLaiNeuCan() }
    func windowDidMiniaturize(_ notification: Notification) { catCacZaloPC(truKhoan: nil) }
    func windowDidDeminiaturize(_ notification: Notification) { dangChon.map { chon($0) } }

    /// Người dùng bấm vào cửa sổ chính hay biểu tượng Dock: nếu đang ở mục Zalo PC thì đưa Zalo lên lại
    /// (nếu không, cửa sổ chính sẽ che mất Zalo). Chờ một nhịp để lượt bấm đổi mục xử lý trước.
    /// Chuột đang nằm trên cột tài khoản: người dùng vừa bấm vào cột, không kéo Zalo đè lên.
    private var chuotDangTrongCot: Bool {
        let f = cuaSo.frame
        return NSRect(x: f.minX, y: f.minY, width: rongCot, height: f.height).contains(NSEvent.mouseLocation)
    }

    /// Mỗi 2 giây xem bản Zalo PC nào đang chạy để cập nhật chấm xanh và dòng phụ.
    private func batDongHo() {
        dongHo = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            guard let self else { return }
            var pidMoi: [UUID: pid_t] = [:]
            for tk in self.so.danhSach where tk.dichVu.laUngDungGoc {
                if let app = ZaloGoc.tienTrinh(cua: tk) { pidMoi[tk.id] = app.processIdentifier }
            }
            let moi = Set(pidMoi.keys)
            // Có bản Zalo vừa mở hoặc đổi pid (tự cập nhật rồi khởi động lại): cửa sổ mới của nó hiện
            // ở chỗ cũ chứ không theo cách xếp của app. Xếp lại vài lần vì cửa sổ cần vài giây mới có.
            let coBanMoi = pidMoi.contains { self.pidZalo[$0.key] != $0.value }
            self.pidZalo = pidMoi
            if coBanMoi {
                for tre in [1.0, 3.0, 6.0, 10.0] {
                    DispatchQueue.main.asyncAfter(deadline: .now() + tre) { [weak self] in self?.sapXepLai() }
                }
            }
            if let tk = self.taiKhoanDangChon, tk.dichVu.laUngDungGoc, self.cheDoCot, !moi.contains(tk.id) {
                self.raCheDoCot()  // Zalo của mục đang chọn đã thoát: hiện lại màn chờ.
            }
            var nhanMoi: [UUID: String] = [:]
            // Huy hiệu Dock chỉ có ở bản mở bình thường: Zalo chính và Viber.
            for tk in self.so.danhSach where moi.contains(tk.id) && (tk.laZaloChinh == true || tk.dichVu == .viber) {
                if let app = ZaloGoc.ungDung(cua: tk), let s = GhepCuaSo.huyHieuDock(cuaApp: app), !s.isEmpty {
                    nhanMoi[tk.id] = s
                }
            }
            if moi != self.zaloDangChay || nhanMoi != self.nhanZalo {
                self.nhanZalo = nhanMoi
                self.zaloDangChay = moi
                self.capNhatSoChuaDoc()
                self.capNhatTamZalo()
            }
        }
    }

    func khiAppKichHoat() {
        // Ở chế độ cột hai cửa sổ không chồng nhau, nên không cần kéo Zalo lên khi app được kích hoạt.
        if cheDoCot { return }
        let luot = luotGhep
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let self, luot == self.luotGhep, let tk = self.taiKhoanDangChon, tk.dichVu.laUngDungGoc,
                  NSApp.modalWindow == nil, self.cuaSo.isVisible, !self.chuotDangTrongCot else { return }
            self.ghepNgay(tk)
        }
    }

    private func capNhatSoChuaDoc() {
        capNhatCot()
        var tong = khung.values.reduce(0) { $0 + $1.chuaDoc }
        // Zalo PC chỉ công bố tới "5+", nên tổng có dấu "+" khi có nick đang ở mức đó.
        var conNua = false
        for s in nhanZalo.values {
            tong += Int(s.prefix { $0.isNumber }) ?? 0
            if s.hasSuffix("+") { conNua = true }
        }
        NSApp.dockTile.badgeLabel = tong > 0 ? "\(tong)" + (conNua ? "+" : "") : nil
    }

    // MARK: Menu chuột phải trên một tài khoản

    private func menuCho(_ id: UUID) -> NSMenu {
        let menu = NSMenu()
        for (tieuDe, sel) in [("Đổi tên…", #selector(doiTen(_:))),
                              ("Tải lại", #selector(taiLaiMuc(_:))),
                              ("Xóa tài khoản…", #selector(xoaTaiKhoan(_:)))] {
            let m = NSMenuItem(title: tieuDe, action: sel, keyEquivalent: "")
            m.target = self
            m.representedObject = id
            menu.addItem(m)
        }
        return menu
    }

    @objc private func taiLaiMuc(_ m: NSMenuItem) {
        guard let id = m.representedObject as? UUID else { return }
        khung[id]?.taiLai()
    }

    @objc private func doiTen(_ m: NSMenuItem) {
        guard let id = m.representedObject as? UUID, let tk = so.danhSach.first(where: { $0.id == id }) else { return }
        let a = NSAlert()
        a.messageText = "Đổi tên tài khoản"
        let o = NSTextField(string: tk.ten)
        o.frame = NSRect(x: 0, y: 0, width: 240, height: 24)
        a.accessoryView = o
        a.addButton(withTitle: "Lưu")
        a.addButton(withTitle: "Hủy")
        a.window.initialFirstResponder = o
        guard a.runModal() == .alertFirstButtonReturn else { return }
        let moi = o.stringValue.trimmingCharacters(in: .whitespaces)
        guard !moi.isEmpty else { return }
        so.doiTen(id: id, thanh: moi)
        dungLaiCot()
        chon(id)
    }

    /// Xóa tài khoản khỏi app và xóa luôn kho cookie của nó (tức đăng xuất trên máy này).
    @objc private func xoaTaiKhoan(_ m: NSMenuItem) {
        guard let id = m.representedObject as? UUID, let tk = so.danhSach.first(where: { $0.id == id }) else { return }
        let a = NSAlert()
        a.alertStyle = .warning
        a.messageText = "Xóa \"\(tk.ten)\"?"
        if tk.dichVu == .viber {
            a.informativeText = "Chỉ bỏ mục này khỏi danh sách. Viber và dữ liệu của nó giữ nguyên."
        } else if tk.dichVu.laUngDungGoc {
            a.informativeText = tk.laZaloChinh == true
                ? "Chỉ bỏ mục này khỏi danh sách. Zalo chính và dữ liệu của nó giữ nguyên."
                : "Thư mục dữ liệu Zalo PC của tài khoản này (tin nhắn, ảnh, tệp đã tải) sẽ được chuyển vào Thùng rác, vẫn lấy lại được. Thoát Zalo của tài khoản này trước khi xóa."
        } else {
            a.informativeText = "Phiên đăng nhập và dữ liệu web của tài khoản này trên máy sẽ bị xóa, không lấy lại được. Tài khoản trên \(tk.dichVu.ten) không bị ảnh hưởng; muốn dùng lại thì thêm mới và đăng nhập lại."
        }
        a.addButton(withTitle: "Xóa")
        a.addButton(withTitle: "Hủy")
        guard a.runModal() == .alertFirstButtonReturn else { return }

        if tk.dichVu.laUngDungGoc {
            do { try ZaloGoc.boVaoThungRac(tk) } catch {
                let loi = NSAlert(error: error)
                loi.runModal()
                return
            }
        }
        if let k = khung.removeValue(forKey: id) {
            k.webView.removeFromSuperview()
        }
        so.xoa(id: id)
        dungLaiCot()
        if let dau = so.danhSach.first { chon(dau.id) } else { dangChon = nil }
        capNhatSoChuaDoc()

        // WebKit chỉ xóa được kho khi không còn khung web nào dùng nó; đợi khung cũ giải phóng.
        guard tk.dichVu.laWeb else { return }
        let kho = tk.khoDuLieu
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
            WKWebsiteDataStore.remove(forIdentifier: kho) { loi in
                if let loi { NSLog("Chưa xóa được kho \(kho): \(loi)") }
            }
        }
    }

    // MARK: Thêm tài khoản

    @objc func themTaiKhoan() {
        let a = NSAlert()
        a.messageText = "Thêm tài khoản"
        a.informativeText = "Mỗi tài khoản có kho đăng nhập riêng. Thêm xong, đăng nhập ngay trong khung."
        let chonDV = NSPopUpButton(frame: NSRect(x: 0, y: 30, width: 240, height: 26))
        let webDV = DichVu.allCases.filter(\.laWeb)
        chonDV.addItems(withTitles: webDV.map { "\($0.ten) (bản web)" })
        chonDV.addItems(withTitles: ["Zalo PC - nick mới, cửa sổ riêng", "Zalo PC - Zalo chính đang dùng",
                                     "Viber - app Viber trên máy"])
        let ten = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 24))
        ten.placeholderString = "Tên hiển thị, ví dụ: Zalo cá nhân"
        chonDV.frame.size.width = 300
        ten.frame.size.width = 300
        let hop = NSView(frame: NSRect(x: 0, y: 0, width: 300, height: 58))
        hop.addSubview(chonDV)
        hop.addSubview(ten)
        a.accessoryView = hop
        a.addButton(withTitle: "Thêm")
        a.addButton(withTitle: "Hủy")
        a.window.initialFirstResponder = ten
        guard a.runModal() == .alertFirstButtonReturn else { return }

        let chiSo = chonDV.indexOfSelectedItem
        let dv: DichVu = chiSo < webDV.count ? webDV[chiSo] : (chiSo == webDV.count + 2 ? .viber : .zaloPC)
        let laChinh = chiSo == webDV.count + 1
        if dv == .viber, so.danhSach.contains(where: { $0.dichVu == .viber }) {
            NSAlert.thongBao("Viber đã có trong danh sách. Viber for Mac chỉ chạy một bản.")
            return
        }
        if laChinh, so.danhSach.contains(where: { $0.laZaloChinh == true }) {
            NSAlert.thongBao("Zalo chính đã có trong danh sách.")
            return
        }
        var tenMoi = ten.stringValue.trimmingCharacters(in: .whitespaces)
        if tenMoi.isEmpty {
            let n = so.danhSach.filter { $0.dichVu == dv }.count + 1
            tenMoi = "\(dv.ten) \(n)"
        }
        if laChinh && ten.stringValue.trimmingCharacters(in: .whitespaces).isEmpty { tenMoi = "Zalo chính" }
        let tk = TaiKhoan(id: UUID(), ten: tenMoi, dichVu: dv, khoDuLieu: UUID(), laZaloChinh: laChinh ? true : nil)
        so.them(tk)
        if dv.laWeb { taoKhung(tk) }
        dungLaiCot()
        chon(tk.id)
    }

    // MARK: Đóng cửa sổ = ẩn, để các tài khoản vẫn nhận tin

    func windowShouldClose(_ sender: NSWindow) -> Bool {
        catCacZaloPC(truKhoan: nil)
        sender.orderOut(nil)
        return false
    }
}


extension NSAlert {
    static func thongBao(_ s: String) {
        let a = NSAlert()
        a.messageText = s
        a.runModal()
    }
}

/// Tấm nền của mục Zalo PC: tên, trạng thái và nút điều khiển. Cửa sổ Zalo được ghép đè lên tấm này.
final class TamZaloPC: NSView {
    var khiBamMo: (() -> Void)?
    var khiBamThoat: (() -> Void)?
    private let tieuDe = NSTextField(labelWithString: "")
    private let trangThai = NSTextField(wrappingLabelWithString: "")
    private let nutMo = NSButton(title: "Mở / đưa lên", target: nil, action: nil)
    private let nutThoat = NSButton(title: "Thoát app này", target: nil, action: nil)

    override init(frame: NSRect) {
        super.init(frame: frame)
        tieuDe.font = .boldSystemFont(ofSize: 20)
        trangThai.textColor = .secondaryLabelColor
        trangThai.alignment = .center
        trangThai.preferredMaxLayoutWidth = 420
        nutMo.target = self; nutMo.action = #selector(mo)
        nutThoat.target = self; nutThoat.action = #selector(thoat)
        nutMo.keyEquivalent = "\r"
        let nut = NSStackView(views: [nutMo, nutThoat])
        let hinh = NSImageView(image: NSImage(systemSymbolName: "desktopcomputer", accessibilityDescription: nil)!)
        hinh.symbolConfiguration = .init(pointSize: 44, weight: .light)
        hinh.contentTintColor = DichVu.zaloPC.mau
        nutMo.bezelStyle = .push
        nutMo.controlSize = .large
        nutThoat.controlSize = .large
        let cot = NSStackView(views: [hinh, tieuDe, trangThai, nut])
        cot.orientation = .vertical
        cot.spacing = 14
        cot.translatesAutoresizingMaskIntoConstraints = false
        addSubview(cot)
        NSLayoutConstraint.activate([
            cot.centerXAnchor.constraint(equalTo: centerXAnchor),
            cot.centerYAnchor.constraint(equalTo: centerYAnchor),
            cot.widthAnchor.constraint(lessThanOrEqualToConstant: 440),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func hien(ten: String, trangThai s: String, dangChay: Bool) {
        tieuDe.stringValue = ten
        trangThai.stringValue = s
        nutThoat.isEnabled = dangChay
    }

    @objc private func mo() { khiBamMo?() }
    @objc private func thoat() { khiBamThoat?() }
}


/// Ghi một dòng vào ~/Library/Logs/HopTinNhan.log để chẩn đoán lỗi chuyển cửa sổ.
func ghiNhatKy(_ dong: String) {
    let tep = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/HopTinNhan.log")
    let gio = ISO8601DateFormatter.string(from: Date(), timeZone: .current, formatOptions: [.withFullTime, .withFractionalSeconds])
    guard let du = "\(gio) \(dong)\n".data(using: .utf8) else { return }
    if let h = try? FileHandle(forWritingTo: tep) {
        h.seekToEndOfFile(); h.write(du); try? h.close()
    } else {
        try? du.write(to: tep)
    }
}


/// View gốc tọa độ trên-trái, để các dòng xếp từ đỉnh vùng cuộn xuống.
final class HopLat: NSView {
    override var isFlipped: Bool { true }
}
