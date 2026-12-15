import QuickCaptureCore
import SwiftUI

struct CaptureView: View {
    @ObservedObject var model: CaptureModel
    @FocusState private var fieldFocused: Bool

    private var destinationBinding: Binding<Destination> {
        Binding(get: { model.destination }, set: { model.pick($0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Capture a thought…", text: $model.text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 18))
                .lineLimit(1...4)
                .focused($fieldFocused)
                .disabled(model.isSaving)
                .onSubmit { model.save() }

            HStack(spacing: 12) {
                Picker("Destination", selection: destinationBinding) {
                    ForEach(Destination.allCases, id: \.self) { destination in
                        Text(destination.label).tag(destination)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                .disabled(model.isSaving)

                statusView
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(16)
        .frame(width: 560, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 0.5)
        )
        .onAppear { fieldFocused = true }
        .onChange(of: model.focusRequest) { fieldFocused = true }
    }

    @ViewBuilder
    private var statusView: some View {
        switch model.status {
        case .saved(let message):
            Label(message, systemImage: "checkmark.circle.fill")
                .foregroundStyle(.green)
                .font(.callout)
        case .failed(let message):
            Text(message)
                .foregroundStyle(.red)
                .font(.callout)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
        case nil:
            Text("Return to save · Esc to close")
                .foregroundStyle(.secondary)
                .font(.callout)
        }
    }
}
