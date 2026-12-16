import Foundation
@testable import Keychain
import Security
import XCTest

final class KeychainTests: XCTestCase {
    func testSecurityErrorPropagatesRetainedCFError() throws {
        let domain = "MetatextKeychainTests"
        let suppliedError = try XCTUnwrap(CFErrorCreate(kCFAllocatorDefault, domain as CFString, 19, nil))
        let propagated = LiveKeychain.securityError(Unmanaged.passRetained(suppliedError), fallback: errSecParam)

        XCTAssertTrue((propagated as AnyObject) === suppliedError)
        XCTAssertEqual((propagated as NSError).domain, domain)
        XCTAssertEqual((propagated as NSError).code, 19)
    }

    func testSecurityErrorUsesFallbackStatusWhenNoCFErrorWasSupplied() throws {
        let status = errSecDataNotAvailable
        let error = LiveKeychain.securityError(nil, fallback: status) as NSError
        let message = try XCTUnwrap(SecCopyErrorMessageString(status, nil)) as String

        XCTAssertEqual(error.domain, NSOSStatusErrorDomain)
        XCTAssertEqual(error.code, Int(status))
        XCTAssertEqual(error.localizedDescription, message)
    }
}
