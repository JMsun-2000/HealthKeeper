//
//  AppLocale.swift
//  HealthKeeper
//
//  Force Simplified Chinese for bundle strings and in-app system UI where supported.
//

import Foundation

enum AppLocale {
    static let languageCode = "zh-Hans"

    /// Call once at launch, before any UI or `UIImagePickerController` is shown.
    static func applySimplifiedChinese() {
        UserDefaults.standard.set([languageCode], forKey: "AppleLanguages")
        UserDefaults.standard.set([languageCode], forKey: "AppleLocale")
    }
}
