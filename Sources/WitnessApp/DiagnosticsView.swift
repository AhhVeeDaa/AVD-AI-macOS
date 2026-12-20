import SwiftUI
import AppKit
import AVDCore

struct DiagnosticsView: View {
    @ObservedObject var vm: AppViewModel

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Diagnostics").font(.system(size: 15, weight: .semibold)).foregroundColor(WitnessTheme.textPrimary)
                    Text("Provider, model, permissions, tools, storage, and network status")
                        .font(.system(size: 11)).foregroundColor(WitnessTheme.textMuted)
                }
                Spacer()
                Button {
                    vm.runSystemDiagnostics()
                } label: {
                    Label(vm.isRunningDiagnostics ? "Checking…" : "Run diagnostics", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.borderedProminent)
                .disabled(vm.isRunningDiagnostics)
                .tint(WitnessTheme.cyanAccent)
                if !vm.diagnosticEntries.isEmpty {
                    Button("Copy report", systemImage: "doc.on.doc") {
                        let report = SystemDiagnosticsService.shared.formatReport(vm.diagnosticEntries)
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(report, forType: .string)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(20)
            .background(WitnessTheme.bgSurface)
            Divider().background(WitnessTheme.borderSubtle)

            if vm.diagnosticEntries.isEmpty {
                ContentUnavailableView("No diagnostic report yet", systemImage: "stethoscope",
                                       description: Text("Run checks to see which Witness services are ready and what needs attention."))
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(Array(vm.diagnosticEntries.enumerated()), id: \.offset) { _, entry in
                            diagnosticCard(entry)
                        }
                    }
                    .padding(20)
                }
            }
        }
        .background(WitnessTheme.bgDeep)
    }

    private func diagnosticCard(_ entry: DiagnosticEntry) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Circle().fill(color(entry.health)).frame(width: 8, height: 8)
                Text(entry.component).font(.system(size: 12, weight: .semibold)).foregroundColor(WitnessTheme.textPrimary)
                Spacer()
                Text(entry.health.rawValue).font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundColor(color(entry.health))
            }
            Text(entry.observation).font(.system(size: 11)).foregroundColor(WitnessTheme.textSecondary).textSelection(.enabled)
            if let error = entry.error {
                Text(error).font(.system(size: 10, design: .monospaced)).foregroundColor(WitnessTheme.redAlert).textSelection(.enabled)
            }
            if let recommendation = entry.recommendation {
                Label(recommendation, systemImage: "lightbulb")
                    .font(.system(size: 10)).foregroundColor(WitnessTheme.amberAccent).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(WitnessTheme.bgSurface)
        .cornerRadius(8)
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(WitnessTheme.borderSubtle, lineWidth: 0.5))
    }

    private func color(_ health: DiagnosticHealth) -> Color {
        switch health {
        case .healthy: return WitnessTheme.emeraldSignal
        case .degraded, .needsSetup: return WitnessTheme.amberAccent
        case .offline: return WitnessTheme.redAlert
        case .unknown: return WitnessTheme.textMuted
        }
    }
}
