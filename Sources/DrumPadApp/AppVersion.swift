// AppVersion.swift — Reads the app's version string for the grown-ups
// sheet's About section (short version, build number, or fixed fallback).

import Foundation

/// Reads the app's version string for the grown-ups sheet's About section.
///
/// Prefers `CFBundleShortVersionString` (the marketing version, e.g. "1.2")
/// when present and non-empty; falls back to `CFBundleVersion` (the build
/// number) when that is the only key; otherwise returns the fixed fallback
/// `"Version unavailable"`. The `Bundle` parameter is injectable so tests can
/// drive it without the app bundle.
enum AppVersion {
    static let fallback = "Version unavailable"

    static func summary(from bundle: Bundle = .main) -> String {
        if let short = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
           !short.isEmpty {
            return short
        }
        if let build = bundle.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
           !build.isEmpty {
            return build
        }
        return fallback
    }
}
