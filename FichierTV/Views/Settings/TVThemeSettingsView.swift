//
//  TVThemeSettingsView.swift
//  FichierTV
//

import SwiftUI
import FichierKit

/// Focusable tvOS modal sheet for switching the active `FichierThemeSkin`.
public struct TVThemeSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(FichierThemeStore.self) private var themeStore

    public init() {}

    public var body: some View {
        NavigationStack {
            List {
                Section(.Strings.settingsThemeSkin) {
                    ForEach(FichierThemeSkin.allCases) { skin in
                        Button {
                            themeStore.skin = skin
                        } label: {
                            HStack(spacing: 18) {
                                themeSwatchDots(for: skin.palette)

                                Text(skinTitle(for: skin))
                                    .font(.headline)

                                Spacer()

                                if themeStore.skin == skin {
                                    Image(systemName: "checkmark")
                                        .font(.headline.weight(.bold))
                                        .foregroundStyle(skin.palette.accent)
                                }
                            }
                            .padding(.vertical, 8)
                        }
                    }
                }
            }
            .navigationTitle(.Strings.settingsSectionAppearance)
            .fichierAtmosphericBackground()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(.Strings.commonDone) {
                        dismiss()
                    }
                }
            }
        }
        .fichierThemeRoot(store: themeStore)
    }

    private func skinTitle(for skin: FichierThemeSkin) -> LocalizedStringResource {
        switch skin {
        case .classic:
            return .Strings.themeSkinClassic
        case .matrix:
            return .Strings.themeSkinMatrix
        }
    }

    @ViewBuilder
    private func themeSwatchDots(for palette: FichierThemePalette) -> some View {
        HStack(spacing: 6) {
            Circle()
                .fill(palette.accent)
                .frame(width: 14, height: 14)
            Circle()
                .fill(palette.secondaryAccent)
                .frame(width: 14, height: 14)
            Circle()
                .fill(palette.tertiaryAccent)
                .frame(width: 14, height: 14)
        }
        .accessibilityHidden(true)
    }
}
