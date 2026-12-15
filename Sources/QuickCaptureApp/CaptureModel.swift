import Foundation
import QuickCaptureCore

extension Destination {
    var label: String {
        switch self {
        case .idea: "Idea"
        case .task: "Task"
        case .link: "Link"
        }
    }
}

@MainActor
final class CaptureModel: ObservableObject {
    enum Status: Equatable {
        case saved(String)
        case failed(String)
    }

    @Published var text = "" {
        didSet {
            if !userPickedDestination { destination = Router.route(text) }
            if case .failed = status { status = nil }
        }
    }
    @Published private(set) var destination: Destination = .idea
    @Published private(set) var userPickedDestination = false
    @Published private(set) var status: Status?
    @Published private(set) var isSaving = false
    /// Bumped each time the panel is shown so the view re-focuses the text field.
    @Published private(set) var focusRequest = 0

    /// Called after a successful save once the confirmation has been shown.
    var onFinished: (() -> Void)?

    private let service: CaptureService
    private var generation = 0

    init(service: CaptureService) {
        self.service = service
    }

    /// The user explicitly chose a destination: auto-routing stops for this capture.
    func pick(_ destination: Destination) {
        userPickedDestination = true
        self.destination = destination
    }

    func reset() {
        generation += 1
        isSaving = false
        status = nil
        userPickedDestination = false
        text = ""
        destination = Router.route("")
    }

    func requestFocus() {
        focusRequest += 1
    }

    func save() {
        guard !isSaving else { return }
        isSaving = true
        status = nil
        let generation = generation
        let text = text
        let destination = destination
        Task {
            do {
                let message = try await service.save(text, to: destination)
                guard generation == self.generation else { return }
                status = .saved(message)
                try? await Task.sleep(for: .milliseconds(800))
                guard generation == self.generation else { return }
                onFinished?()
            } catch {
                guard generation == self.generation else { return }
                isSaving = false
                status = .failed(Self.message(for: error))
            }
        }
    }

    private static func message(for error: Error) -> String {
        if let error = error as? CaptureError, error == .empty {
            return "Type something first."
        }
        if let description = (error as? LocalizedError)?.errorDescription {
            return description
        }
        return error.localizedDescription
    }
}
