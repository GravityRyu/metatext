// Copyright © 2020 Metabolist. All rights reserved.

import Combine
import CombineExpectations
import ServiceLayer
import ServiceLayerMocks
@testable import ViewModels
import XCTest

final class RootViewModelTests: XCTestCase {
    var cancellables = Set<AnyCancellable>()

    func testAddIdentity() throws {
        let uuid = UUID(uuidString: "E621E1F8-C36C-495A-93FC-0C247A3E6E5F")!
        let sut = try RootViewModel(
            environment: .mock(uuid: { uuid }),
            registerForRemoteNotifications: { Empty().setFailureType(to: Error.self).eraseToAnyPublisher() })
        let recorder = sut.$navigationViewModel.record()

        XCTAssertNil(try wait(for: recorder.next(), timeout: 1))

        let addIdentityViewModel = sut.addIdentityViewModel()

        addIdentityViewModel.urlFieldText = "https://mastodon.social"
        addIdentityViewModel.logInTapped()

        let navigationViewModel = try wait(for: recorder.next(), timeout: 1)!

        XCTAssertNotNil(navigationViewModel)
    }

    func testPrivateModeSignsInWithoutRemoteNotifications() throws {
        let notificationClient = UserNotificationClient(
            getNotificationSettings: { _ in XCTFail("Unexpected notification settings request") },
            requestAuthorization: { _, _ in XCTFail("Unexpected notification authorization request") },
            add: UserNotificationClient.mock.add,
            removeDeliveredNotifications: UserNotificationClient.mock.removeDeliveredNotifications,
            delegateEvents: UserNotificationClient.mock.delegateEvents)
        let sut = try RootViewModel(
            environment: .mock(
                userNotificationClient: notificationClient,
                supportsRemotePushNotifications: false),
            registerForRemoteNotifications: {
                XCTFail("Unexpected APNs registration")
                return Empty().eraseToAnyPublisher()
            })
        let recorder = sut.$navigationViewModel.record()

        XCTAssertNil(try wait(for: recorder.next(), timeout: 1))

        let addIdentityViewModel = sut.addIdentityViewModel()
        addIdentityViewModel.urlFieldText = "https://mastodon.social"
        addIdentityViewModel.logInTapped()

        let navigationViewModel = try XCTUnwrap(wait(for: recorder.next(), timeout: 1))

        XCTAssertTrue(navigationViewModel.identityContext.identity.authenticated)
        XCTAssertFalse(navigationViewModel.identityContext.identity.pending)
    }
}
