// Copyright 2026 Avida Buyombo
// SPDX-License-Identifier: Apache-2.0

import SwiftUI
import AVDCore
import AppKit

struct OnboardingView: View {
    @ObservedObject var vm: AppViewModel
    @Binding var isPresented: Bool
    @State private var currentStep: Int = 0

    init(vm: AppViewModel, isPresented: Binding<Bool>) {
        self.vm = vm
        self._isPresented = isPresented
    }

    var body: some View {
        ZStack {
            WitnessTheme.bgDeep.ignoresSafeArea()

            VStack(spacing: 24) {
                // Header
                HStack(spacing: 12) {
                    WitnessKanjiMark(size: 32, glowColor: WitnessTheme.cyanAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("WITNESS")
                            .font(.system(size: 16, weight: .black, design: .monospaced))
                            .foregroundColor(WitnessTheme.textPrimary)
                        Text("v1.7.0 Public Release")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundColor(WitnessTheme.cyanAccent)
                    }
                    Spacer()
                    Button("Skip Setup") {
                        completeOnboarding()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(WitnessTheme.textMuted)
                }
                .padding(.horizontal, 32)
                .padding(.top, 24)

                Divider().background(WitnessTheme.borderSubtle)

                // Step Carousel
                Group {
                    switch currentStep {
                    case 0:
                        welcomeStep
                    case 1:
                        modelSetupStep
                    case 2:
                        permissionsStep
                    case 3:
                        studiosSummaryStep
                    default:
                        welcomeStep
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.horizontal, 36)

                Divider().background(WitnessTheme.borderSubtle)

                // Bottom Action Bar
                HStack {
                    if currentStep > 0 {
                        Button("Back") {
                            withAnimation { currentStep -= 1 }
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(WitnessTheme.bgElevated)
                        .cornerRadius(6)
                        .foregroundColor(WitnessTheme.textSecondary)
                    }

                    Spacer()

                    // Step Indicator
                    HStack(spacing: 6) {
                        ForEach(0..<4) { idx in
                            Circle()
                                .fill(idx == currentStep ? WitnessTheme.cyanAccent : WitnessTheme.borderSubtle)
                                .frame(width: 6, height: 6)
                        }
                    }

                    Spacer()

                    if currentStep < 3 {
                        Button("Continue") {
                            withAnimation { currentStep += 1 }
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .background(WitnessTheme.cyanAccent)
                        .cornerRadius(6)
                        .foregroundColor(.black)
                        .font(.system(size: 12, weight: .bold))
                    } else {
                        Button("Get Started with Witness") {
                            completeOnboarding()
                        }
                        .buttonStyle(.plain)
                        .padding(.horizontal, 22)
                        .padding(.vertical, 8)
                        .background(WitnessTheme.cyanAccent)
                        .cornerRadius(6)
                        .foregroundColor(.black)
                        .font(.system(size: 12, weight: .bold))
                    }
                }
                .padding(.horizontal, 32)
                .padding(.bottom, 20)
            }
        }
        .frame(width: 680, height: 490)
    }

    private func completeOnboarding() {
        UserDefaults.standard.set(true, forKey: "witness_has_completed_onboarding_v170")
        withAnimation {
            isPresented = false
        }
    }

    // MARK: - Step 0: Welcome
    private var welcomeStep: some View {
        VStack(spacing: 16) {
            Spacer()
            ZStack {
                Circle()
                    .fill(WitnessTheme.cyanAccent.opacity(0.12))
                    .frame(width: 80, height: 80)
                WitnessKanjiMark(size: 48, glowColor: WitnessTheme.cyanAccent)
            }

            Text("Welcome to Witness")
                .font(.system(size: 22, weight: .black))
                .foregroundColor(WitnessTheme.textPrimary)

            Text("Witness is your AI companion for thinking, creating, researching and working.\nBring your models, memory, tools and specialised Studios together in one environment.")
                .font(.system(size: 13, weight: .regular))
                .foregroundColor(WitnessTheme.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)
                .frame(maxWidth: 480)

            VStack(alignment: .leading, spacing: 8) {
                featureBullet(icon: "lock.shield.fill", title: "Local-First Architecture", desc: "Your conversations, memory vault, and outputs stay on your Mac.")
                featureBullet(icon: "sparkles.rectangle.stack.fill", title: "Specialised Studios", desc: "Film, Music, Design, 3D, and Publishing unified under one intelligence.")
                featureBullet(icon: "puzzlepiece.extension.fill", title: "Verifiable Extension Runtime", desc: "Install community and studio extensions with SHA-256 integrity.")
            }
            .padding(.top, 8)
            Spacer()
        }
    }

    // MARK: - Step 1: Model Setup
    private var modelSetupStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("AI Model & Engine")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(WitnessTheme.textPrimary)

            Text("Run an MLX model directly on this Apple Silicon Mac, or connect to Ollama, LM Studio, or another compatible local endpoint.")
                .font(.system(size: 12))
                .foregroundColor(WitnessTheme.textSecondary)

            // Status Card
            HStack(spacing: 12) {
                Circle()
                    .fill(vm.isConnected ? WitnessTheme.emeraldSignal : WitnessTheme.amberAccent)
                    .frame(width: 10, height: 10)
                VStack(alignment: .leading, spacing: 2) {
                    Text(vm.isConnected ? "Connected to Local Engine" : "No Active Local Model Engine Detected")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(WitnessTheme.textPrimary)
                    Text(vm.connectionStatus)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(WitnessTheme.textMuted)
                }
                Spacer()
                Button("Test Connection") {
                    vm.checkConnection()
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(WitnessTheme.bgElevated)
                .cornerRadius(4)
                .foregroundColor(WitnessTheme.cyanAccent)
                .font(.system(size: 11, weight: .semibold))
            }
            .padding(12)
            .background(WitnessTheme.bgElevated.opacity(0.6))
            .cornerRadius(8)
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(WitnessTheme.borderSubtle, lineWidth: 1))

            if !vm.isConnected {
                VStack(alignment: .leading, spacing: 6) {
                    Text("💡 Start without a separate model server:")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(WitnessTheme.cyanAccent)
                    Text("In Settings → Model & Backend, choose On-device MLX and enter `mlx-community/Qwen3-4B-4bit`. Witness downloads and caches the model the first time you chat. You can also use Ollama or LM Studio if you prefer.")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundColor(WitnessTheme.textSecondary)
                        .lineSpacing(2)
                }
                .padding(10)
                .background(WitnessTheme.bgElevated.opacity(0.3))
                .cornerRadius(6)
            }

            Spacer()
        }
        .padding(.top, 10)
    }

    // MARK: - Step 2: Permissions
    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Permissions & Data Control")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(WitnessTheme.textPrimary)

            Text("Witness uses governed permission tiers to safeguard your system.")
                .font(.system(size: 12))
                .foregroundColor(WitnessTheme.textSecondary)

            VStack(spacing: 10) {
                permissionRow(title: "Observe Mode", desc: "Read memory and inspect diagnostic state without modifying files.", active: vm.permissionTier == .observe)
                permissionRow(title: "Assist Mode (Default)", desc: "Draft responses and propose tool actions for user confirmation.", active: vm.permissionTier == .assist)
                permissionRow(title: "Execute Mode", desc: "Allow authorised tools (web research, terminal commands) to run.", active: vm.permissionTier == .execute)
            }

            HStack {
                Text("Current Active Tier:")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(WitnessTheme.textMuted)
                Picker("", selection: $vm.permissionTier) {
                    Text("Observe").tag(PermissionTier.observe)
                    Text("Assist").tag(PermissionTier.assist)
                    Text("Execute").tag(PermissionTier.execute)
                }
                .pickerStyle(.segmented)
                .frame(width: 240)
            }
            .padding(.top, 8)

            Spacer()
        }
        .padding(.top, 10)
    }

    // MARK: - Step 3: Studios Summary
    private var studiosSummaryStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Specialised Studios Ecosystem")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(WitnessTheme.textPrimary)

            Text("Your installation includes 8 specialised capabilities that activate via natural language:")
                .font(.system(size: 12))
                .foregroundColor(WitnessTheme.textSecondary)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                studioBadge(name: "Film Studio", cat: "Creative & Media", icon: "film.fill")
                studioBadge(name: "Music Studio", cat: "Sound & Score", icon: "music.note")
                studioBadge(name: "Design Studio", cat: "Branding & Art", icon: "paintpalette.fill")
                studioBadge(name: "Publishing", cat: "Editorial & Dossiers", icon: "doc.richtext.fill")
                studioBadge(name: "Software Studio", cat: "Engineering & Code", icon: "chevron.left.forwardslash.chevron.right")
                studioBadge(name: "3D Worldbuilding", cat: "Spatial Meshes", icon: "cube.transparent.fill")
            }

            Text("Data Storage Location: ~/Library/Application Support/Witness/")
                .font(.system(size: 10, design: .monospaced))
                .foregroundColor(WitnessTheme.textMuted)
                .padding(.top, 6)

            Spacer()
        }
        .padding(.top, 10)
    }

    // MARK: - Subcomponents
    @ViewBuilder
    private func featureBullet(icon: String, title: String, desc: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 14))
                .foregroundColor(WitnessTheme.cyanAccent)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(WitnessTheme.textPrimary)
                Text(desc)
                    .font(.system(size: 10.5))
                    .foregroundColor(WitnessTheme.textSecondary)
            }
        }
    }

    @ViewBuilder
    private func permissionRow(title: String, desc: String, active: Bool) -> some View {
        HStack(spacing: 12) {
            Image(systemName: active ? "checkmark.circle.fill" : "circle")
                .foregroundColor(active ? WitnessTheme.cyanAccent : WitnessTheme.textMuted)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.system(size: 11.5, weight: .bold))
                    .foregroundColor(WitnessTheme.textPrimary)
                Text(desc)
                    .font(.system(size: 10))
                    .foregroundColor(WitnessTheme.textSecondary)
            }
            Spacer()
        }
        .padding(8)
        .background(WitnessTheme.bgElevated.opacity(active ? 0.8 : 0.3))
        .cornerRadius(6)
    }

    @ViewBuilder
    private func studioBadge(name: String, cat: String, icon: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .foregroundColor(WitnessTheme.cyanAccent)
                .frame(width: 18)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(WitnessTheme.textPrimary)
                Text(cat)
                    .font(.system(size: 9))
                    .foregroundColor(WitnessTheme.textMuted)
            }
            Spacer()
        }
        .padding(8)
        .background(WitnessTheme.bgElevated.opacity(0.5))
        .cornerRadius(6)
    }
}
