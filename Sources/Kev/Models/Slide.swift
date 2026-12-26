import Foundation

struct Slide: Equatable {
    let application: URL
    let document: String
    let documentName: String
    let number: Int
    let notes: String
    let playing: Bool
}

enum AdvanceResult: Int32 {
    case slideChanged, sent, lastSlide
}
