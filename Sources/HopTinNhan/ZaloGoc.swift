import AppKit
import Foundation

/// Mở thêm bản Zalo PC thật, mỗi bản một thư mục nhà giả.
///
/// Zalo bỏ qua `--user-data-dir` và luôn ghi vào `~/Library/Application Support/ZaloData`.
/// Đặt biến `CFFIXED_USER_HOME` cho tiến trình thì macOS coi thư mục đó là thư mục nhà, nên Zalo
/// ghi vào `<nhà giả>/Library/Application Support/ZaloData`. Cách làm học từ Zalo Switcher
/// (github.com/ducngfi/zalo-multi-accounts).
enum ZaloGoc {
    static let bundleID = "com.vng.zalo"
    static let bundleViber = "com.viber.osx"

    /// App thật của một tài khoản ghép cửa sổ: Zalo hoặc Viber.
    static func ungDung(cua tk: TaiKhoan) -> URL? {
        tk.dichVu == .viber ? NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleViber) : ungDung
    }

    static var ungDung: URL? {
        let macDinh = URL(fileURLWithPath: "/Applications/Zalo.app")
        if FileManager.default.fileExists(atPath: macDinh.path) { return macDinh }
        return NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
    }

    /// Thư mục nhà thật, lấy từ cơ sở dữ liệu người dùng chứ không từ $HOME.
    static var nhaThat: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static var thuMucGoc: URL {
        nhaThat.appendingPathComponent("Library/Application Support/HopTinNhan/zalo-pc", isDirectory: true)
    }

    /// Nhà giả của một tài khoản; `nil` nghĩa là Zalo chính (nhà thật).
    static func nha(cua tk: TaiKhoan) -> URL? {
        tk.laZaloChinh == true ? nil : thuMucGoc.appendingPathComponent(tk.khoDuLieu.uuidString, isDirectory: true)
    }

    static func thuMucDuLieu(cua tk: TaiKhoan) -> URL {
        (nha(cua: tk) ?? nhaThat).appendingPathComponent("Library/Application Support/ZaloData", isDirectory: true)
    }

    /// Dựng nhà giả: thư mục dữ liệu trống, cộng liên kết tới Keychain thật (Zalo giữ khóa mã hóa
    /// ở đó) và các thư mục quen dùng để gửi, lưu tệp.
    static func dungNha(_ nha: URL) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: nha.appendingPathComponent("Library/Application Support"),
                               withIntermediateDirectories: true)
        try fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: nha.path)
        for duongDan in ["Library/Keychains", "Downloads", "Desktop", "Documents", "Pictures", "Movies", "Music"] {
            let lienKet = nha.appendingPathComponent(duongDan)
            let dich = nhaThat.appendingPathComponent(duongDan)
            let daCo = (try? fm.destinationOfSymbolicLink(atPath: lienKet.path)) != nil
                || fm.fileExists(atPath: lienKet.path)
            guard fm.fileExists(atPath: dich.path), !daCo else { continue }
            try fm.createDirectory(at: lienKet.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.createSymbolicLink(at: lienKet, withDestinationURL: dich)
        }
    }

    /// Bản Zalo đang mở thư mục dữ liệu này. Chromium giữ liên kết `SingletonLock` -> "<máy>-<pid>"
    /// suốt thời gian thư mục đang được dùng.
    static func tienTrinh(cua tk: TaiKhoan) -> NSRunningApplication? {
        if tk.dichVu == .viber {
            return NSRunningApplication.runningApplications(withBundleIdentifier: bundleViber)
                .first { !$0.isTerminated }
        }
        let khoa = thuMucDuLieu(cua: tk).appendingPathComponent("SingletonLock").path
        guard let dich = try? FileManager.default.destinationOfSymbolicLink(atPath: khoa),
              let gach = dich.lastIndex(of: "-"),
              let pid = pid_t(dich[dich.index(after: gach)...]),
              let app = NSRunningApplication(processIdentifier: pid),
              app.bundleIdentifier == bundleID, !app.isTerminated
        else { return nil }
        return app
    }

    /// Đang chạy thì đưa lên trước, chưa chạy thì mở.
    static func moHoacDuaLen(_ tk: TaiKhoan) throws {
        if tienTrinh(cua: tk) != nil { return }  // đang chạy: việc đặt vào ô do cửa sổ chính lo
        if tk.dichVu == .viber {
            guard let viber = ungDung(cua: tk) else { throw LoiZalo.khongThayViber }
            try chayOpen(["-a", viber.path])
            return
        }
        guard let zalo = ungDung else { throw LoiZalo.khongThayZalo }
        var thamSo = ["-n", "-a", zalo.path]
        if let nha = nha(cua: tk) {
            try dungNha(nha)
            thamSo += ["--env", "CFFIXED_USER_HOME=\(nha.path)"]
        } else if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).isEmpty {
            thamSo.removeFirst()  // Zalo chính, chưa có bản nào chạy: mở bình thường.
        }
        try chayOpen(thamSo)
    }

    /// Yêu cầu thoát lịch sự, như bấm ⌘Q. Không bao giờ buộc thoát.
    static func thoat(_ tk: TaiKhoan) {
        tienTrinh(cua: tk)?.terminate()
    }

    /// Đưa nhà giả vào Thùng rác (không xóa hẳn). Từ chối nếu Zalo của nó còn chạy.
    static func boVaoThungRac(_ tk: TaiKhoan) throws {
        guard tk.dichVu == .zaloPC, let nha = nha(cua: tk) else { return }
        if tienTrinh(cua: tk) != nil { throw LoiZalo.dangChay }
        guard FileManager.default.fileExists(atPath: nha.path) else { return }
        try FileManager.default.trashItem(at: nha, resultingItemURL: nil)
    }

    private static func chayOpen(_ thamSo: [String]) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        p.arguments = thamSo
        let loi = Pipe()
        p.standardError = loi
        try p.run()
        p.waitUntilExit()
        if p.terminationStatus != 0 {
            let thongBao = String(data: loi.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
            throw LoiZalo.khongMoDuoc(thongBao)
        }
    }
}

enum LoiZalo: LocalizedError {
    case khongThayZalo, khongThayViber, dangChay, khongMoDuoc(String)

    var errorDescription: String? {
        switch self {
        case .khongThayZalo: return "Không tìm thấy Zalo.app trên máy."
        case .khongThayViber: return "Không tìm thấy Viber trên máy. Cài Viber for Mac rồi thử lại."
        case .dangChay: return "Zalo của tài khoản này đang chạy. Thoát nó trước rồi xóa."
        case .khongMoDuoc(let s): return "Không mở được Zalo: \(s)"
        }
    }
}
