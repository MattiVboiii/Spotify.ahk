#Requires AutoHotkey v2.0

; =============================================================================
; Tip themes — TipStyle in Config.ahk
;
; Layouts (structure differs; sizes are measured from content):
;   card    — brand row, bar, title, artist
;   pill    — icon | bar | %  + one track line
;   osd     — centered icon, large %, bar, track
;   flyout  — tile + meta, vertical volume bar (Win11-style)
;   banner  — wide strip: track left, % right, bar bottom
;   hero    — large title first, then artist, bar+% footer
;   capsule — volume only (icon + % + bar)
; =============================================================================

class TipStyles {
    static Default := "spotify"

    static Get(Name) {
        Key := StrLower(Trim(String(Name)))
        if Key = "" || !TipStyles.All.Has(Key)
            Key := TipStyles.Default
        return TipStyles.All[Key].Clone()
    }

    static Names() {
        List := []
        for Name in TipStyles.All
            List.Push(Name)
        return List
    }

    static All := Map(
        "spotify", {
            layout: "card",
            label: "Spotify",
            bg: "121212",
            accent: "1ED760",
            accentMuted: "0F5C2E",
            text: "FFFFFF",
            textMuted: "B3B3B3",
            textDim: "7A7A7A",
            barTrack: "3E3E3E",
            accentBar: true,
            radius: 16,
            minW: 280,
            maxWRatio: 0.42,
            padX: 18,
            padY: 16,
            gap: 8,
            barH: 6,
            accentH: 3,
            font: "Segoe UI",
            iconSize: 16,
            labelSize: 11,
            percentSize: 12,
            titleSize: 10,
            artistSize: 9,
            showTrack: true,
            verticalBar: false
        },
        "pill", {
            layout: "pill",
            label: "Spotify",
            bg: "141414",
            accent: "1ED760",
            accentMuted: "0F5C2E",
            text: "FFFFFF",
            textMuted: "A3A3A3",
            textDim: "666666",
            barTrack: "2A2A2A",
            accentBar: false,
            radius: 22,
            minW: 300,
            maxWRatio: 0.5,
            padX: 14,
            padY: 12,
            gap: 8,
            barH: 8,
            accentH: 0,
            font: "Segoe UI",
            iconSize: 14,
            labelSize: 10,
            percentSize: 11,
            titleSize: 9,
            artistSize: 9,
            showTrack: true,
            verticalBar: false
        },
        "osd", {
            layout: "osd",
            label: "Volume",
            bg: "111111",
            accent: "1ED760",
            accentMuted: "0F5C2E",
            text: "FFFFFF",
            textMuted: "B3B3B3",
            textDim: "666666",
            barTrack: "333333",
            accentBar: false,
            radius: 14,
            minW: 200,
            maxWRatio: 0.36,
            padX: 22,
            padY: 18,
            gap: 10,
            barH: 8,
            accentH: 0,
            font: "Segoe UI",
            iconSize: 18,
            labelSize: 10,
            percentSize: 28,
            titleSize: 9,
            artistSize: 9,
            showTrack: true,
            verticalBar: false
        },
        "win11", {
            layout: "flyout",
            label: "Spotify",
            bg: "2C2C2C",
            accent: "60CDFF",
            accentMuted: "1A4A5C",
            text: "FFFFFF",
            textMuted: "C5C5C5",
            textDim: "8A8A8A",
            barTrack: "454545",
            accentBar: false,
            radius: 12,
            minW: 320,
            maxWRatio: 0.4,
            padX: 14,
            padY: 14,
            gap: 10,
            barH: 6,
            accentH: 0,
            font: "Segoe UI",
            iconSize: 20,
            labelSize: 11,
            percentSize: 12,
            titleSize: 10,
            artistSize: 9,
            showTrack: true,
            verticalBar: true
        },
        "banner", {
            layout: "banner",
            label: "Spotify",
            bg: "0F0F0F",
            accent: "1ED760",
            accentMuted: "0F5C2E",
            text: "FFFFFF",
            textMuted: "B3B3B3",
            textDim: "666666",
            barTrack: "2A2A2A",
            accentBar: false,
            radius: 10,
            minW: 360,
            maxWRatio: 0.55,
            padX: 16,
            padY: 12,
            gap: 8,
            barH: 6,
            accentH: 0,
            font: "Segoe UI",
            iconSize: 14,
            labelSize: 10,
            percentSize: 14,
            titleSize: 11,
            artistSize: 9,
            showTrack: true,
            verticalBar: false
        },
        "hero", {
            layout: "hero",
            label: "Now playing",
            bg: "121212",
            accent: "1ED760",
            accentMuted: "0F5C2E",
            text: "FFFFFF",
            textMuted: "B3B3B3",
            textDim: "7A7A7A",
            barTrack: "3E3E3E",
            accentBar: true,
            radius: 16,
            minW: 300,
            maxWRatio: 0.45,
            padX: 20,
            padY: 16,
            gap: 8,
            barH: 6,
            accentH: 3,
            font: "Segoe UI",
            iconSize: 14,
            labelSize: 9,
            percentSize: 12,
            titleSize: 13,
            artistSize: 10,
            showTrack: true,
            verticalBar: false
        },
        "minimal", {
            layout: "capsule",
            label: "Volume",
            bg: "1A1A1A",
            accent: "FFFFFF",
            accentMuted: "555555",
            text: "FFFFFF",
            textMuted: "9A9A9A",
            textDim: "666666",
            barTrack: "333333",
            accentBar: false,
            radius: 12,
            minW: 160,
            maxWRatio: 0.28,
            padX: 16,
            padY: 14,
            gap: 8,
            barH: 5,
            accentH: 0,
            font: "Segoe UI",
            iconSize: 14,
            labelSize: 10,
            percentSize: 22,
            titleSize: 9,
            artistSize: 9,
            showTrack: false,
            verticalBar: false
        }
    )
}
