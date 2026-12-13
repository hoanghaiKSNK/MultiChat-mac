# MultiChat

[![Build và kiểm thử](https://github.com/hoanghaiKSNK/MultiChat-mac/actions/workflows/build.yml/badge.svg)](https://github.com/hoanghaiKSNK/MultiChat-mac/actions/workflows/build.yml)

Nhiều tài khoản nhắn tin trong một cửa sổ trên macOS: Zalo, Messenger, WhatsApp, Telegram, Microsoft Teams, Google Chat và Viber. Viết bằng Swift và AppKit, không dùng Electron.

*A native macOS app (Swift, AppKit) that keeps several messaging accounts in one window. Web services run in isolated WebKit data stores, one per account. The official Zalo PC and Viber desktop apps are docked next to the sidebar through the Accessibility API, including several Zalo PC instances running at the same time. No chat protocol is reimplemented.*

![Cột tài khoản của MultiChat ghép với cửa sổ Zalo PC, nội dung chat đã làm mờ](docs/multichat-zalo.png)

## Vì sao có app này

Tôi là bác sĩ, dùng hai nick Zalo, vài tài khoản Teams và thêm Viber, Google Chat cho công việc. Mỗi dịch vụ một cửa sổ, mỗi nick một trình duyệt thì rất khó theo dõi. Các app gom tin có sẵn chỉ bọc bản web. Các dự án viết lại giao thức Zalo thì có nguy cơ bị khóa tài khoản.

MultiChat chọn cách khác: chỉ bọc lấy bản web và app chính thức của từng dịch vụ. App không đọc nội dung tin nhắn, không gửi dữ liệu đi đâu và không có máy chủ riêng.

## Tính năng

- Mỗi tài khoản một kho đăng nhập riêng (cookie, localStorage), nên hai nick của cùng một dịch vụ không lẫn nhau.
- Mở nhiều bản Zalo PC thật cùng lúc, mỗi bản một thư mục dữ liệu riêng.
- Cửa sổ Zalo PC và Viber được đặt sát cột tài khoản. Kéo hoặc đổi cỡ bên nào thì bên kia theo.
- Bấm một cú để đổi tài khoản hoặc dùng phím tắt toàn cục ⌃⌥1 đến ⌃⌥9 từ bất kỳ app nào.
- Số tin chưa đọc trên từng dòng và trên biểu tượng Dock.
- Tải tệp về thư mục Downloads và chọn tệp để gửi ngay trong khung web.

## Cách làm

Ba mẹo kỹ thuật đáng kể nhất trong mã nguồn:

1. **Tách tài khoản web.** Mỗi tài khoản là một `WKWebView` dùng `WKWebsiteDataStore(forIdentifier:)` riêng. Xem `Sources/HopTinNhan/KhungWeb.swift`.
2. **Mở bản Zalo PC thứ hai.** Zalo luôn ghi dữ liệu vào thư mục nhà của người dùng. App mở Zalo với biến `CFFIXED_USER_HOME` trỏ tới một thư mục nhà giả, nên mỗi bản có dữ liệu riêng. Cách này học từ dự án [zalo-multi-accounts](https://github.com/ducngfi/zalo-multi-accounts). Xem `Sources/HopTinNhan/ZaloGoc.swift`.
3. **Ghép cửa sổ của app khác.** macOS không cho nhúng cửa sổ của app này vào app kia. MultiChat dùng API Trợ năng (`AXUIElement`, `AXObserver`) để đặt cửa sổ Zalo hoặc Viber sát cột và cất các cửa sổ không được chọn ra ngoài màn hình. Xem `Sources/HopTinNhan/GhepCuaSo.swift` và `CuaSoChinh.swift`.

Tên hàm và biến trong mã viết bằng tiếng Việt không dấu.

## Cài đặt

Cần macOS 14 trở lên và Swift 5.10 trở lên (Xcode hoặc Command Line Tools).

```bash
git clone https://github.com/hoanghaiKSNK/MultiChat-mac.git
```

```bash
cd MultiChat-mac && ./build.sh
```

Lệnh build tạo `MultiChat.app` trong thư mục repo. Chưa có bản build sẵn để tải về vì app chưa được ký bằng tài khoản Apple Developer.

Lần đầu chọn một mục Zalo PC hoặc Viber, macOS sẽ hỏi quyền Trợ năng. Cấp quyền trong Cài đặt hệ thống > Quyền riêng tư & Bảo mật > Trợ năng. Không cấp thì các mục web vẫn dùng được, chỉ không ghép được cửa sổ.

Bản build không có chứng chỉ sẽ được ký ad-hoc, nên mỗi lần build lại phải cấp lại quyền Trợ năng. Muốn giữ quyền qua các lần build thì tạo một chứng chỉ ký mã tự ký tên `Hop Tin Nhan Local` trong Keychain.

## Kiểm thử

```bash
./test.sh
```

## Giới hạn đã biết

- Zalo PC và Viber vẫn là cửa sổ riêng của chính chúng: Mission Control hiện hai ô, mỗi app có biểu tượng Dock riêng.
- Mỗi khung web đã đăng nhập dùng khoảng 0,5 đến 1 GB bộ nhớ.
- Số tin chưa đọc mới chắc chắn ở Zalo PC chính, Teams và các trang ghi số ở đầu tiêu đề.
- App bị buộc thoát thì cửa sổ Zalo đang cất nằm ngoài màn hình tới lần mở app kế tiếp.
- Với Teams, app gọi một hàm nội bộ của WebKit để tắt chặn cookie chéo trang cho riêng kho dữ liệu của Teams. Hàm này có thể đổi ở bản macOS sau.
- Viber for Mac chỉ chạy một bản nên chỉ thêm được một mục Viber.

## Quyền riêng tư

Dữ liệu đăng nhập nằm trong kho của WebKit trên máy. Danh sách tài khoản nằm ở `~/Library/Application Support/HopTinNhan/tai-khoan.json`. Nhật ký chẩn đoán ở `~/Library/Logs/HopTinNhan.log` chỉ ghi tên mục được chọn và sự kiện của app, không ghi nội dung tin nhắn.

## Ghi nhận

- Mẹo thư mục nhà giả cho Zalo PC: [ducngfi/zalo-multi-accounts](https://github.com/ducngfi/zalo-multi-accounts).
- Mã nguồn được viết cùng Claude Code.

## Lưu ý

Dự án cá nhân, không liên quan tới Zalo, VNG, Meta, Microsoft, Google, Telegram, WhatsApp hay Rakuten Viber. Tên các dịch vụ thuộc về chủ sở hữu của chúng. Người dùng tự chịu trách nhiệm tuân thủ điều khoản của từng dịch vụ.

## Giấy phép

MIT. Xem tệp [LICENSE](LICENSE).
