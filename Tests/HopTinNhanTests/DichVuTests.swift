import Foundation
import Testing
@testable import HopTinNhan

@Suite("Dịch vụ và tên miền")
struct DichVuTests {
    @Test("Liên kết trong tên miền của dịch vụ thì mở ngay trong khung")
    func tenMienNoiBo() {
        #expect(DichVu.zalo.laNoiBo(URL(string: "https://chat.zalo.me/")))
        #expect(DichVu.teams.laNoiBo(URL(string: "https://login.microsoftonline.com/common/oauth2")))
        #expect(DichVu.googleChat.laNoiBo(URL(string: "https://accounts.google.com/ServiceLogin")))
    }

    @Test("Liên kết ra ngoài thì không coi là nội bộ")
    func tenMienNgoai() {
        #expect(!DichVu.zalo.laNoiBo(URL(string: "https://example.com/")))
        // Tên miền chỉ giống phần đuôi chữ, không phải tên miền con.
        #expect(!DichVu.zalo.laNoiBo(URL(string: "https://notzalo.me/")))
        #expect(!DichVu.messenger.laNoiBo(URL(string: "https://messenger.com.evil.example/")))
    }

    @Test("Địa chỉ không có máy chủ (about:blank, blob:) được giữ trong khung")
    func khongCoMayChu() {
        #expect(DichVu.telegram.laNoiBo(URL(string: "about:blank")))
        #expect(DichVu.telegram.laNoiBo(nil))
    }

    @Test("Chỉ Zalo PC và Viber là app thật ghép cửa sổ")
    func ungDungGoc() {
        let goc = DichVu.allCases.filter(\.laUngDungGoc)
        #expect(Set(goc) == [.zaloPC, .viber])
        for dv in DichVu.allCases { #expect(dv.laWeb != dv.laUngDungGoc) }
    }

    @Test("Danh sách tài khoản cũ, thiếu trường mới, vẫn đọc được")
    func docTaiKhoanCu() throws {
        let json = #"[{"id":"6D4740F0-1305-48DC-91F5-A465F40FC5BF","ten":"A","dichVu":"zalo","khoDuLieu":"9DF74147-C8DD-4AB0-9468-286DAE8A8B8E"}]"#
        let ds = try JSONDecoder().decode([TaiKhoan].self, from: Data(json.utf8))
        #expect(ds.count == 1)
        #expect(ds[0].laZaloChinh == nil)
    }
}

@Suite("Số tin chưa đọc từ tiêu đề trang")
struct ChuaDocTests {
    @Test(arguments: [("(3) Zalo", 3), ("(12) Messenger", 12), ("(99+) Chat", 99), ("Zalo", 0),
                      ("Zalo (3)", 0), ("", 0), ("() Zalo", 0)])
    func docSo(tieuDe: String, mongDoi: Int) {
        #expect(KhungWeb.soChuaDoc(tuTieuDe: tieuDe) == mongDoi)
    }
}
