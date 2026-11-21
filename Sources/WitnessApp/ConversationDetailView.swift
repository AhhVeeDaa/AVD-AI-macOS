// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AVDCore

struct ConversationDetailView: View {
    @ObservedObject var vm: AppViewModel
    @State private var inputText: String = ""
    @FocusState private var isInputFocused: Bool
    
    var body: some View {
        VStack(spacing: 0) {
            // Clean Native Toolbar Header
            headerBar
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // Conversation Body
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 16) {
                        if let messages = vm.activeSession?.messages, !messages.isEmpty {
                            ForEach(messages) { msg in
                                MessageBubbleView(message: msg)
                                    .id(msg.id)
                            }
                        } else {
                            emptyConversationView
                        }
                        
                        if vm.isStreaming {
                            StreamingBubbleView(currentText: vm.currentStreamingText, status: vm.statusMessage)
                                .id("streaming_active")
                        }
                    }
                    .padding(24)
                }
                .onChange(of: vm.activeSession?.messages.count) {
                    if let lastId = vm.activeSession?.messages.last?.id {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(lastId, anchor: .bottom)
                        }
                    }
                }
            }
            
            Divider()
                .background(WitnessTheme.borderSubtle)
            
            // Pending Approval Request (if any)
            if let pending = vm.pendingToolAction {
                approvalBanner(pending)
            }
            
            // Native Input Command Bar
            inputBar
        }
        .background(WitnessTheme.bgDeep)
    }
    
    // MARK: - Header Bar
    private var headerBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(vm.activeSession?.title ?? "Conversation")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(WitnessTheme.textPrimary)
                
                HStack(spacing: 6) {
                    Circle()
                        .fill(vm.isConnected ? WitnessTheme.emeraldSignal : WitnessTheme.amberAccent)
                        .frame(width: 5, height: 5)
                    Text(vm.isConnected ? "Connected to \(vm.modelName)" : "Local Model Offline")
                        .font(.system(size: 10))
                        .foregroundColor(WitnessTheme.textMuted)
                }
            }
            
            Spacer()
            
            // Voice Readback Toggle
            Button(action: {
                vm.voiceEnabled.toggle()
                if !vm.voiceEnabled {
                    vm.voiceManager.stopSpeaking()
                }
            }) {
                HStack(spacing: 4) {
                    Image(systemName: vm.voiceEnabled ? "speaker.wave.2" : "speaker.slash")
                        .font(.system(size: 11))
                    Text(vm.voiceEnabled ? "Voice On" : "Voice Off")
                        .font(.system(size: 11))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(vm.voiceEnabled ? WitnessTheme.cyanAccent.opacity(0.12) : WitnessTheme.bgSurface)
                .foregroundColor(vm.voiceEnabled ? WitnessTheme.cyanAccent : WitnessTheme.textSecondary)
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
            
            // Export Conversation
            Button(action: { vm.saveConversationToFile() }) {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textSecondary)
                    .padding(5)
                    .background(WitnessTheme.bgSurface)
                    .cornerRadius(6)
            }
            .buttonStyle(.plain)
            .help("Export Conversation")
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
        .background(WitnessTheme.bgSurface)
    }
    
    // MARK: - Input Command Bar
    private var inputBar: some View {
        HStack(spacing: 10) {
            TextField("Ask Witness or command a Studio...", text: $inputText)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($isInputFocused)
                .onSubmit {
                    submitMessage()
                }
            
            if vm.isStreaming {
                Button("Stop") {
                    vm.stopGeneration()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(WitnessTheme.redAlert)
                .buttonStyle(.plain)
            } else {
                Button(action: submitMessage) {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 20))
                        .foregroundColor(inputText.trimmingCharacters(in: .whitespaces).isEmpty ? WitnessTheme.textMuted : WitnessTheme.cyanAccent)
                }
                .buttonStyle(.plain)
                .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(WitnessTheme.bgSurface)
    }
    
    private func submitMessage() {
        guard !inputText.trimmingCharacters(in: .whitespaces).isEmpty && !vm.isStreaming else { return }
        let text = inputText
        inputText = ""
        vm.sendMessage(text)
    }
    
    // MARK: - Approval Banner
    private func approvalBanner(_ pending: PendingToolAction) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .foregroundColor(WitnessTheme.amberAccent)
                .font(.system(size: 14))
            
            VStack(alignment: .leading, spacing: 2) {
                Text("Action Approval Required: \(pending.toolName)")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(WitnessTheme.textPrimary)
                Text(pending.argumentsDisplay)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(WitnessTheme.textMuted)
                    .lineLimit(1)
            }
            
            Spacer()
            
            Button("Deny") {
                vm.rejectPendingAction()
            }
            .buttonStyle(.bordered)
            
            Button("Approve") {
                vm.approvePendingAction()
            }
            .buttonStyle(.borderedProminent)
            .tint(WitnessTheme.cyanAccent)
        }
        .padding(12)
        .background(WitnessTheme.amberAccent.opacity(0.1))
    }
    
    private var emptyConversationView: some View {
        VStack(spacing: 12) {
            Spacer().frame(height: 80)
            WitnessKanjiMark(size: 36, glowColor: WitnessTheme.cyanAccent)
            Text("Witness Intelligence")
                .font(.system(size: 16, weight: .semibold))
                .foregroundColor(WitnessTheme.textPrimary)
            Text("Persistent local intelligence across development, film, music, 3D and automated workflows.")
                .font(.system(size: 12))
                .foregroundColor(WitnessTheme.textMuted)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 400)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Message Bubble Component
struct MessageBubbleView: View {
    let message: WitnessMessage
    @State private var didCopy = false
    
    var isUser: Bool { message.role == "user" }
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if !isUser {
                WitnessKanjiMark(size: 16, glowColor: WitnessTheme.cyanAccent)
                    .frame(width: 24, height: 24)
                    .padding(.top, 2)
            } else {
                Spacer(minLength: 60)
            }
            
            VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
                Text(message.content)
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .foregroundColor(WitnessTheme.textPrimary)
                    .textSelection(.enabled)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(isUser ? WitnessTheme.bgElevated : WitnessTheme.bgSurface)
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(WitnessTheme.borderSubtle, lineWidth: 0.5)
                    )
                
                // Copy Action on Hover
                if !isUser {
                    Button(action: {
                        let pb = NSPasteboard.general
                        pb.clearContents()
                        pb.setString(message.content, forType: .string)
                        didCopy = true
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { didCopy = false }
                    }) {
                        HStack(spacing: 3) {
                            Image(systemName: didCopy ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 9))
                            Text(didCopy ? "Copied" : "Copy")
                                .font(.system(size: 9))
                        }
                        .foregroundColor(WitnessTheme.textMuted)
                    }
                    .buttonStyle(.plain)
                    .padding(.leading, 4)
                }
            }
            
            if isUser {
                Image(systemName: "person.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(WitnessTheme.textMuted)
                    .padding(.top, 2)
            } else {
                Spacer(minLength: 60)
            }
        }
    }
}

// MARK: - Streaming Message Bubble
struct StreamingBubbleView: View {
    let currentText: String
    let status: String
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            WitnessKanjiMark(size: 16, glowColor: WitnessTheme.cyanAccent)
                .frame(width: 24, height: 24)
                .padding(.top, 2)
            
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.6)
                    Text(status.isEmpty ? "Synthesizing..." : status)
                        .font(.system(size: 11))
                        .foregroundColor(WitnessTheme.textMuted)
                }
                
                if !currentText.isEmpty {
                    Text(currentText)
                        .font(.system(size: 13))
                        .lineSpacing(3)
                        .foregroundColor(WitnessTheme.textPrimary)
                        .textSelection(.enabled)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(WitnessTheme.bgSurface)
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(WitnessTheme.cyanAccent.opacity(0.3), lineWidth: 0.5)
                        )
                }
            }
            
            Spacer(minLength: 60)
        }
    }
}
