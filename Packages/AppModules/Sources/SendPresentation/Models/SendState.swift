import Domain
import Foundation

struct SendState {
    var isLoading = false
    var isSaving = false
    var isUploadingFile = false
    var isDeleting = false
    /// Outlive their dismissed alert, so a failure never looks like an empty list or endless loading.
    var didFailToLoad = false
    var didFailToOpenSelection = false
    var errorMessage: String?
    var detailErrorMessage: String?
    var linkErrorMessage: String?
    var summaries: [SendSummary] = []
    var selectedSendID: SendID?
    var selectedDetails: SendDetails?
    var draft: SendDraft?
    var pendingDeleteID: SendID?
    var copyFeedbackID: UUID?

    /// A view that already presents a sheet cannot present an alert. The editor shows the message itself.
    var alertErrorMessage: String? { draft == nil ? errorMessage : nil }

    var visibleSummaries: [SendSummary] {
        summaries.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}
