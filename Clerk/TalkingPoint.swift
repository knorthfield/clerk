import Foundation

struct TalkingPoint: Identifiable, Equatable {
    let id: Int
    let text: String
    var isCovered = false
}
