import Foundation

enum DevGreeting {
    static let night = [
        "Still up. Admirable. Unwise.",
        "Three am. Show me the stack trace.",
        "Prod is quiet. That will not last.",
        "Coffee number five. Same null pointer.",
        "Shipping now would be a choice.",
        "What broke while everyone else slept?",
        "Git blame looks worse after midnight.",
        "One more commit. We both know better.",
    ]

    static let morning = [
        "Standup soon. Have an actual update.",
        "Coffee first. The rest is negotiable.",
        "Overnight CI failed. Shocking, truly.",
        "What did prod do while you slept?",
        "The docs exist. Reading them is optional.",
        "Forty unread threads. All about your deploy.",
        "Someone merged at 2am. Brave of them.",
        "Works on your machine. We will see.",
    ]

    static let afternoon = [
        "The 2pm slump is not a bug.",
        "Another meeting. Could have been a revert.",
        "Tech debt called. You let it ring.",
        "Rewriting it in Rust can wait.",
        "Your PR has comments. None are kind.",
        "Context switched twice. Neither thread survived.",
        "A TODO from 2019 remains undefeated.",
        "Flaky tests again. Pretend to be surprised.",
    ]

    static let evening = [
        "Leave it for morning you to regret.",
        "On-call starts soon. Condolences in advance.",
        "One more refactor. Then you may eat.",
        "Nothing good ships after this hour.",
        "The incident channel is already warm.",
        "Tomorrow's standup will not like this.",
        "The pager knows your evening plans.",
    ]

    static let friday = "Shipping on Friday. A classic move."

    static func lines(at date: Date, calendar: Calendar = .current) -> [String] {
        let hour = calendar.component(.hour, from: date)
        let isFriday = calendar.component(.weekday, from: date) == 6
        switch hour {
        case 0..<5: return night
        case 5..<12: return morning
        case 12..<18: return isFriday ? afternoon + [friday] : afternoon
        default: return isFriday ? evening + [friday] : evening
        }
    }

    static func pick(at date: Date = .now) -> String {
        lines(at: date).randomElement() ?? "What can I help you with?"
    }
}
