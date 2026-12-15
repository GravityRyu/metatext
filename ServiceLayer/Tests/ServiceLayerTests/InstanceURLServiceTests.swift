// Copyright © 2020 Metabolist. All rights reserved.

import CodableBloomFilter
import Combine
import CombineExpectations
@testable import ServiceLayer
@testable import ServiceLayerMocks
import Stubbing
import XCTest

final class InstanceURLServiceTests: XCTestCase {
    func testAddressesWithoutScheme() throws {
        let sut = InstanceURLService(environment: .mock())
        let hostname = try sut.url(text: "unfiltered.instance:8443").get()
        let internationalizedHostname = try sut.url(text: "bücher.example:8443").get()

        XCTAssertEqual(hostname.absoluteString, "https://unfiltered.instance:8443")
        XCTAssertEqual(internationalizedHostname.absoluteString, "https://xn--bcher-kva.example:8443")
    }

    func testMalformedAndNonHTTPSAddresses() {
        let sut = InstanceURLService(environment: .mock())

        for address in ["[invalid", "https://[invalid", "https://", "https:///path",
                        "http://mastodon.social", "http:/mastodon.social", "ftp://mastodon.social"] {
            XCTAssertThrowsError(try sut.url(text: address).get(), address) {
                XCTAssertEqual(($0 as? URLError)?.code, .badURL)
            }
        }
    }

    func testFiltering() throws {
        let sut = InstanceURLService(environment: .mock())

        guard case .success = sut.url(text: "unfiltered.instance") else {
            XCTFail("Expected success")

            return
        }

        guard case let .failure(error) = sut.url(text: "filtered.instance"),
              case InstanceURLError.instanceNotSupported = error
        else {
            XCTFail("Expected instance not supported error")

            return
        }

        guard case let .failure(error) = sut.url(text: "subdomain.filtered.instance"),
              case InstanceURLError.instanceNotSupported = error
        else {
            XCTFail("Expected instance not supported error")

            return
        }
    }
}
