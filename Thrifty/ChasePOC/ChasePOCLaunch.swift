import Foundation

/// The dedicated scheme and test hosts use this route before any Firebase objects exist.
enum ChasePOCLaunch {
    static var isEnabled: Bool {
        #if THRIFTY_LOCAL_CHASE_POC
        return true
        #else
        let environment = ProcessInfo.processInfo.environment
        return ProcessInfo.processInfo.arguments.contains("--chase-notification-poc") ||
            environment["THRIFTY_CHASE_POC_ONLY"] == "1" ||
            environment["XCTestConfigurationFilePath"] != nil ||
            environment["XCTestBundlePath"] != nil
        #endif
    }
}

/// UI access uses the authenticated email, never a user-editable Firestore profile field.
enum NotificationTestAccess {
    static let email = "policepickle727@gmail.com"
    static func allows(authenticatedEmail: String?) -> Bool {
        authenticatedEmail?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == email
    }
}
