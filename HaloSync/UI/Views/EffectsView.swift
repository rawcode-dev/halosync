// HaloSync — UI/Views/EffectsView.swift
// Effect browser and selector.
// Each effect shown as a preview card with animated color swatch.

import SwiftUI

struct EffectsView: View {
    @EnvironmentObject private var effectsEngine: EffectsEngine
    @EnvironmentObject private var settings: HaloSyncSettingsStore
    @EnvironmentObject private var env: AppEnvironment
    @EnvironmentObject private var pipeline: AmbientPipeline

    @State private var time: Double = 0
    @State private var showAllWLEDEffects = false
    @State private var wledSearchQuery = ""
    @State private var selectedPaletteID: Int = 0
    @State private var selectedDynamicEffectID: Int? = nil
    @State private var effectUpdateTask: Task<Void, Never>? = nil
    @State private var isViewVisible = false
    private let timer = Timer.publish(every: 1.0/30.0, on: .main, in: .common).autoconnect()

    private func scheduleEffectUpdate() {
        effectUpdateTask?.cancel()
        effectUpdateTask = Task {
            try? await Task.sleep(for: .milliseconds(100))
            guard !Task.isCancelled else { return }
            if let fxID = selectedDynamicEffectID {
                await env.applyWLEDEffect(
                    fxID: fxID,
                    paletteID: env.wledPalettes.isEmpty ? nil : selectedPaletteID
                )
            } else {
                await env.applyHardwareEffect()
            }
        }
    }
    
    private var solidColorBinding: Binding<Color> {
        Binding(
            get: {
                let c = settings.value.solidColor
                return Color(red: Double(c.x), green: Double(c.y), blue: Double(c.z))
            },
            set: { newColor in
                if let nsColor = NSColor(newColor).usingColorSpace(.deviceRGB) {
                    settings.value.solidColor = SIMD3<Float>(
                        Float(nsColor.redComponent),
                        Float(nsColor.greenComponent),
                        Float(nsColor.blueComponent)
                    )
                    if settings.value.activeMode == .effects && settings.value.activeEffectID == "com.halosync.effect.static" {
                        scheduleEffectUpdate()
                    }
                }
            }
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: Spacing.xs) {
                    Text("Effects")
                        .font(Typography.title)
                    Text("Choose a standalone lighting effect")
                        .font(Typography.body)
                        .foregroundStyle(.secondary)
                }

                if settings.value.activeMode != .effects {
                    HStack {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.yellow)
                        Text("Screen Sync is currently active. Selecting an effect will override it.")
                            .font(Typography.bodyMedium)
                            .foregroundStyle(.secondary)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.haloCard)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.md))
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.md)
                            .strokeBorder(Color.yellow.opacity(0.3), lineWidth: 1)
                    )
                }
                if settings.value.activeMode == .effects {
                    activeEffectControls
                }

                LazyVGrid(
                    columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.md), count: 3),
                    spacing: Spacing.md
                ) {
                    ForEach(EffectsEngine.allEffects, id: \.id) { effect in
                        EffectCard(
                            effect: effect,
                            time: time,
                            isSelected: settings.value.activeMode == .effects
                                && selectedDynamicEffectID == nil
                                && settings.value.activeEffectID == effect.id
                        ) {
                            let needsManualApply = settings.value.activeMode == .effects
                                && settings.value.activeEffectID == effect.id
                            withAnimation(Anim.snap) {
                                selectedDynamicEffectID = nil
                                settings.value.activeMode = .effects
                                settings.value.activeEffectID = effect.id
                            }
                            if needsManualApply {
                                Task {
                                    await env.stopPipeline()
                                    await env.applyHardwareEffect()
                                }
                            }
                        }
                    }
                }

                wledCatalogSection
            }
            .padding(Spacing.xl)
        }
        .navigationTitle("Effects")
        .onAppear { isViewVisible = true }
        .onDisappear {
            isViewVisible = false
            effectUpdateTask?.cancel()
        }
        .onReceive(timer) { _ in
            guard isViewVisible else { return }
            time += 1.0/30.0
        }
        .task {
            if env.wledEffects.isEmpty || env.wledPalettes.isEmpty {
                await env.fetchWLEDCatalog()
            }
        }
    }

    private var filteredWLEDEffects: [(id: Int, name: String)] {
        let indexed = env.wledEffects.enumerated().map { (id: $0.offset, name: $0.element) }
        let query = wledSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return indexed }
        return indexed.filter { $0.name.localizedCaseInsensitiveContains(query) }
    }

    private var wledCatalogSection: some View {
        DisclosureGroup(isExpanded: $showAllWLEDEffects) {
            VStack(alignment: .leading, spacing: Spacing.md) {
                if env.wledEffects.isEmpty {
                    HStack {
                        Text("Connect to your WLED controller to load all effects and palettes.")
                            .font(Typography.caption)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Button("Refresh") {
                            Task { await env.fetchWLEDCatalog() }
                        }
                        .buttonStyle(.bordered)
                    }
                } else {
                    HStack(spacing: Spacing.md) {
                        TextField("Search \(env.wledEffects.count) effects...", text: $wledSearchQuery)
                            .textFieldStyle(.roundedBorder)

                        if !env.wledPalettes.isEmpty {
                            Picker("Palette", selection: $selectedPaletteID) {
                                ForEach(Array(env.wledPalettes.enumerated()), id: \.offset) { idx, name in
                                    Text(name).tag(idx)
                                }
                            }
                            .frame(maxWidth: 220)
                        }
                    }

                    ScrollView {
                        LazyVGrid(
                            columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.sm), count: 3),
                            spacing: Spacing.sm
                        ) {
                            ForEach(filteredWLEDEffects, id: \.id) { item in
                                Button {
                                    selectedDynamicEffectID = item.id
                                    settings.value.activeEffectID = nil
                                    settings.value.activeMode = .effects
                                    Task {
                                        await env.stopPipeline()
                                        await env.applyWLEDEffect(
                                            fxID: item.id,
                                            paletteID: env.wledPalettes.isEmpty ? nil : selectedPaletteID
                                        )
                                    }
                                } label: {
                                    HStack {
                                        Text(item.name)
                                            .font(Typography.captionMed)
                                            .lineLimit(1)
                                            .foregroundStyle(selectedDynamicEffectID == item.id ? .primary : .secondary)
                                        Spacer()
                                    }
                                    .padding(.horizontal, Spacing.sm)
                                    .padding(.vertical, Spacing.xs + 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: Radius.sm)
                                            .fill(selectedDynamicEffectID == item.id ? Color.haloPrimary.opacity(0.2) : Color.haloCard)
                                            .overlay(
                                                RoundedRectangle(cornerRadius: Radius.sm)
                                                    .strokeBorder(selectedDynamicEffectID == item.id ? Color.haloPrimary.opacity(0.6) : Color.haloBorder, lineWidth: 1)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .frame(maxHeight: 240)
                }
            }
            .padding(.top, Spacing.sm)
        } label: {
            HStack {
                Image(systemName: "waveform")
                    .foregroundStyle(.haloPrimary)
                Text("All WLED Effects & Palettes")
                    .font(Typography.headline)
                if !env.wledEffects.isEmpty {
                    Text("(\(env.wledEffects.count))")
                        .font(Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(Spacing.md)
        .background(
            RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                .fill(Color.haloCard)
                .overlay(
                    RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                        .strokeBorder(Color.haloBorder, lineWidth: 1)
                )
        )
    }
    
    private var activeEffectControls: some View {
        GlassCard {
            VStack(spacing: Spacing.md) {
                if settings.value.activeEffectID == "com.halosync.effect.static" {
                    HStack(spacing: Spacing.md) {
                        ColorPicker("", selection: solidColorBinding, supportsOpacity: false)
                            .labelsHidden()
                            .scaleEffect(1.2)
                            .padding(.leading, Spacing.xs)
                        
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Effect Color")
                                .font(Typography.bodyMedium)
                            Text("Permanent hardware fallback color")
                                .font(Typography.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    Divider().opacity(0.5).padding(.vertical, Spacing.xs)
                }

                HaloSlider(
                    title: "Brightness",
                    value: Binding(
                        get: { settings.value.brightness },
                        set: { v in
                            settings.value.brightness = v
                            scheduleEffectUpdate()
                        }
                    ),
                    accentColors: [.haloPrimary, .haloAccent],
                    icon: "sun.max.fill"
                )
                .animation(.interactiveSpring, value: settings.value.brightness)
                
                Divider().opacity(0.5).padding(.vertical, Spacing.xs)
                
                HaloSlider(
                    title: "Effect Speed",
                    value: Binding(
                        get: { settings.value.effectSpeed },
                        set: { v in
                            settings.value.effectSpeed = v
                            scheduleEffectUpdate()
                        }
                    ),
                    accentColors: [.haloAccent, .haloPrimary],
                    icon: "hare.fill"
                )
                .animation(.interactiveSpring, value: settings.value.effectSpeed)
                
                Divider().opacity(0.5).padding(.vertical, Spacing.xs)
                
                HaloSlider(
                    title: "Effect Intensity",
                    value: Binding(
                        get: { settings.value.effectIntensity },
                        set: { v in
                            settings.value.effectIntensity = v
                            scheduleEffectUpdate()
                        }
                    ),
                    accentColors: [.haloPrimary, .haloSuccess],
                    icon: "flame.fill"
                )
                .animation(.interactiveSpring, value: settings.value.effectIntensity)
            }
        }
    }
}

// MARK: - EffectCard

struct EffectCard: View {
    let effect: any AmbientEffectProtocol
    let time: Double
    let isSelected: Bool
    let action: () -> Void

    @State private var isHovered = false

    private var previewColors: [Color] {
        let frame = effect.next(ledCount: 24, time: time, brightness: 1.0)
        return frame.colors.map { $0.swiftUIColor }
    }

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: Spacing.sm) {
                // Animated color preview strip
                GeometryReader { geo in
                    HStack(spacing: 0) {
                        ForEach(Array(previewColors.enumerated()), id: \.offset) { _, color in
                            Rectangle()
                                .fill(color)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: Radius.sm))
                }
                .frame(height: 56)

                HStack {
                    Image(systemName: effect.symbolName)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(isSelected ? .haloPrimary : .secondary)
                    Text(effect.name)
                        .font(Typography.bodyMedium)
                        .foregroundStyle(isSelected ? .primary : .secondary)
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundStyle(.haloPrimary)
                    }
                }
            }
            .padding(Spacing.md)
            .background(
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                    .fill(isSelected ? Color.haloPrimary.opacity(0.12) : Color.haloCard)
                    .overlay(
                        RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                            .strokeBorder(isSelected ? Color.haloPrimary.opacity(0.5) : Color.haloBorder, lineWidth: 1.5)
                    )
            )
            .scaleEffect(isHovered ? 1.02 : 1.0)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
        .animation(Anim.snap, value: isHovered)
        .animation(Anim.snap, value: isSelected)
    }
}
