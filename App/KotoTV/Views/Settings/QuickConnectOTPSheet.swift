import KotoTVCore
import SwiftUI

/// Clean 6-digit (3 + 3) Quick Connect OTP approval sheet with automatic submission on 6th digit.
struct QuickConnectOTPSheet: View {
    @Environment(\.dismiss) private var dismiss

    let onApprove: (String) async throws -> String

    @State private var rawCode = ""
    @State private var isSubmitting = false
    @State private var errorMessage: String?
    @FocusState private var isInputFocused: Bool

    private var digits: [Character] {
        Array(rawCode.filter(\.isNumber).prefix(6))
    }

    private var isComplete: Bool {
        digits.count == 6
    }

    private var activeSlotIndex: Int? {
        guard isInputFocused, digits.count < 6 else { return nil }
        return digits.count
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 22) {
                VStack(spacing: 8) {
                    Image(systemName: "key.radiowaves.forward.fill")
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(KotoTheme.signalBlue)

                    Text("Quick Connect")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white)

                    Text("他端末に表示された 6 桁コードを入力")
                        .font(.footnote)
                        .foregroundStyle(KotoTheme.textSecondary)
                        .multilineTextAlignment(.center)
                }

                otpInputField

                if isSubmitting {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small).tint(.white)
                        Text("承認中…")
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(KotoTheme.textSecondary)
                    }
                    .frame(height: 36)
                } else if let errorMessage {
                    VStack(spacing: 10) {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(KotoTheme.liveCrimson)
                            .multilineTextAlignment(.center)

                        Button("やり直す") {
                            rawCode = ""
                            self.errorMessage = nil
                            isInputFocused = true
                        }
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(KotoTheme.signalBlue)
                    }
                } else {
                    Text("6 桁入力すると自動で承認されます")
                        .font(.caption)
                        .foregroundStyle(KotoTheme.textTertiary)
                        .frame(height: 36)
                }

                Spacer(minLength: 0)
            }
            .padding(.horizontal, 24)
            .padding(.top, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            #if os(iOS)
            .toolbarBackground(.hidden, for: .navigationBar)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if #available(iOS 26.0, macOS 26.0, tvOS 26.0, *) {
                        Button(role: .close) { dismiss() }
                    } else {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.body.weight(.bold))
                        }
                        .accessibilityLabel("閉じる")
                    }
                }
            }
            .tint(.white)
        }
        #if os(iOS)
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        #elseif os(macOS)
        .frame(width: 400, height: 300)
        #endif
        .onAppear {
            isInputFocused = true
        }
    }

    private var otpInputField: some View {
        ZStack {
            TextField("", text: $rawCode)
                #if os(iOS) || os(tvOS)
                .keyboardType(.numberPad)
                #endif
                #if os(iOS)
                .textContentType(.oneTimeCode)
                #endif
                .focused($isInputFocused)
                .tint(.clear)
                .foregroundStyle(.clear)
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .disabled(isSubmitting)
                .onChange(of: rawCode) { _, newValue in
                    let filtered = String(newValue.filter(\.isNumber).prefix(6))
                    if filtered != newValue {
                        rawCode = filtered
                    }
                    if errorMessage != nil {
                        errorMessage = nil
                    }
                    if filtered.count == 6, !isSubmitting {
                        submit(code: filtered)
                    }
                }

            HStack(spacing: 16) {
                HStack(spacing: 8) {
                    ForEach(0 ..< 3, id: \.self) { index in
                        otpSlot(at: index)
                    }
                }

                HStack(spacing: 8) {
                    ForEach(3 ..< 6, id: \.self) { index in
                        otpSlot(at: index)
                    }
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                isInputFocused = true
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("6桁のワンタイムコード")
        .accessibilityValue(digits.isEmpty ? String(localized: "未入力") : String(digits))
    }

    private func otpSlot(at index: Int) -> some View {
        let character = index < digits.count ? String(digits[index]) : nil
        let isActive = activeSlotIndex == index
        let borderColor: Color = if errorMessage != nil {
            KotoTheme.liveCrimson.opacity(0.85)
        } else if isActive {
            KotoTheme.signalBlue
        } else {
            KotoTheme.hairline
        }
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)

        return ZStack {
            if let character {
                Text(character)
                    .font(.title2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            } else if isActive {
                BlinkingCaret()
            }
        }
        .frame(width: 44, height: 54)
        .background(isActive ? KotoTheme.signalBlue.opacity(0.10) : KotoTheme.elevatedSurface, in: shape)
        .overlay(shape.strokeBorder(borderColor, lineWidth: isActive ? 1.5 : 1))
        .animation(.snappy(duration: 0.16), value: digits.count)
    }

    private func submit(code: String) {
        guard code.count == 6 else { return }
        isSubmitting = true
        errorMessage = nil
        Task {
            do {
                _ = try await onApprove(code)
                dismiss()
            } catch {
                errorMessage = error.localizedDescription
            }
            isSubmitting = false
        }
    }
}

/// Blinking text caret. Owns its blink state so the 2Hz toggle never re-evaluates the whole OTP sheet.
private struct BlinkingCaret: View {
    @State private var isVisible = true

    var body: some View {
        Capsule()
            .fill(KotoTheme.signalBlue)
            .frame(width: 2, height: 22)
            .opacity(isVisible ? 1 : 0)
            .task {
                while !Task.isCancelled {
                    try? await Task.sleep(for: .milliseconds(530))
                    isVisible.toggle()
                }
            }
    }
}
