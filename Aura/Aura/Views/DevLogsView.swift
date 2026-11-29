import SwiftUI

struct DevLogsView: View {
    @AuraStateObject private var logger = AppLogger.shared
    @State private var showShareSheet = false
    @State private var exportURL: URL?
    @State private var filterLevel: AppLogger.LogLevel?

    private var filteredEntries: [AppLogger.LogEntry] {
        let entries = logger.entries.reversed()
        guard let level = filterLevel else { return Array(entries) }
        return entries.filter { $0.level == level }
    }

    var body: some View {
        List {
            if filteredEntries.isEmpty {
                Text("No logs yet")
                    .auraForegroundColor(.secondary)
            } else {
                ForEach(filteredEntries) { entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(entry.level.rawValue)
                                .font(.auraCaption2.weight(.bold))
                                .auraForegroundColor(levelColor(entry.level))
                            Text(verbatim: entry.timestamp.auraFormattedHourMinuteSecondFraction())
                                .font(.auraCaption2)
                                .auraForegroundColor(.secondary)
                        }
                        Text(entry.message)
                            .font(.caption)
                            .auraTextSelection(.enabled)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .endsAboveBottomChrome()
        .auraScrollIndicatorsHidden()
        .auraSettingsRowHeight()
        .auraNavigationTitle("dev logs (\(filteredEntries.count))")
        .auraNavigationBarTitleDisplayMode(.inline)
        .auraToolbar {
            if #available(iOS 14.0, *) {
                AuraToolbarItem(placement: .auraTopBarTrailing) {
                AuraMenu {
                    // Filter section
                    AuraSection("Filter") {
                        Button {
                            filterLevel = nil
                        } label: {
                            AuraLabel("All Levels", systemImage: filterLevel == nil ? "checkmark" : "")
                        }
                        ForEach([AppLogger.LogLevel.debug, .info, .warning, .error], id: \.rawValue) { level in
                            Button {
                                filterLevel = filterLevel == level ? nil : level
                            } label: {
                                AuraLabel(level.rawValue, systemImage: filterLevel == level ? "checkmark" : "")
                            }
                        }
                    }
                    AuraSection {
                        Button {
                            let text = logger.exportText()
                            UIPasteboard.general.string = text
                            ToastManager.shared.show(auraLocalized("Logs copied"), icon: "doc.on.doc")
                        } label: {
                            AuraLabel("Copy All", systemImage: "doc.on.doc")
                        }
                        Button {
                            if let url = logger.exportToFile() {
                                exportURL = url
                                showShareSheet = true
                            }
                        } label: {
                            AuraLabel("Export as File", systemImage: "square.and.arrow.up")
                        }
                        Button(role: AuraButtonRole.destructive) {
                            logger.clear()
                        } label: {
                            AuraLabel("Clear Logs", systemImage: "trash")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
            }
        }
        .sheet(isPresented: $showShareSheet) {
            if let url = exportURL {
                ShareSheet(activityItems: [url])
            }
        }
    }

    private func levelColor(_ level: AppLogger.LogLevel) -> Color {
        switch level {
        case .debug: return .gray
        case .info: return .blue
        case .warning: return .orange
        case .error: return .red
        }
    }
}

