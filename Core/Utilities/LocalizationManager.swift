import Foundation
import SwiftUI

public enum AppLanguage: String, CaseIterable, Identifiable, Sendable {
    case english = "en"
    case vietnamese = "vi"

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .english: return "English"
        case .vietnamese: return "Tiếng Việt"
        }
    }
}

/// Manages instant in-app switching between English and Vietnamese (no restart required).
/// Persists only the non-sensitive language code in UserDefaults.
@MainActor
public final class LocalizationManager: ObservableObject {
    private static let languageKey = "locsign.appLanguage"

    @Published public var language: AppLanguage {
        didSet {
            defaults.set(language.rawValue, forKey: Self.languageKey)
        }
    }

    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let saved = defaults.string(forKey: Self.languageKey),
           let parsed = AppLanguage(rawValue: saved) {
            self.language = parsed
        } else {
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            self.language = preferred.hasPrefix("vi") ? .vietnamese : .english
        }
    }

    public func t(_ key: String) -> String {
        switch language {
        case .vietnamese:
            return Self.vietnameseTable[key] ?? Self.englishTable[key] ?? key
        case .english:
            return Self.englishTable[key] ?? key
        }
    }

    public func toggleLanguage() {
        language = (language == .english) ? .vietnamese : .english
    }

    private static let englishTable: [String: String] = [
        // Tabs
        "tab.my_apps": "My Apps",
        "tab.install": "Install",
        "tab.sources": "Sources",
        "tab.settings": "Settings",

        // Common
        "common.ok": "OK",
        "common.cancel": "Cancel",
        "common.recheck": "Recheck",
        "common.language": "Language",

        // My Apps
        "myapps.title": "My Apps",
        "myapps.search_prompt": "Search apps or Bundle ID",
        "myapps.policy_free": "FREE DEVELOPER POLICY",
        "myapps.local_track": "Local Track",
        "myapps.self_slot_note": "Includes LocSign self-slot • Tap for Account Center",
        "myapps.not_signed_in": "Not Signed In",
        "myapps.quick_pairing": "Pairing",
        "myapps.quick_refresh": "Refresh",
        "myapps.quick_certs": "Certs",
        "myapps.self_badge": "Self App",
        "myapps.self_note": "Active self-slot tracked locally on this device.",
        "myapps.installed_section": "Tracked Apps",

        // Pairing
        "pairing.title": "Pairing Center",
        "pairing.not_paired": "Not Paired",
        "pairing.valid": "Pairing Record Valid",
        "pairing.ios27_title": "On-Device Pairing (iOS 27+)",
        "pairing.ios27_desc": "No computer file import needed on iOS 27+. Tap Start Pairing below for step-by-step Settings instructions.",
        "pairing.legacy_title": "Computer Pairing File Required",
        "pairing.legacy_desc": "This iOS version requires importing a `.mobiledevicepairing` file generated from a computer (Mac/Windows).",
        "pairing.start_button": "Start Pairing",
        "pairing.open_settings": "Open iOS Settings",
        "pairing.import_button": "Import Pairing File",
        "pairing.replace_button": "Replace Pairing File",
        "pairing.remove_button": "Remove Pairing Record",
        "pairing.guide_title": "How to Pair on iOS 27+",
        "pairing.guide_step1": "1. Open iOS Settings.",
        "pairing.guide_step2": "2. Go to Privacy & Security → Developer Mode.",
        "pairing.guide_step3": "3. Choose LocSign Host advertised by the app.",
        "pairing.guide_step4": "4. Complete verification in iOS Settings (real 6-digit PIN requires RemotePairing TLV8/SRP responder).",
        "pairing.have_file_toggle": "Have a computer pairing file instead? (Advanced)",

        // Settings
        "settings.title": "Settings",
        "settings.section_account": "Account & Signing",
        "settings.section_ops": "Operations",
        "settings.section_device": "Device & Storage",
        "settings.section_prefs": "Preferences",
        "settings.section_about": "About",
        "settings.account_center": "Apple Account Center",
        "settings.anisette_center": "Anisette Center",
        "settings.certificates": "Certificates & Profiles",
        "settings.pairing_center": "Pairing Center",
        "settings.airloc_installer": "Setup & Pairing Wizard",
        "settings.sign_out": "Sign Out & Return to Login",
        "settings.return_login": "Return to Sign In Screen",

        // Login
        "login.tagline": "Sign locally. Install freely.",
        "login.sign_in_title": "Sign In with Apple Account",
        "login.sign_in_button": "Sign In",
        "login.continue_offline": "Continue Offline",
        "login.anisette_header": "Anisette Server (Required for Sign In)",
        "login.verify_code": "Verify Code",
        "login.resend": "Resend",

        // Unified Setup Wizard
        "airloc.title": "Setup & Pairing Wizard",
        "airloc.subtitle": "Step-by-step setup to pair your device, check slots & prepare signing.",
        "airloc.step1": "1. Apple ID Account",
        "airloc.step2": "2. Device Pairing",
        "airloc.step3": "3. Apple ID App Slots",
        "airloc.step4": "4. Prepare & Install",
        "airloc.start_install": "Start Setup Checks"
    ]

    private static let vietnameseTable: [String: String] = [
        // Tabs
        "tab.my_apps": "Ứng dụng",
        "tab.install": "Cài đặt",
        "tab.sources": "Nguồn",
        "tab.settings": "Cài đặt chung",

        // Common
        "common.ok": "OK",
        "common.cancel": "Hủy",
        "common.recheck": "Kiểm tra lại",
        "common.language": "Ngôn ngữ",

        // My Apps
        "myapps.title": "Ứng dụng của tôi",
        "myapps.search_prompt": "Tìm ứng dụng hoặc Bundle ID",
        "myapps.policy_free": "TÀI KHOẢN MIỄN PHÍ",
        "myapps.local_track": "Theo dõi cục bộ",
        "myapps.self_slot_note": "Đã tính cả slot LocSign • Chạm để mở Tài khoản",
        "myapps.not_signed_in": "Chưa đăng nhập Apple ID",
        "myapps.quick_pairing": "Ghép nối",
        "myapps.quick_refresh": "Làm mới",
        "myapps.quick_certs": "Chứng chỉ",
        "myapps.self_badge": "App chính",
        "myapps.self_note": "Đang chiếm 1 slot trên tài khoản này (theo dõi cục bộ).",
        "myapps.installed_section": "Ứng dụng đang theo dõi",

        // Pairing
        "pairing.title": "Trung tâm Ghép nối",
        "pairing.not_paired": "Chưa ghép nối",
        "pairing.valid": "Đã lưu file ghép nối hợp lệ",
        "pairing.ios27_title": "Tự ghép nối trên máy (iOS 27+)",
        "pairing.ios27_desc": "iOS 27+ không cần import file từ máy tính. Bấm Bắt đầu ghép nối bên dưới để phát host và mở Cài đặt.",
        "pairing.legacy_title": "Cần file ghép nối từ máy tính",
        "pairing.legacy_desc": "Phiên bản iOS này yêu cầu import file `.mobiledevicepairing` tạo từ máy tính (Mac/Windows).",
        "pairing.start_button": "Bắt đầu ghép nối",
        "pairing.open_settings": "Mở Cài đặt iOS",
        "pairing.import_button": "Import file ghép nối",
        "pairing.replace_button": "Thay thế file ghép nối",
        "pairing.remove_button": "Xóa file ghép nối",
        "pairing.guide_title": "Hướng dẫn ghép nối trên iOS 27+",
        "pairing.guide_step1": "1. Mở ứng dụng Cài đặt (Settings) trên iPhone.",
        "pairing.guide_step2": "2. Vào Quyền riêng tư & Bảo mật → Chế độ nhà phát triển.",
        "pairing.guide_step3": "3. Chọn LocSign Host do ứng dụng phát ra trong Cài đặt.",
        "pairing.guide_step4": "4. Hoàn tất xác thực trong Cài đặt iOS (mã 6 số thật cần thư viện RemotePairing TLV8/SRP).",
        "pairing.have_file_toggle": "Bạn có sẵn file ghép nối từ máy tính? (Nâng cao)",

        // Settings
        "settings.title": "Cài đặt",
        "settings.section_account": "Tài khoản & Ký app",
        "settings.section_ops": "Hoạt động",
        "settings.section_device": "Thiết bị & Bộ nhớ",
        "settings.section_prefs": "Tùy chọn",
        "settings.section_about": "Thông tin",
        "settings.account_center": "Trung tâm Apple Account",
        "settings.anisette_center": "Trung tâm Anisette",
        "settings.certificates": "Chứng chỉ & Profile",
        "settings.pairing_center": "Trung tâm Ghép nối",
        "settings.airloc_installer": "Trình hướng dẫn ghép nối",
        "settings.sign_out": "Đăng xuất & về màn hình đăng nhập",
        "settings.return_login": "Quay lại màn hình đăng nhập",

        // Login
        "login.tagline": "Ký cục bộ. Cài đặt tự do.",
        "login.sign_in_title": "Đăng nhập tài khoản Apple",
        "login.sign_in_button": "Đăng nhập",
        "login.continue_offline": "Tiếp tục ngoại tuyến",
        "login.anisette_header": "Anisette Server (Bắt buộc để đăng nhập)",
        "login.verify_code": "Xác nhận mã",
        "login.resend": "Gửi lại",

        // Unified Setup Wizard
        "airloc.title": "Trình hướng dẫn ghép nối",
        "airloc.subtitle": "Các bước ghép nối thiết bị, kiểm tra slot Apple ID và chuẩn bị ký app.",
        "airloc.step1": "1. Tài khoản Apple ID",
        "airloc.step2": "2. Ghép nối thiết bị",
        "airloc.step3": "3. Kiểm tra Slot Apple ID",
        "airloc.step4": "4. Chuẩn bị & Cài đặt",
        "airloc.start_install": "Bắt đầu kiểm tra"
    ]
}
