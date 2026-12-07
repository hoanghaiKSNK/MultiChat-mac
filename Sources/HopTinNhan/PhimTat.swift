import AppKit
import Carbon.HIToolbox

/// Phím tắt toàn hệ thống ⌃⌥1 ... ⌃⌥9: đổi tài khoản ngay cả khi đang gõ trong cửa sổ Zalo.
/// Dùng RegisterEventHotKey của Carbon vì nó không cần thêm quyền nào (khác với việc nghe bàn phím
/// toàn cục qua NSEvent, vốn cần quyền Giám sát đầu vào).
enum PhimTatToanCuc {
    static var khiBam: ((Int) -> Void)?
    private static var daDangKy: [EventHotKeyRef] = []

    static func dangKy() {
        var loai = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, suKien, _ in
            var ma = EventHotKeyID()
            GetEventParameter(suKien, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &ma)
            let thuTu = Int(ma.id)
            DispatchQueue.main.async { PhimTatToanCuc.khiBam?(thuTu) }
            return noErr
        }, 1, &loai, nil, nil)

        let maPhim = [kVK_ANSI_1, kVK_ANSI_2, kVK_ANSI_3, kVK_ANSI_4, kVK_ANSI_5,
                      kVK_ANSI_6, kVK_ANSI_7, kVK_ANSI_8, kVK_ANSI_9]
        for (i, m) in maPhim.enumerated() {
            var ref: EventHotKeyRef?
            let kq = RegisterEventHotKey(UInt32(m), UInt32(controlKey | optionKey),
                                         EventHotKeyID(signature: 0x4854_4E31, id: UInt32(i)),
                                         GetApplicationEventTarget(), 0, &ref)
            if kq == noErr, let ref { daDangKy.append(ref) }
            else { ghiNhatKy("không đăng ký được phím tắt ⌃⌥\(i + 1): mã \(kq)") }
        }
    }
}
