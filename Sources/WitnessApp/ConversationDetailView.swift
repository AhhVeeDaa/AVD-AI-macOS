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
                                MessageBubbleView(message: msg, onReplay: {
                                    vm.voiceManager.speak(text: msg.content)
                                })
                                .id(msg.id)
                            }
                        } else {
                            emptyConversationView
                        }
                        
                        // Active Streaming Bubble
                        if vm.isStreaming {
                            StreamingBubbleView(
                                currentText: vm.currentStreamingText,
                                status: vm.statusMessage,
                                startTime: vm.generationStartTime
                            )
                            .id("streaming_active")
                        }
                        
                        // Queued Messages Preview (Never Disappear)
                        if !vm.pendingMessageQueue.isEmpty {
                            ForEach(Array(vm.pendingMessageQueue.enumerated()), id: \.offset) { index, queuedText in
                                queuedMessageRow(text: queuedText, index: index)
                            }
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
                    
                    if let dur = vm.lastResponseDuration {
                        Text("•")
                            .foregroundColor(WitnessTheme.textMuted)
                        Text(String(format: "Last: %.1fs", dur))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundColor(WitnessTheme.cyanAccent)
                    }
                }
            }
            
            Spacer()
            
            // Voice Changer Picker
            HStack(spacing: 4) {
                Image(systemName: "person.wave.2")
                    .font(.system(size: 11))
                    .foregroundColor(WitnessTheme.textMuted)
                
                Picker("", selection: Binding(
                    get: { vm.voiceManager.selectedVoiceIdentifier },
                    set: { vm.voiceManager.setVoice(identifier: $0) }
                )) {
                    ForEach(vm.voiceManager.availableVoices, id: \.identifier) { voice in
                        Text(voice.name).tag(voice.identifier)
                    }
                }
                .pickerStyle(.menu)
                .frame(width: 140)
            }
            
            // Repeat Last Speech Button
            Button(action: {
                vm.voiceManager.replayLastResponse()
            }) {
                HStack(spacing: 4) {
                    Image(systemName: "repeat")
                        .font(.system(size: 10))
                    Text("Repeat")
                        .font(.system(size: 11))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(WitnessTheme.bgSurface)
                .foregroundColor(vm.voiceManager.lastSpokenResponse.isEmpty ? WitnessTheme.textMuted : WitnessTheme.textSecondary)
                .cornerRadius(6)
            }
            .buttonStyle(.plain)
            .disabled(vm.voiceManager.lastSpokenResponse.isEmpty)
            .help("Replay last spoken response")
            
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
            }
            
            Button(action: submitMessage) {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(inputText.trimmingCharacters(in: .whitespaces).isEmpty ? WitnessTheme.textMuted : WitnessTheme.cyanAccent)
            }
            .buttonStyle(.plain)
            .disabled(inputText.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(WitnessTheme.bgSurface)
    }
    
    private func submitMessage() {
        guard !inputText.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let text = inputText
        inputText = ""
        vm.sendMessage(text)
    }
    
    // MARK: - Queued Message Row
    private func queuedMessageRow(text: String, index: Int) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Spacer(minLength: 60)
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 6) {
                    ProgressView().scaleEffect(0.5)
                    Text("Queued (#\(index + 1))")
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(WitnessTheme.amberAccent)
                }
                
                Text(text)
                    .font(.system(size: 13))
                    .lineSpacing(3)
                    .foregroundColor(WitnessTheme.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(WitnessTheme.bgElevated.opacity(0.8))
                    .cornerRadius(8)
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(WitnessTheme.amberAccent.opacity(0.4), lineWidth: 0.5)
                    )
            }
            Image(systemName: "person.circle.fill")
                .font(.system(size: 20))
                .foregroundColor(WitnessTheme.textMuted)
                .padding(.top, 2)
        }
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
    var onReplay: (() -> Void)? = nil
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
                
                // Copy & Repeat Actions on Assistant Message
                if !isUser {
                    HStack(spacing: 8) {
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
                        
                        if let replay = onReplay {
                            Button(action: replay) {
                                HStack(spacing: 3) {
                                    Image(systemName: "speaker.wave.1")
                                        .font(.system(size: 9))
                                    Text("Speak")
                                        .font(.system(size: 9))
                                }
                                .foregroundColor(WitnessTheme.textMuted)
                            }
                            .buttonStyle(.plain)
                        }
                    }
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

// MARK: - Streaming Message Bubble with Real Elapsed-Time Indicator
struct StreamingBubbleView: View {
    let currentText: String
    let status: String
    let startTime: Date?
    
    @State private var elapsedSeconds: Double = 0.0
    @State private var timer: Timer? = nil
    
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
                    
                    // Real-time elapsed timer
                    Text(String(format: "• %.1fs", elapsedSeconds))
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundColor(WitnessTheme.cyanAccent)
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
        .onAppear {
            let start = startTime ?? Date()
            elapsedSeconds = Date().timeIntervalSince(start)
            timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { _ in
                Task { @MainActor in
                    elapsedSeconds = Date().timeIntervalSince(start)
                }
            }
        }
        .onDisappear {
            timer?.invalidate()
            timer = nil
        }
    }
}
