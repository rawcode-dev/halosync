// HaloSync — UI/Views/LayoutView.swift
// Dedicated configuration screen for LED layouts.

import SwiftUI

struct LayoutView: View {
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var settings: HaloSyncSettingsStore
    @EnvironmentObject private var monitor: ControllerMonitor

    @State private var draftLayout: CustomLayout = .init()
    @State private var isSaving = false
    @State private var saveStatusMessage: String? = nil
    @State private var saveSucceeded: Bool = true
    
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                
                // Header
                VStack(alignment: .leading, spacing: 4) {
                    Text("LED Mapping")
                        .font(Typography.display)
                    Text("Configure your physical LED layout starting from Bottom Center and moving counter-clockwise. Click Save & Sync to WLED when finished to apply everywhere.")
                        .font(Typography.body)
                        .foregroundStyle(.secondary)
                }

                // WLED LED Count Mismatch Warning
                if let device = monitor.discoveredDevice,
                   device.ledCount > 0,
                   device.ledCount != draftLayout.totalLEDs {
                    HStack(spacing: Spacing.sm) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        Text("Layout totals \(draftLayout.totalLEDs) LEDs, but WLED reports \(device.ledCount) LEDs. Click Save & Sync to WLED below to update.")
                            .font(Typography.caption)
                            .foregroundStyle(.primary)
                        Spacer()
                    }
                    .padding(Spacing.md)
                    .background(Color.haloCard)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.md))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.md)
                            .strokeBorder(Color.yellow.opacity(0.4), lineWidth: 1)
                    )
                }
                
                // Graphical Preview
                LayoutPreviewView(
                    layout: draftLayout,
                    previewImage: env.pipeline.previewImage,
                    showLivePreview: settings.value.showLivePreview,
                    cropTop: settings.value.cropTop,
                    cropBottom: settings.value.cropBottom,
                    cropLeft: settings.value.cropLeft,
                    cropRight: settings.value.cropRight
                )
                .frame(height: 250)
                .padding(.bottom, Spacing.md)
                
                // Tools
                HStack(spacing: Spacing.md) {
                    GlassCard {
                        Toggle("Show Live Preview", isOn: $settings.value.showLivePreview)
                            .font(Typography.bodyMedium)
                            .toggleStyle(SwitchToggleStyle(tint: .haloPrimary))
                    }
                    
                    GlassCard {
                        Toggle("Test on Hardware", isOn: $settings.value.isLayoutTestActive)
                            .font(Typography.bodyMedium)
                            .toggleStyle(SwitchToggleStyle(tint: .haloPrimary))
                    }
                }
                .padding(.bottom, Spacing.sm)
                
                // Screen Capture Config
                VStack(alignment: .leading, spacing: Spacing.md) {
                    Text("CAPTURE BOUNDARIES")
                        .font(Typography.micro)
                        .foregroundStyle(.secondary)
                        .tracking(1.2)
                    
                    GlassCard {
                        VStack(spacing: Spacing.md) {
                            Toggle(isOn: $settings.value.blackBarDetection) {
                                VStack(alignment: .leading) {
                                    Text("Smart Black Bar Detection")
                                        .font(Typography.bodyMedium)
                                    Text("Automatically crops out cinematic letterbox/pillarbox borders")
                                        .font(Typography.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .toggleStyle(SwitchToggleStyle(tint: .haloPrimary))
                            
                            Divider().opacity(0.3)
                            
                            VStack(alignment: .leading, spacing: Spacing.md) {
                                Text("Manual Edge Crop")
                                    .font(Typography.bodyMedium)
                                    .opacity(settings.value.blackBarDetection ? 0.5 : 1.0)
                                Text("Set crop percentages (0-50%) to manually shrink the capture area.")
                                    .font(Typography.caption)
                                    .foregroundStyle(.secondary)
                                    .opacity(settings.value.blackBarDetection ? 0.5 : 1.0)
                                
                                HStack(spacing: Spacing.lg) {
                                    VStack {
                                        Text("Top: \(Int(settings.value.cropTop))%").font(Typography.caption)
                                        Slider(value: $settings.value.cropTop, in: 0...50, step: 1)
                                    }
                                    VStack {
                                        Text("Bottom: \(Int(settings.value.cropBottom))%").font(Typography.caption)
                                        Slider(value: $settings.value.cropBottom, in: 0...50, step: 1)
                                    }
                                }
                                HStack(spacing: Spacing.lg) {
                                    VStack {
                                        Text("Left: \(Int(settings.value.cropLeft))%").font(Typography.caption)
                                        Slider(value: $settings.value.cropLeft, in: 0...50, step: 1)
                                    }
                                    VStack {
                                        Text("Right: \(Int(settings.value.cropRight))%").font(Typography.caption)
                                        Slider(value: $settings.value.cropRight, in: 0...50, step: 1)
                                    }
                                }
                                
                                Button {
                                    Task {
                                        if !env.pipeline.isRunning {
                                            await env.startPipeline()
                                        } else {
                                            await env.restartPipeline()
                                        }
                                    }
                                } label: {
                                    Text("Apply Changes to LEDs")
                                        .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.haloPrimary)
                                .padding(.top, Spacing.sm)
                            }
                            .disabled(settings.value.blackBarDetection)
                        }
                    }
                }
                .padding(.bottom, Spacing.lg)
                
                // Segment Configuration
                VStack(spacing: 0) {
                    layoutRow(title: "Bottom Left (Center to Corner)", bind: \.bottomLeft)
                    Divider().padding(.leading, 16)
                    layoutRow(title: "Bottom Left Corner", bind: \.bottomLeftCorner)
                    Divider().padding(.leading, 16)
                    layoutRow(title: "Left Edge", bind: \.left)
                    Divider().padding(.leading, 16)
                    layoutRow(title: "Top Left Corner", bind: \.topLeftCorner)
                    Divider().padding(.leading, 16)
                    layoutRow(title: "Top Edge", bind: \.top)
                    Divider().padding(.leading, 16)
                    layoutRow(title: "Top Right Corner", bind: \.topRightCorner)
                    Divider().padding(.leading, 16)
                    layoutRow(title: "Right Edge", bind: \.right)
                    Divider().padding(.leading, 16)
                    layoutRow(title: "Bottom Right Corner", bind: \.bottomRightCorner)
                    Divider().padding(.leading, 16)
                    layoutRow(title: "Bottom Right (Corner to Center)", bind: \.bottomRight)
                }
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: Radius.md))
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.md)
                        .stroke(Color.white.opacity(0.1), lineWidth: 1)
                )
                
                // Summary & Save Footer
                VStack(spacing: Spacing.md) {
                    HStack {
                        Text("Total LEDs Configured:")
                            .font(Typography.bodyMedium)
                        Spacer()
                        Text("\(draftLayout.totalLEDs)")
                            .font(Typography.headline)
                            .foregroundStyle(Color.haloPrimary)
                    }

                    HStack(spacing: Spacing.md) {
                        if let status = saveStatusMessage {
                            HStack(spacing: Spacing.xs) {
                                Image(systemName: saveSucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .foregroundStyle(saveSucceeded ? Color.haloSuccess : Color.haloWarning)
                                Text(status)
                                    .font(Typography.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        Spacer()

                        Button {
                            saveAndSync()
                        } label: {
                            HStack(spacing: Spacing.xs) {
                                if isSaving {
                                    ProgressView().scaleEffect(0.6)
                                }
                                Text(isSaving ? "Saving..." : (monitor.discoveredDevice != nil ? "Save & Sync to WLED" : "Save Layout"))
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.haloPrimary)
                        .disabled(isSaving || draftLayout.totalLEDs <= 0)
                    }
                }
                .padding()
                .background(Color(nsColor: .controlBackgroundColor))
                .clipShape(RoundedRectangle(cornerRadius: Radius.md))
            }
            .padding(Spacing.xl)
        }
        .onAppear {
            draftLayout = settings.value.layout
            saveStatusMessage = nil
            env.pipeline.isLayoutTabVisible = true
        }
        .onDisappear {
            env.pipeline.isLayoutTabVisible = false
        }
    }

    private func saveAndSync() {
        isSaving = true
        saveStatusMessage = nil
        let layoutToSave = draftLayout
        settings.value.layout = layoutToSave

        Task {
            if monitor.discoveredDevice != nil {
                let synced = await env.syncLEDCountToWLED(layoutToSave.totalLEDs)
                if synced {
                    saveSucceeded = true
                    saveStatusMessage = "Saved & synced \(layoutToSave.totalLEDs) LEDs to WLED"
                } else {
                    saveSucceeded = false
                    saveStatusMessage = "Saved locally — WLED sync failed"
                }
            } else {
                saveSucceeded = true
                saveStatusMessage = "Saved locally (\(layoutToSave.totalLEDs) LEDs)"
            }
            isSaving = false
        }
    }
    
    @ViewBuilder
    private func layoutRow(title: String, bind: WritableKeyPath<CustomLayout, Int>) -> some View {
        HStack {
            Text(title)
                .font(Typography.body)
            
            Spacer()
            
            let binding = Binding<Int>(
                get: { self.draftLayout[keyPath: bind] },
                set: {
                    self.draftLayout[keyPath: bind] = max(0, $0)
                    self.saveStatusMessage = nil
                }
            )
            
            TextField("", value: binding, format: .number)
                .textFieldStyle(.roundedBorder)
                .frame(width: 60)
                .multilineTextAlignment(.trailing)
            
            Stepper("", value: binding, in: 0...500)
                .labelsHidden()
        }
        .padding(.horizontal, Spacing.lg)
        .padding(.vertical, Spacing.md)
    }
}
