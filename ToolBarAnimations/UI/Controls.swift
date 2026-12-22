import SwiftUI

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.subheadline.weight(.semibold))
    }
}

/// A titled group of rows on a soft rounded background.
struct Card<Content: View>: View {
    let title: String?
    let content: Content

    init(_ title: String?, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { SectionTitle(title) }
            VStack(alignment: .leading, spacing: 11) { content }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 12, style: .continuous))
        }
    }
}

enum ValueFormat {
    case percent, times, whole, points, seconds, milliseconds, hertz

    func string(_ value: Double) -> String {
        switch self {
        case .percent: "\(Int((value * 100).rounded()))%"
        case .times: value.formatted(.number.precision(.fractionLength(2))) + "×"
        case .whole: "\(Int(value.rounded()))"
        case .points: value.formatted(.number.precision(.fractionLength(value < 20 ? 1 : 0))) + " pt"
        case .milliseconds: "\(Int((value * 1_000).rounded())) ms"
        case .hertz: value < 1_000 ? "\(Int(value)) Hz" : (value / 1_000).formatted(.number.precision(.fractionLength(1))) + " kHz"
        case .seconds: value.formatted(.number.precision(.fractionLength(value < 10 ? 1 : 0))) + " s"
        }
    }
}

struct SliderRow: View {
    let title: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let format: ValueFormat
    /// Above 1 gives small values more of the slider's travel.
    let curve: Double

    init(_ title: String, _ value: Binding<Double>, in range: ClosedRange<Double>, format: ValueFormat, curve: Double = 1) {
        self.title = title
        _value = value
        self.range = range
        self.format = format
        self.curve = curve
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 84, alignment: .leading)
            Slider(value: position, in: 0...1) { Text(title) }
                .labelsHidden()
                .controlSize(.small)
                .accessibilityValue(format.string(value))
            Text(format.string(value))
                .monospacedDigit()
                .foregroundStyle(.tertiary)
                .font(.caption)
                .frame(width: 48, alignment: .trailing)
        }
        .font(.callout)
    }

    private var position: Binding<Double> {
        let span = range.upperBound - range.lowerBound
        return Binding {
            pow(((value - range.lowerBound) / span).clamped(to: 0...1), 1 / curve)
        } set: {
            value = range.lowerBound + pow($0, curve) * span
        }
    }
}

struct ToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    init(_ title: String, _ isOn: Binding<Bool>) {
        self.title = title
        _isOn = isOn
    }

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            Toggle(title, isOn: $isOn)
                .toggleStyle(.switch)
                .controlSize(.mini)
                .labelsHidden()
        }
        .font(.callout)
    }
}

struct PickerRow<Value: Hashable & Identifiable>: View {
    let title: String
    @Binding var selection: Value
    let options: [Value]
    let name: KeyPath<Value, String>

    init(_ title: String, _ selection: Binding<Value>, _ options: [Value], _ name: KeyPath<Value, String>) {
        self.title = title
        _selection = selection
        self.options = options
        self.name = name
    }

    var body: some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 84, alignment: .leading)
            Picker(title, selection: $selection) {
                ForEach(options) { Text($0[keyPath: name]).tag($0) }
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }
        .font(.callout)
    }
}

/// Like `PickerRow` for named options; long lists become a menu.
struct ChoiceRow: View {
    let title: String
    let options: [String]
    @Binding var selection: Int

    var body: some View {
        HStack(spacing: 10) {
            Text(title).frame(width: 84, alignment: .leading)
            let picker = Picker(title, selection: $selection) {
                ForEach(options.indices, id: \.self) { Text(options[$0]).tag($0) }
            }.labelsHidden()
            if options.count <= 4 { picker.pickerStyle(.segmented) } else { picker.pickerStyle(.menu) }
        }
        .font(.callout)
    }
}

extension Binding where Value == RGBA {
    var swiftUI: Binding<Color> {
        Binding<Color>(get: { wrappedValue.color }, set: { wrappedValue = RGBA($0) })
    }
}
