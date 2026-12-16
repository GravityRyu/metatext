// Copyright © 2020 Metabolist. All rights reserved.

import Foundation

public struct Emoji: Codable, Hashable {
    public let shortcode: String
    public let staticUrl: UnicodeURL
    public let url: UnicodeURL
    public let visibleInPicker: Bool
    public let category: String?
}

public extension Emoji {
    @propertyWrapper
    struct ImageCollection: Codable, Hashable {
        public let wrappedValue: [Emoji]

        public init(wrappedValue: [Emoji]) {
            self.wrappedValue = wrappedValue
        }

        public init(from decoder: Decoder) throws {
            var container = try decoder.unkeyedContainer()
            var emojis = [Emoji]()

            while !container.isAtEnd {
                if let emoji = try container.decode(ImagePayload.self).emoji {
                    emojis.append(emoji)
                }
            }

            wrappedValue = emojis
        }

        public func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(wrappedValue)
        }
    }
}

private extension Emoji {
    struct ImagePayload: Decodable {
        let shortcode: String
        let staticUrl: String?
        let url: String?
        let visibleInPicker: Bool
        let category: String?

        var emoji: Emoji? {
            let staticImage = Self.imageURL(staticUrl)
            let animatedImage = Self.imageURL(url)
            guard let staticUrl = staticImage ?? animatedImage,
                  let url = animatedImage ?? staticImage else { return nil }

            return Emoji(
                shortcode: shortcode,
                staticUrl: staticUrl,
                url: url,
                visibleInPicker: visibleInPicker,
                category: category)
        }

        private static func imageURL(_ raw: String?) -> UnicodeURL? {
            guard let raw = raw, let url = URL(unicodeString: raw),
                  let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
                  let host = url.host, !host.isEmpty else { return nil }

            return UnicodeURL(raw: raw, url: url)
        }
    }
}
