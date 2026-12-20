import AVFoundation
import Contacts
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
    private let channelName = "com.neroband/device_actions"

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
    ) -> Bool {
        return super.application(application, didFinishLaunchingWithOptions: launchOptions)
    }

    func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
        GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
        registerDeviceActionsChannel(messenger: engineBridge.applicationRegistrar.messenger())
    }

    private func registerDeviceActionsChannel(messenger: FlutterBinaryMessenger) {
        let channel = FlutterMethodChannel(
            name: channelName,
            binaryMessenger: messenger
        )

        channel.setMethodCallHandler { [weak self] call, result in
            guard let self = self else {
                result(false)
                return
            }
            let args = call.arguments as? [String: Any] ?? [:]

            switch call.method {
            case "openApp":
                let name = args["name"] as? String ?? ""
                self.openAppByName(name, completion: result)
            case "call":
                let target = args["target"] as? String ?? ""
                self.callTarget(target, completion: result)
            case "sendWhatsApp":
                let target = args["target"] as? String ?? ""
                let text = args["text"] as? String ?? ""
                self.openWhatsAppChat(target, text: text, completion: result)
            case "toggleFlashlight":
                let on = args["on"] as? Bool ?? true
                result(self.setFlashlight(on))
            case "openCamera":
                // iOS does not provide a public URL scheme to launch the system Camera app.
                result(false)
            case "searchYouTube":
                let query = args["query"] as? String ?? ""
                self.searchYouTube(query, completion: result)
            case "searchGoogle":
                let query = args["query"] as? String ?? ""
                self.searchGoogle(query, completion: result)
            case "openMaps":
                let query = args["query"] as? String ?? ""
                self.openMaps(query, completion: result)
            case "openSettings":
                self.openSystemSettings(completion: result)
            default:
                result(FlutterMethodNotImplemented)
            }
        }
    }

    private func normalizeArabic(_ input: String) -> String {
        var s = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let regex = try? NSRegularExpression(pattern: "[\\u064B-\\u065F\\u0670]") {
            s = regex.stringByReplacingMatches(
                in: s,
                range: NSRange(location: 0, length: s.utf16.count),
                withTemplate: ""
            )
        }
        s = s.replacingOccurrences(of: "أ", with: "ا")
            .replacingOccurrences(of: "إ", with: "ا")
            .replacingOccurrences(of: "آ", with: "ا")
            .replacingOccurrences(of: "ة", with: "ه")
            .replacingOccurrences(of: "ى", with: "ي")
        return s.components(separatedBy: .whitespaces).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func openURLString(_ urlString: String, completion: @escaping (Bool) -> Void) {
        guard let url = URL(string: urlString) else {
            completion(false)
            return
        }
        DispatchQueue.main.async {
            UIApplication.shared.open(url, options: [:]) { success in
                completion(success)
            }
        }
    }

    private func openAppByName(_ rawQuery: String, completion: @escaping FlutterResult) {
        let q = normalizeArabic(rawQuery)
        if q.isEmpty {
            completion(false)
            return
        }

        let aliasSchemes: [(String, [String])] = [
            ("واتساب", ["whatsapp://"]),
            ("واتس", ["whatsapp://"]),
            ("whatsapp", ["whatsapp://"]),
            ("يوتيوب", ["youtube://"]),
            ("youtube", ["youtube://"]),
            ("فيسبوك", ["fb://"]),
            ("فيس", ["fb://"]),
            ("facebook", ["fb://"]),
            ("انستجرام", ["instagram://"]),
            ("انستا", ["instagram://"]),
            ("instagram", ["instagram://"]),
            ("تيك توك", ["snssdk1233://"]),
            ("تيكتوك", ["snssdk1233://"]),
            ("tiktok", ["snssdk1233://"]),
            ("تليجرام", ["tg://"]),
            ("تيليجرام", ["tg://"]),
            ("telegram", ["tg://"]),
            ("ماسنجر", ["fb-messenger://"]),
            ("messenger", ["fb-messenger://"]),
            ("خرائط", ["comgooglemaps://", "maps://"]),
            ("maps", ["comgooglemaps://", "maps://"]),
            ("سبوتيفاي", ["spotify://"]),
            ("spotify", ["spotify://"]),
            ("جيميل", ["googlegmail://"]),
            ("gmail", ["googlegmail://"]),
            ("الاعدادات", ["App-Prefs:", UIApplication.openSettingsURLString]),
            ("settings", ["App-Prefs:", UIApplication.openSettingsURLString]),
        ]

        for (keyword, schemes) in aliasSchemes where q.contains(keyword) {
            for scheme in schemes {
                if let url = URL(string: scheme), UIApplication.shared.canOpenURL(url) {
                    DispatchQueue.main.async {
                        UIApplication.shared.open(url, options: [:]) { ok in
                            completion(ok)
                        }
                    }
                    return
                }
            }
        }

        completion(false)
    }

    private func resolvePhoneNumber(_ target: String) -> String? {
        let cleaned = target.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowedChars = CharacterSet(charactersIn: "0123456789+- ()")
        let digitsOnly = cleaned.filter { $0.isNumber || $0 == "+" }
        if digitsOnly.filter({ $0.isNumber }).count >= 3 &&
            cleaned.unicodeScalars.allSatisfy({ allowedChars.contains($0) }) {
            return digitsOnly
        }

        let status = CNContactStore.authorizationStatus(for: .contacts)
        guard status == .authorized else { return nil }

        let store = CNContactStore()
        let keys: [CNKeyDescriptor] = [
            CNContactGivenNameKey as CNKeyDescriptor,
            CNContactFamilyNameKey as CNKeyDescriptor,
            CNContactPhoneNumbersKey as CNKeyDescriptor,
        ]
        let queryNorm = normalizeArabic(cleaned)
        if queryNorm.isEmpty { return nil }

        var partialMatch: String?
        let request = CNContactFetchRequest(keysToFetch: keys)
        do {
            try store.enumerateContacts(with: request) { contact, stop in
                let fullName = self.normalizeArabic("\(contact.givenName) \(contact.familyName)")
                guard !fullName.isEmpty,
                      let firstPhone = contact.phoneNumbers.first?.value.stringValue,
                      !firstPhone.isEmpty else {
                    return
                }
                if fullName == queryNorm {
                    partialMatch = firstPhone
                    stop.pointee = true
                } else if partialMatch == nil &&
                    (fullName.contains(queryNorm) || queryNorm.contains(fullName)) {
                    partialMatch = firstPhone
                }
            }
        } catch {
            return nil
        }
        return partialMatch
    }

    private func callTarget(_ target: String, completion: @escaping FlutterResult) {
        guard let rawNumber = resolvePhoneNumber(target) else {
            completion(false)
            return
        }
        let encoded = rawNumber.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? rawNumber
        openURLString("tel://\(encoded)") { ok in
            completion(ok)
        }
    }

    private func openWhatsAppChat(_ target: String, text: String, completion: @escaping FlutterResult) {
        let encodedText = text.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let urlString: String
        if let rawNumber = resolvePhoneNumber(target) {
            var digits = rawNumber.filter { $0.isNumber }
            // Default Egypt country code if local 01x 11-digit number
            if digits.hasPrefix("0") && digits.count == 11 {
                digits = "2\(digits)"
            }
            urlString = "https://wa.me/\(digits)?text=\(encodedText)"
        } else {
            urlString = "https://wa.me/?text=\(encodedText)"
        }
        openURLString(urlString) { ok in
            completion(ok)
        }
    }

    private func setFlashlight(_ on: Bool) -> Bool {
        guard let device = AVCaptureDevice.default(for: .video), device.hasTorch else {
            return false
        }
        do {
            try device.lockForConfiguration()
            device.torchMode = on ? .on : .off
            device.unlockForConfiguration()
            return true
        } catch {
            return false
        }
    }

    private func searchYouTube(_ query: String, completion: @escaping FlutterResult) {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        openURLString("https://www.youtube.com/results?search_query=\(encoded)") { ok in
            completion(ok)
        }
    }

    private func searchGoogle(_ query: String, completion: @escaping FlutterResult) {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        openURLString("https://www.google.com/search?q=\(encoded)") { ok in
            completion(ok)
        }
    }

    private func openMaps(_ query: String, completion: @escaping FlutterResult) {
        let encoded = query.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        openURLString("maps://?q=\(encoded)") { ok in
            if ok {
                completion(true)
            } else {
                self.openURLString("https://maps.apple.com/?q=\(encoded)") { fallbackOk in
                    completion(fallbackOk)
                }
            }
        }
    }

    private func openSystemSettings(completion: @escaping FlutterResult) {
        openURLString(UIApplication.openSettingsURLString) { ok in
            completion(ok)
        }
    }
}
