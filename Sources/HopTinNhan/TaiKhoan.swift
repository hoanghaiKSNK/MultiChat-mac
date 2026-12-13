import Foundation

/// Một dịch vụ nhắn tin có bản web.
enum DichVu: String, Codable, CaseIterable {
    case zalo, messenger, whatsapp, telegram, teams, googleChat
    /// Bản Zalo PC thật, ghép cửa sổ vào vùng bên phải thay vì nhúng web.
    case zaloPC
    /// Viber for Mac. Viber không có bản web nên cũng ghép cửa sổ như Zalo PC; chỉ một bản, dùng nhà thật.
    case viber

    var laWeb: Bool { self != .zaloPC && self != .viber }
    /// App thật ghép cửa sổ cạnh cột (không nhúng được vào trong).
    var laUngDungGoc: Bool { !laWeb }

    var ten: String {
        switch self {
        case .zalo: return "Zalo"
        case .messenger: return "Messenger"
        case .whatsapp: return "WhatsApp"
        case .telegram: return "Telegram"
        case .teams: return "Microsoft Teams"
        case .googleChat: return "Google Chat"
        case .zaloPC: return "Zalo PC"
        case .viber: return "Viber"
        }
    }

    var diaChi: URL {
        switch self {
        case .zalo: return URL(string: "https://chat.zalo.me")!
        case .messenger: return URL(string: "https://www.messenger.com")!
        case .whatsapp: return URL(string: "https://web.whatsapp.com")!
        case .telegram: return URL(string: "https://web.telegram.org/a/")!
        case .teams: return URL(string: "https://teams.microsoft.com/v2/")!
        case .googleChat: return URL(string: "https://accounts.google.com/ServiceLogin?continue=https://mail.google.com/chat/u/0/")!
        case .zaloPC: return URL(string: "https://zalo.me")!
        case .viber: return URL(string: "https://www.viber.com")!
        }
    }

    /// Tên miền được mở ngay trong khung. Liên kết ra ngoài các tên miền này mở bằng trình duyệt mặc định.
    var tenMien: [String] {
        switch self {
        case .zalo: return ["zalo.me", "zalo.vn", "zadn.vn", "zaloapp.com"]
        case .messenger: return ["messenger.com", "facebook.com", "fbcdn.net", "fbsbx.com"]
        case .whatsapp: return ["whatsapp.com", "whatsapp.net"]
        case .telegram: return ["telegram.org", "t.me"]
        // Teams đăng nhập và mở tệp qua nhiều tên miền của Microsoft; giữ hết trong khung để không
        // bị bật sang trình duyệt giữa chừng lúc đăng nhập.
        case .teams: return ["microsoft.com", "microsoftonline.com", "live.com", "office.com", "office.net",
                             "office365.com", "microsoft365.com", "cloud.microsoft", "sharepoint.com",
                             "msauth.net", "msftauth.net", "skype.com"]
        // Đăng nhập Google và tệp đính kèm đi qua vài tên miền của Google; giữ trong khung.
        case .googleChat: return ["google.com", "gstatic.com", "googleusercontent.com", "google.com.vn", "youtube.com"]
        case .zaloPC, .viber: return []
        }
    }

    func laNoiBo(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return true }  // about:blank, blob:...
        return tenMien.contains { host == $0 || host.hasSuffix("." + $0) }
    }
}

/// Một tài khoản = một khung web có kho cookie riêng (định danh bằng `khoDuLieu`).
struct TaiKhoan: Codable, Identifiable {
    var id: UUID
    var ten: String
    var dichVu: DichVu
    /// Định danh kho dữ liệu của WebKit. Giữ nguyên thì giữ phiên đăng nhập.
    var khoDuLieu: UUID
    /// Chỉ với Zalo PC: `true` là bản Zalo chính dùng thư mục nhà thật.
    var laZaloChinh: Bool? = nil
}

/// Đọc và ghi danh sách tài khoản ở ~/Library/Application Support/HopTinNhan/tai-khoan.json
final class SoTaiKhoan {
    private(set) var danhSach: [TaiKhoan] = []
    private let tep: URL

    init() {
        let thuMuc = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HopTinNhan", isDirectory: true)
        try? FileManager.default.createDirectory(at: thuMuc, withIntermediateDirectories: true)
        tep = thuMuc.appendingPathComponent("tai-khoan.json")

        if FileManager.default.fileExists(atPath: tep.path) {
            // Tệp có mà không đọc được thì dừng hẳn, không lặng lẽ tạo danh sách mới đè lên.
            do {
                danhSach = try JSONDecoder().decode([TaiKhoan].self, from: Data(contentsOf: tep))
            } catch {
                fatalError("Không đọc được \(tep.path): \(error)")
            }
        } else {
            danhSach = [
                TaiKhoan(id: UUID(), ten: "Zalo 1", dichVu: .zalo, khoDuLieu: UUID()),
                TaiKhoan(id: UUID(), ten: "Zalo 2", dichVu: .zalo, khoDuLieu: UUID()),
                TaiKhoan(id: UUID(), ten: "Messenger", dichVu: .messenger, khoDuLieu: UUID()),
            ]
            luu()
        }
    }

    func them(_ tk: TaiKhoan) { danhSach.append(tk); luu() }

    func xoa(id: UUID) { danhSach.removeAll { $0.id == id }; luu() }

    func doiTen(id: UUID, thanh ten: String) {
        guard let i = danhSach.firstIndex(where: { $0.id == id }) else { return }
        danhSach[i].ten = ten
        luu()
    }

    private func luu() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        do {
            try enc.encode(danhSach).write(to: tep, options: .atomic)
        } catch {
            NSLog("Không lưu được danh sách tài khoản: \(error)")
        }
    }
}
