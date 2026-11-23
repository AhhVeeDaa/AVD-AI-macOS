// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import Foundation

public struct SystemTemporalContext: Sendable {
    public let localDate: Date
    public let formattedDate: String
    public let formattedTime: String
    public let dayOfWeek: String
    public let timeZoneIdentifier: String
    public let timeZoneAbbreviation: String
    public let timeZoneOffsetHours: Double
    public let utcDateString: String
    public let localeIdentifier: String
    
    public var promptDescription: String {
        """
        [REAL-TIME SYSTEM CLOCK & TEMPORAL CONTEXT]
        - Current Local Time: \(formattedTime)
        - Current Date: \(formattedDate) (\(dayOfWeek))
        - Time Zone: \(timeZoneIdentifier) (\(timeZoneAbbreviation), UTC\(timeZoneOffsetHours >= 0 ? "+" : "")\(String(format: "%.1f", timeZoneOffsetHours)))
        - UTC Timestamp: \(utcDateString)
        - Host Locale: \(localeIdentifier)
        Note: This is the local operating system's verified clock on the user's Apple Silicon Mac.
        """
    }
}

public final class SystemContextService: @unchecked Sendable {
    public static let shared = SystemContextService()
    
    private init() {}
    
    public func getCurrentContext() -> SystemTemporalContext {
        let now = Date()
        let tz = TimeZone.current
        let locale = Locale.current
        
        let dateFmt = DateFormatter()
        dateFmt.locale = locale
        dateFmt.timeZone = tz
        dateFmt.dateStyle = .full
        dateFmt.timeStyle = .none
        let dateStr = dateFmt.string(from: now)
        
        let timeFmt = DateFormatter()
        timeFmt.locale = locale
        timeFmt.timeZone = tz
        timeFmt.dateStyle = .none
        timeFmt.timeStyle = .medium
        let timeStr = timeFmt.string(from: now)
        
        let dayFmt = DateFormatter()
        dayFmt.locale = locale
        dayFmt.timeZone = tz
        dayFmt.dateFormat = "EEEE"
        let dayStr = dayFmt.string(from: now)
        
        let utcFmt = ISO8601DateFormatter()
        utcFmt.timeZone = TimeZone(secondsFromGMT: 0)
        let utcStr = utcFmt.string(from: now)
        
        let offsetHours = Double(tz.secondsFromGMT(for: now)) / 3600.0
        
        return SystemTemporalContext(
            localDate: now,
            formattedDate: dateStr,
            formattedTime: timeStr,
            dayOfWeek: dayStr,
            timeZoneIdentifier: tz.identifier,
            timeZoneAbbreviation: tz.abbreviation(for: now) ?? "GMT",
            timeZoneOffsetHours: offsetHours,
            utcDateString: utcStr,
            localeIdentifier: locale.identifier
        )
    }
}
