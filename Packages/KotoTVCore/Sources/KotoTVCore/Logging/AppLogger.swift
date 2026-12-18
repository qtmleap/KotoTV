import Foundation
import os
import SwiftyBeaver

/// Central logging facade backed by SwiftyBeaver (MIT), following qtmleap's KotatsuCore pattern.
///
/// DEBUG builds: synchronous NSLog console + rotating file via SwiftyBeaver (verbose diagnostics).
/// Release builds: `.info`+ only, routed straight to a lightweight `os.Logger` (no NSLog, no file I/O,
/// and `debug` messages are never even formatted).
public enum AppLogger {
    public static let log = SwiftyBeaver.self

    /// Build-appropriate default minimum level (`.debug` in DEBUG, `.info` in Release).
    public static var defaultMinLevel: Level {
        #if DEBUG
        .debug
        #else
        .info
        #endif
    }

    #if !DEBUG
    private static let osLogger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "KotoTV", category: "app")
    #endif

    public enum Level: Int, Sendable, Comparable {
        case verbose
        case debug
        case info
        case warning
        case error

        public static func < (lhs: Level, rhs: Level) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        fileprivate var sbLevel: SwiftyBeaver.Level {
            switch self {
                case .verbose: .verbose
                case .debug: .debug
                case .info: .info
                case .warning: .warning
                case .error: .error
            }
        }
    }

    private static let bootstrapLock = NSLock()
    private nonisolated(unsafe) static var didBootstrap = false
    private nonisolated(unsafe) static var logFileURL: URL?
    /// Written once under `bootstrapLock` during app launch; read lock-free on the hot path.
    private nonisolated(unsafe) static var minLevel: Level = defaultMinLevel

    public static func bootstrap(minLevel requested: Level = defaultMinLevel) {
        bootstrapLock.lock()
        defer { bootstrapLock.unlock() }
        guard !didBootstrap else { return }
        didBootstrap = true

        #if DEBUG
        minLevel = requested
        let sbLevel = requested.sbLevel
        let console = ConsoleDestination()
        console.minLevel = sbLevel
        console.format = "$DHH:mm:ss.SSS$d [$L] $N.$F:$l $M"
        console.asynchronously = false
        console.useNSLog = true
        console.useTerminalColors = false
        log.addDestination(console)

        let file = FileDestination()
        file.minLevel = sbLevel
        file.format = "$Dyyyy-MM-dd HH:mm:ss.SSS$d [$L] $N.$F:$l $M"
        file.logFileAmount = 5
        file.logFileMaxSize = 1_024 * 1_024
        if let url = makeLogFileURL() {
            file.logFileURL = url
            logFileURL = url
        }
        log.addDestination(file)

        log.info("AppLogger bootstrapped. logFile=\(logFileURL?.path ?? "<none>")")
        #else
        // Release never logs below `.info`, regardless of the requested level.
        minLevel = max(requested, .info)
        #endif
    }

    private static func emit(
        _ level: Level,
        _ message: () -> String,
        file: String,
        function: String,
        line: Int,
    ) {
        guard level >= minLevel else { return }
        #if DEBUG
        log.custom(level: level.sbLevel, message: message(), file: file, function: function, line: line)
        #else
        let text = message()
        switch level {
            case .verbose, .debug: osLogger.debug("\(text, privacy: .public)")
            case .info: osLogger.info("\(text, privacy: .public)")
            case .warning: osLogger.warning("\(text, privacy: .public)")
            case .error: osLogger.error("\(text, privacy: .public)")
        }
        #endif
    }

    public static func debug(
        _ message: @autoclosure () -> String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
    ) {
        emit(.debug, message, file: file, function: function, line: line)
    }

    public static func info(
        _ message: @autoclosure () -> String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
    ) {
        emit(.info, message, file: file, function: function, line: line)
    }

    public static func warning(
        _ message: @autoclosure () -> String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
    ) {
        emit(.warning, message, file: file, function: function, line: line)
    }

    public static func error(
        _ message: @autoclosure () -> String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
    ) {
        emit(.error, message, file: file, function: function, line: line)
    }

    #if DEBUG
    private static func makeLogFileURL() -> URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = caches.appendingPathComponent("KotoTVLogs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("kototv.log")
    }
    #endif
}
