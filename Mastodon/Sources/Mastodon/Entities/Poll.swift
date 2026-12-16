// Copyright © 2020 Metabolist. All rights reserved.

import Foundation

public struct Poll: Codable, Hashable {
    public struct Option: Codable, Hashable {
        public var title: String
        public var votesCount: Int?
    }

    public let id: Id
    public let expiresAt: Date?
    public let expired: Bool
    public let multiple: Bool
    public let votesCount: Int
    public let votersCount: Int?
    @DecodableDefault.False public private(set) var voted: Bool
    @DecodableDefault.EmptyList public private(set) var ownVotes: [Int]
    public let options: [Option]
    @Emoji.ImageCollection public var emojis: [Emoji]
}

public extension Poll {
    typealias Id = String

    var participationCount: Int? {
        if let votersCount = votersCount {
            return votersCount
        }

        // GoToSocial reports only the viewer's own votes while option totals are hidden.
        guard options.contains(where: { $0.votesCount != nil }) else { return nil }
        return votesCount
    }
}
