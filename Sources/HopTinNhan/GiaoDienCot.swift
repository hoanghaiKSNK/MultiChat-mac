import AppKit

// Các thành phần giao diện của cột tài khoản.

extension DichVu {
    /// Màu nhận diện, chỉ dùng cho ô biểu tượng nhỏ để nhận ra dịch vụ trong nháy mắt.
    var mau: NSColor {
        switch self {
        case .zalo, .zaloPC: return NSColor(srgbRed: 0.0, green: 0.41, blue: 1.0, alpha: 1)
        case .messenger: return NSColor(srgbRed: 0.55, green: 0.27, blue: 0.98, alpha: 1)
        case .whatsapp: return NSColor(srgbRed: 0.15, green: 0.73, blue: 0.38, alpha: 1)
        case .telegram: return NSColor(srgbRed: 0.16, green: 0.62, blue: 0.89, alpha: 1)
        case .teams: return NSColor(srgbRed: 0.31, green: 0.33, blue: 0.75, alpha: 1)
        case .googleChat: return NSColor(srgbRed: 0.0, green: 0.67, blue: 0.28, alpha: 1)
        case .viber: return NSColor(srgbRed: 0.45, green: 0.38, blue: 0.95, alpha: 1)
        }
    }

    /// Biểu tượng hệ thống (SF Symbols) đặt trong ô màu.
    var bieuTuong: String {
        switch self {
        case .zalo: return "globe"
        case .zaloPC: return "desktopcomputer"
        case .messenger: return "bolt.horizontal.circle.fill"
        case .whatsapp: return "phone.bubble.fill"
        case .telegram: return "paperplane.fill"
        case .teams: return "person.2.fill"
        case .viber: return "phone.circle.fill"
        case .googleChat: return "bubble.left.and.bubble.right.fill"
        }
    }
}

final class NutBamDau: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Một dòng tài khoản, hoạt động như một tab: ô biểu tượng dịch vụ (kèm chấm xanh nếu Zalo PC đang
/// chạy), tên, dòng phụ và huy hiệu số tin chưa đọc.
///
/// Dòng tự bắt cú bấm ngay lúc nhấn chuột xuống, kể cả khi app đang nằm sau app khác:
/// - `hitTest` trả về chính dòng, nên nhãn chữ hay biểu tượng bên trong không nhận cú bấm thay;
/// - `acceptsFirstMouse` trả `true`, nên cú bấm đầu tiên không bị macOS dùng riêng cho việc đưa
///   cửa sổ lên trước. Bản dùng NSTableView trước đây đặt điều này ở bảng, nhưng macOS hỏi view nằm
///   ngay dưới con trỏ (nhãn chữ), nên bấm vào chữ là mất cú đầu.
final class OTaiKhoan: NSView {
    var khiBam: (() -> Void)?
    var taoMenu: (() -> NSMenu?)?
    var duocChon = false { didSet { veLai() } }
    private var dangRe = false { didSet { veLai() } }
    private var vungTheoDoi: NSTrackingArea?

    private let o = NSView()
    private let hinh = NSImageView()
    private let cham = NSView()
    private let ten = NSTextField(labelWithString: "")
    private let phu = NSTextField(labelWithString: "")
    private let huyHieu = NhanHuyHieu()

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.cornerCurve = .continuous
        translatesAutoresizingMaskIntoConstraints = false
        heightAnchor.constraint(equalToConstant: 46).isActive = true
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        o.wantsLayer = true
        o.layer?.cornerRadius = 8
        o.layer?.cornerCurve = .continuous
        hinh.contentTintColor = .white
        hinh.symbolConfiguration = .init(pointSize: 14, weight: .semibold)
        o.addSubview(hinh)

        cham.wantsLayer = true
        cham.layer?.cornerRadius = 5
        cham.layer?.backgroundColor = NSColor.systemGreen.cgColor
        cham.layer?.borderWidth = 2
        cham.layer?.borderColor = NSColor.windowBackgroundColor.cgColor

        ten.font = .systemFont(ofSize: 13, weight: .medium)
        ten.lineBreakMode = .byTruncatingTail
        phu.font = .systemFont(ofSize: 11)
        phu.textColor = .secondaryLabelColor
        phu.lineBreakMode = .byTruncatingTail

        let chu = NSStackView(views: [ten, phu])
        chu.orientation = .vertical
        chu.alignment = .leading
        chu.spacing = 1

        for v in [o, cham, chu, huyHieu, hinh] { v.translatesAutoresizingMaskIntoConstraints = false }
        for v in [o, cham, chu, huyHieu] { addSubview(v) }
        huyHieu.setContentCompressionResistancePriority(.required, for: .horizontal)
        chu.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        NSLayoutConstraint.activate([
            o.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 8),
            o.centerYAnchor.constraint(equalTo: centerYAnchor),
            o.widthAnchor.constraint(equalToConstant: 30),
            o.heightAnchor.constraint(equalToConstant: 30),
            hinh.centerXAnchor.constraint(equalTo: o.centerXAnchor),
            hinh.centerYAnchor.constraint(equalTo: o.centerYAnchor),

            cham.widthAnchor.constraint(equalToConstant: 10),
            cham.heightAnchor.constraint(equalToConstant: 10),
            cham.trailingAnchor.constraint(equalTo: o.trailingAnchor, constant: 3),
            cham.bottomAnchor.constraint(equalTo: o.bottomAnchor, constant: 3),

            chu.leadingAnchor.constraint(equalTo: o.trailingAnchor, constant: 10),
            chu.centerYAnchor.constraint(equalTo: centerYAnchor),
            chu.trailingAnchor.constraint(lessThanOrEqualTo: huyHieu.leadingAnchor, constant: -6),

            huyHieu.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -8),
            huyHieu.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: Bắt cú bấm

    override func hitTest(_ point: NSPoint) -> NSView? {
        (!isHidden && frame.contains(point)) ? self : nil
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) { khiBam?() }

    override func menu(for event: NSEvent) -> NSMenu? { taoMenu?() }

    override func accessibilityPerformPress() -> Bool { khiBam?(); return true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let cu = vungTheoDoi { removeTrackingArea(cu) }
        let moi = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways], owner: self)
        addTrackingArea(moi)
        vungTheoDoi = moi
    }

    override func mouseEntered(with event: NSEvent) { dangRe = true }
    override func mouseExited(with event: NSEvent) { dangRe = false }

    private func veLai() {
        let nen: NSColor = duocChon ? .controlAccentColor : dangRe ? NSColor.labelColor.withAlphaComponent(0.07) : .clear
        layer?.backgroundColor = nen.cgColor
        ten.textColor = duocChon ? .white : .labelColor
        phu.textColor = duocChon ? NSColor.white.withAlphaComponent(0.8) : .secondaryLabelColor
        cham.layer?.borderColor = (duocChon ? NSColor.controlAccentColor : NSColor.windowBackgroundColor).cgColor
    }

    override func viewDidChangeEffectiveAppearance() { veLai() }

    /// `nhan`: chữ huy hiệu lấy sẵn từ nơi khác (huy hiệu Dock của Zalo PC); có thì dùng thay cho số.
    func hien(_ tk: TaiKhoan, chuaDoc: Int, nhan: String? = nil, dangChay: Bool) {
        o.layer?.backgroundColor = tk.dichVu.mau.cgColor
        hinh.image = NSImage(systemSymbolName: tk.dichVu.bieuTuong, accessibilityDescription: tk.dichVu.ten)
        ten.stringValue = tk.ten
        switch tk.dichVu {
        case .zaloPC:
            let loai = tk.laZaloChinh == true ? "Zalo PC · chính" : "Zalo PC"
            phu.stringValue = dangChay ? loai : loai + " · chưa mở"
        case .viber:
            phu.stringValue = dangChay ? "Viber trên máy" : "Viber trên máy · chưa mở"
        default:
            phu.stringValue = "Bản web"
        }
        cham.isHidden = !(tk.dichVu.laUngDungGoc && dangChay)
        let chu = nhan ?? (chuaDoc > 99 ? "99+" : chuaDoc > 0 ? "\(chuaDoc)" : nil)
        huyHieu.chu = chu
        setAccessibilityLabel("\(tk.ten), \(phu.stringValue)" + (chu.map { ", \($0) tin chưa đọc" } ?? ""))
    }
}

/// Huy hiệu số tin chưa đọc dạng viên thuốc đỏ, như Mail của macOS.
final class NhanHuyHieu: NSView {
    private let nhan = NSTextField(labelWithString: "")

    /// Chữ trên huy hiệu; `nil` hoặc rỗng thì ẩn huy hiệu.
    var chu: String? {
        didSet {
            nhan.stringValue = chu ?? ""
            isHidden = (chu ?? "").isEmpty
            invalidateIntrinsicContentSize()
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.systemRed.cgColor
        layer?.cornerRadius = 9
        nhan.font = .monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        nhan.textColor = .white
        nhan.alignment = .center
        nhan.translatesAutoresizingMaskIntoConstraints = false
        addSubview(nhan)
        NSLayoutConstraint.activate([
            nhan.centerXAnchor.constraint(equalTo: centerXAnchor),
            nhan.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var intrinsicContentSize: NSSize {
        NSSize(width: max(18, nhan.intrinsicContentSize.width + 12), height: 18)
    }
}
