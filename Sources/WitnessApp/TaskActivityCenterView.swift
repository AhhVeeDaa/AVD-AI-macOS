// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AppKit
import AVDCore

struct TaskActivityCenterView: View {
    @ObservedObject var vm: AppViewModel
    @State private var filterStatus: TaskStatus? = nil
    
    var filteredTasks: [StudioTaskRecord] {
        vm.tasks.filter { task in
            filterStatus == nil || task.status == filterStatus
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // Header Bar
            headerBar
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // Sub-Toolbar / Filter Bar
            filterBar
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // Task List
            if filteredTasks.isEmpty {
                emptyState
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredTasks) { task in
                            taskRow(task)
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(WitnessTheme.bgDeep)
    }
    
    private var headerBar: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Activity Centre")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(WitnessTheme.textPrimary)
                Text("Process supervision, task tracking and execution diagnostics")
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textMuted)
            }
            
            Spacer()
            
            Button(action: { vm.refreshState() }) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textSecondary)
                    .padding(5)
                    .background(WitnessTheme.bgElevated)
                    .cornerRadius(5)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(WitnessTheme.bgSurface)
    }
    
    private var filterBar: some View {
        HStack(spacing: 6) {
            filterPill(title: "All (\(vm.tasks.count))", isSelected: filterStatus == nil) {
                filterStatus = nil
            }
            
            ForEach(TaskStatus.allCases, id: \.self) { status in
                let count = vm.tasks.filter { $0.status == status }.count
                if count > 0 {
                    filterPill(title: "\(status.rawValue) (\(count))", isSelected: filterStatus == status) {
                        filterStatus = status
                    }
                }
            }
            
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
        .background(WitnessTheme.bgSurface.opacity(0.5))
    }
    
    private func filterPill(title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(isSelected ? WitnessTheme.cyanAccent.opacity(0.12) : Color.clear)
                .foregroundColor(isSelected ? WitnessTheme.cyanAccent : WitnessTheme.textSecondary)
                .cornerRadius(4)
        }
        .buttonStyle(.plain)
    }
    
    private func taskRow(_ task: StudioTaskRecord) -> some View {
        HStack(alignment: .center, spacing: 12) {
            statusBadge(task.status)
                .frame(width: 80, alignment: .leading)
            
            VStack(alignment: .leading, spacing: 2) {
                Text(task.name)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(WitnessTheme.textPrimary)
                
                Text(task.statusDescription)
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textSecondary)
            }
            
            Spacer()
            
            Text(task.studioId.uppercased())
                .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                .foregroundColor(WitnessTheme.textMuted)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(WitnessTheme.bgElevated)
                .cornerRadius(4)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(WitnessTheme.bgSurface)
        .cornerRadius(6)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(WitnessTheme.borderSubtle, lineWidth: 0.5)
        )
    }
    
    private func statusBadge(_ status: TaskStatus) -> some View {
        HStack(spacing: 5) {
            Circle()
                .fill(statusColor(status))
                .frame(width: 6, height: 6)
            Text(status.rawValue)
                .font(.system(size: 10, weight: .medium))
                .foregroundColor(statusColor(status))
        }
    }
    
    private func statusColor(_ status: TaskStatus) -> Color {
        switch status {
        case .completed: return WitnessTheme.emeraldSignal
        case .running: return WitnessTheme.cyanAccent
        case .failed: return WitnessTheme.redAlert
        case .cancelled: return WitnessTheme.amberAccent
        case .pending: return WitnessTheme.textMuted
        }
    }
    
    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer().frame(height: 80)
            Image(systemName: "tray")
                .font(.system(size: 24))
                .foregroundColor(WitnessTheme.textMuted)
            Text("No operations found")
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(WitnessTheme.textSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}
