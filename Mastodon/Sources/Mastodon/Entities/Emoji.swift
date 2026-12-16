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
    static func matches(in text: NSAttributedString, emojis: [Emoji]) -> [(range: NSRange, emoji: Emoji)] {
        matchingTokens(in: text, catalog: index(emojis))
    }

    static func index(_ emojis: [Emoji]) -> [String: Emoji] {
        Dictionary(emojis.map { ($0.shortcode, $0) }, uniquingKeysWith: { first, _ in first })
    }

    static func forStatus(_ status: Status, ownAccountID: Account.Id?, localCatalog: [String: Emoji]) -> [Emoji] {
        let displayed = status.displayStatus

        guard displayed.account.id == ownAccountID, !localCatalog.isEmpty else { return displayed.emojis }

        var resolved = displayed.emojis
        var known = Set(resolved.map(\.shortcode))

        for text in [displayed.content.attributed, NSAttributedString(string: displayed.spoilerText)] {
            for (_, emoji) in matchingTokens(in: text, catalog: localCatalog)
                where !emoji.shortcode.contains("@") && known.insert(emoji.shortcode).inserted {
                resolved.append(emoji)
            }
        }

        return resolved
    }

    private static func matchingTokens(in text: NSAttributedString, catalog: [String: Emoji])
        -> [(range: NSRange, emoji: Emoji)] {
        guard !catalog.isEmpty else { return [] }

        let string = text.string
        let scalars = string.unicodeScalars
        var matches = [(range: NSRange, emoji: Emoji)]()
        var openingColon: String.Index?

        for index in scalars.indices where scalars[index] == ":" {
            if let start = openingColon,
               let emoji = catalog[String(string[scalars.index(after: start)..<index])] {
                let range = NSRange(start..<scalars.index(after: index), in: string)
                var isLiteral = false

                text.enumerateAttributes(in: range) { attributes, _, stop in
                    if attributes[.link] != nil || attributes[.mastodonCode] != nil || attributes[.attachment] != nil {
                        isLiteral = true
                        stop.pointee = true
                    }
                }

                if !isLiteral {
                    matches.append((range, emoji))
                }
                openingColon = nil
            } else {
                openingColon = index
            }
        }

        return matches
    }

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

extension KeyedDecodingContainer {
    func decode(_ type: Emoji.ImageCollection.Type, forKey key: Key) throws -> Emoji.ImageCollection {
        (try? decodeIfPresent(type, forKey: key)) ?? Emoji.ImageCollection(wrappedValue: [])
    }
}

private extension Emoji {
    struct ImagePayload: Decodable {
        let shortcode: String?
        let staticUrl: String?
        let url: String?
        let visibleInPicker: Bool
        let category: String?

        private enum CodingKeys: String, CodingKey {
            case shortcode, staticUrl, url, visibleInPicker, category
        }

        init(from decoder: Decoder) {
            let container = try? decoder.container(keyedBy: CodingKeys.self)

            shortcode = try? container?.decode(String.self, forKey: .shortcode)
            staticUrl = try? container?.decode(String.self, forKey: .staticUrl)
            url = try? container?.decode(String.self, forKey: .url)
            visibleInPicker = (try? container?.decode(Bool.self, forKey: .visibleInPicker)) ?? false
            category = try? container?.decode(String.self, forKey: .category)
        }

        var emoji: Emoji? {
            guard let shortcode, !shortcode.isEmpty,
                  shortcode.rangeOfCharacter(from: .whitespacesAndNewlines.union(.controlCharacters)) == nil,
                  !shortcode.contains(":") else { return nil }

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

        private static func imageURL(_ value: String?) -> UnicodeURL? {
            guard let raw = value?.trimmingCharacters(in: .whitespacesAndNewlines),
                  raw.rangeOfCharacter(from: .controlCharacters) == nil,
                  let url = URL(unicodeString: raw),
                  let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
                  let host = url.host, !host.isEmpty else { return nil }

            return UnicodeURL(raw: raw, url: url)
        }
    }
}
