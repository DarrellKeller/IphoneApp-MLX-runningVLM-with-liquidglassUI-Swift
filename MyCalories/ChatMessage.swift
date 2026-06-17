import Foundation
import UIKit

struct ChatMessage: Identifiable, Equatable {
    enum Role: Equatable {
        case user
        case assistant
    }

    let id: UUID
    let role: Role
    var text: String
    var imageURL: URL?

    init(id: UUID = UUID(), role: Role, text: String, imageURL: URL? = nil) {
        self.id = id
        self.role = role
        self.text = text
        self.imageURL = imageURL
    }

    var image: UIImage? {
        guard let imageURL else { return nil }
        return UIImage(contentsOfFile: imageURL.path)
    }
}
