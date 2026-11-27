//
//  CampusData.swift
//  CampusFix
//
//  Codable models that match Resources/campus_data.json.
//  JSONDecoder uses the property names to find the matching JSON keys.
//

import Foundation

/// Matches campus_data.json:
/// { "buildings": [ ... ], "categories": [ ... ] }
struct CampusData: Codable {
    let buildings: [String]
    let categories: [String]

    /// Used only if campus_data.json is missing or broken, so the
    /// app keeps working and the user sees a warning instead of a crash.
    static let fallback = CampusData(
        buildings: ["Main Campus"],
        categories: ["Other"]
    )
}

