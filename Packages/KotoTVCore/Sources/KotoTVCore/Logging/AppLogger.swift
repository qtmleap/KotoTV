import Foundation
import SwiftyBeaver

/// Central logging facade backed by SwiftyBeaver (MIT), following qtmleap's KotatsuCore pattern.
public enum AppLogger {
    public static let log = SwiftyBeaver.self

    public enum Level: Sendable {
        case verbose
        case debug
        case info
        case warning
        case error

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

    public static func bootstrap(minLevel: Level = .debug) {
        let sbLevel = minLevel.sbLevel
        bootstrapLock.lock()
        defer { bootstrapLock.unlock() }
        guard !didBootstrap else { return }
        didBootstrap = true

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
    }

    public static func debug(
        _ message: @autoclosure () -> String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
    ) {
        log.debug(message(), file: file, function: function, line: line)
    }

    public static func info(
        _ message: @autoclosure () -> String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
    ) {
        log.info(message(), file: file, function: function, line: line)
    }

    public static func warning(
        _ message: @autoclosure () -> String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
    ) {
        log.warning(message(), file: file, function: function, line: line)
    }

    public static func error(
        _ message: @autoclosure () -> String,
        file: String = #file,
        function: String = #function,
        line: Int = #line,
    ) {
        log.error(message(), file: file, function: function, line: line)
    }

    private static func makeLogFileURL() -> URL? {
        guard let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first else {
            return nil
        }
        let dir = caches.appendingPathComponent("KotoTVLogs", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("kototv.log")
    }
}
