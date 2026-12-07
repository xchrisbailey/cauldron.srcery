/// The focused step or checklist state shown inside `RemindersReviewSheet`.
enum RemindersReviewPhase: Equatable, Sendable {
  case setup
  case denied
  case restricted
  case noLists
  case pickDefault(missingTitle: String?)
  case pickOneOff(missingTitle: String?)
  case checklist
}
