import SwiftUI
import TidalCore

/// A floating card that announces and installs updates.
struct UpdateBanner: View {
    @Environment(Updater.self) private var updater
    @Environment(\.palette) private var p
    @State private var showNotes = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 12) {
                icon
                    .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.headline)
                    if let subtitle {
                        Text(subtitle)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 12)

                buttons
            }

            if case .downloading(_, let progress) = updater.phase {
                ProgressView(value: progress)
                    .progressViewStyle(.linear)
                    .animation(.linear(duration: 0.15), value: progress)
            }

            if showNotes, let notes = releaseNotes {
                ScrollView {
                    Text(notes)
                        .font(.callout)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(maxHeight: 180)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: 520)
        .foregroundStyle(p.text)
        .background(p.card.color, in: .rect(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(p.edge))
        .shadow(color: .black.opacity(p.lift * 1.4), radius: 22, y: 9)
        .animation(.tidal, value: showNotes)
    }

    // MARK: Content

    @ViewBuilder
    private var icon: some View {
        switch updater.phase {
        case .checking, .installing:
            ProgressView().controlSize(.small)
        case .upToDate:
            Image(systemName: "checkmark.seal.fill")
                .font(.title2)
                .foregroundStyle(.green)
                .symbolEffect(.bounce, value: updater.phase)
        case .failed:
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title2)
                .foregroundStyle(.orange)
        default:
            Image(systemName: "arrow.down.circle.fill")
                .font(.title2)
                .foregroundStyle(.tint)
                .symbolEffect(.pulse, isActive: isDownloading)
        }
    }

    private var isDownloading: Bool {
        if case .downloading = updater.phase { return true }
        return false
    }

    private var title: String {
        switch updater.phase {
        case .idle: ""
        case .checking: "Checking for updates…"
        case .upToDate: "Tidal is up to date"
        case .available(let r): "Tidal \(r.version?.description ?? r.tagName) is available"
        case .downloading(let r, _): "Downloading Tidal \(r.version?.description ?? r.tagName)…"
        case .installing: "Installing…"
        case .failed: "Update problem"
        }
    }

    private var subtitle: String? {
        switch updater.phase {
        case .upToDate: "You’re on version \(updater.currentVersion)."
        case .available: "You have \(updater.currentVersion). Tidal will quit and reopen."
        case .installing: "Tidal will reopen in a moment."
        case .failed(let message): message
        default: nil
        }
    }

    private var releaseNotes: AttributedString? {
        guard case .available(let release) = updater.phase,
              let body = release.body?.trimmingCharacters(in: .whitespacesAndNewlines), !body.isEmpty else { return nil }
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        return (try? AttributedString(markdown: body, options: options)) ?? AttributedString(body)
    }

    @ViewBuilder
    private var buttons: some View {
        switch updater.phase {
        case .available(let release):
            HStack(spacing: 8) {
                if releaseNotes != nil {
                    Button(showNotes ? "Hide Notes" : "What’s New") { showNotes.toggle() }
                        .buttonStyle(.borderless)
                }
                Menu("Later") {
                    Button("Remind Me Tomorrow") { updater.dismiss() }
                    Button("Skip This Version") { updater.skip(release) }
                } primaryAction: {
                    updater.dismiss()
                }
                .menuStyle(.button)
                .buttonStyle(.glass)
                .fixedSize()

                Button("Update & Relaunch") {
                    Task { await updater.installAndRelaunch(release) }
                }
                .buttonStyle(.glassProminent)
            }
        case .upToDate, .failed:
            Button("OK") { updater.dismiss() }
                .buttonStyle(.glass)
        default:
            EmptyView()
        }
    }
}
