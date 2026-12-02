#Requires AutoHotkey v2.0

; =============================================================================
; On-screen tip — measured layouts from TipStyles
; =============================================================================

class Tip {
    static Window := 0
    static Visible := false
    static W := 0
    static H := 0
    static X := 0
    static Y := 0
    static Mode := ""
    static FadeAlpha := 0
    static Fading := false
    static LastActiveTick := 0
    static MutedUi := false
    static HideFn := ""
    static FadeFn := ""
    static StyleName := ""
    static LayoutName := "card"
    static Style := false
    static Slots := false
    static GeomKey := ""
    static BarLevel := 0

    static Show(Payload) {
        if !Cfg.ShowVolumeTip
            return
        Tip.EnsureGui()
        Tip.AbortHide()
        Tip.Paint(Tip.Normalize(Payload))
        Tip.BumpHide()
    }

    static ApplyStyle(Name := "") {
        if Name = ""
            Name := Cfg.TipStyle
        S := TipStyles.Get(Name)
        Key := StrLower(Trim(String(Name)))
        Tip.StyleName := TipStyles.All.Has(Key) ? Key : TipStyles.Default
        Tip.Style := S
        Tip.LayoutName := S.layout
        Tip.W := 0
        Tip.H := 0
        Tip.GeomKey := ""
    }

    static MaxCardW() {
        return Max(Tip.Style.minW, Integer(A_ScreenWidth * Tip.Style.maxWRatio))
    }

    static Normalize(Payload) {
        if IsObject(Payload) {
            Kind := Payload.HasOwnProp("kind") ? Payload.kind : "status"
            if Kind = "volume" {
                Level := Clamp(Integer(Payload.HasOwnProp("level") ? Payload.level : 0), 0, 100)
                return {
                    kind: "volume", level: Level, icon: Tip.VolumeIcon(Level),
                    label: Tip.Style.label, percent: Level "%",
                    title: Payload.HasOwnProp("title") ? Payload.title : "",
                    artist: Payload.HasOwnProp("artist") ? Payload.artist : ""
                }
            }
            if Kind = "track" {
                return {
                    kind: "track", level: -1, icon: Chr(0x266A),
                    label: Tip.Style.label, percent: "",
                    title: Payload.HasOwnProp("title") ? Payload.title : "",
                    artist: Payload.HasOwnProp("artist") ? Payload.artist : ""
                }
            }
            Text := Payload.HasOwnProp("text") ? Payload.text : ""
            return { kind: "status", level: -1, icon: Tip.StatusIcon(Text), label: Text, percent: "", title: "", artist: "" }
        }
        Text := String(Payload)
        return { kind: "status", level: -1, icon: Tip.StatusIcon(Text), label: Text, percent: "", title: "", artist: "" }
    }

    static TrackTexts(Data) {
        S := Tip.Style
        Title := Data.title
        Artist := Data.artist
        if !S.showTrack || (Title = "" && Artist = "")
            return { title: "", artist: "" }
        Combined := Title
        if Artist != ""
            Combined := Title != "" ? Title "  ·  " Artist : Artist
        switch Tip.LayoutName {
            case "pill", "osd", "capsule":
                return { title: Combined, artist: "" }
            default:
                return { title: Title, artist: Artist }
        }
    }

    static EnsureGui() {
        if Tip.Window
            return
        Tip.ApplyStyle(Cfg.TipStyle)
        S := Tip.Style
        Tip.Window := Gui("+AlwaysOnTop -Caption +ToolWindow +E0x08000000 +E0x20 +E0x02000000")
        Tip.Window.BackColor := S.bg
        Tip.Window.MarginX := 0
        Tip.Window.MarginY := 0
        ; Flat bars use Text backgrounds (Progress draws a classic bordered control).
        ; Non-empty caption (" ") is required or Windows often skips painting the background.
        Tip.Window.Add("Text", "vAccent x0 y0 w1 h1 Background" S.barTrack, " ")
        Tip.Window.SetFont("s" S.iconSize " c" S.text, S.font)
        Tip.Window.Add("Text", "vIcon x0 y0 w1 h1 Center BackgroundTrans", Chr(0x1F50A))
        Tip.Window.SetFont("s" S.labelSize " c" S.text " w600", S.font)
        Tip.Window.Add("Text", "vLabel x0 y0 w1 h1 BackgroundTrans", S.label)
        Tip.Window.SetFont("s" S.percentSize " c" S.accent " w600", S.font)
        Tip.Window.Add("Text", "vPercent x0 y0 w1 h1 BackgroundTrans", "100%")
        Tip.Window.SetFont("s" S.titleSize " c" S.text, S.font)
        Tip.Window.Add("Text", "vTitle x0 y0 w1 h1 BackgroundTrans", "")
        Tip.Window.SetFont("s" S.artistSize " c" S.textMuted, S.font)
        Tip.Window.Add("Text", "vArtist x0 y0 w1 h1 BackgroundTrans", "")
        ; Create bar last so fill stays above other controls
        Tip.Window.Add("Text", "vBarTrack x0 y0 w1 h1 Background" S.barTrack, " ")
        Tip.Window.Add("Text", "vBarFill x0 y0 w1 h1 Background" S.accent, " ")
        WinSetTransparent(Cfg.TipOpacity, Tip.Window)
        Tip.Visible := false
        Tip.MutedUi := false
        Tip.BarLevel := 0
    }

    static Paint(Data) {
        Kind := Data.kind
        Tracks := Tip.TrackTexts(Data)
        Natural := Tip.MeasureLayout(Data, Tracks, 0)

        ; Grow-only while visible (remeasure text against the locked width)
        if Tip.Visible {
            NeedW := Max(Natural.cardW, Tip.W)
            Geom := Tip.MeasureLayout(Data, Tracks, NeedW)
            Geom.cardH := Max(Geom.cardH, Natural.cardH, Tip.H)
        } else
            Geom := Natural

        GeomChanged := !Tip.Visible || Geom.cardW != Tip.W || Geom.cardH != Tip.H || Geom.key != Tip.GeomKey
        WantMute := Kind = "volume" && Data.level = 0

        if Tip.Visible && !GeomChanged && Tip.Mode = Kind {
            Tip.ApplyValues(Data, Geom, WantMute)
            return
        }

        Hwnd := Tip.Window.Hwnd
        DllCall("SendMessage", "Ptr", Hwnd, "UInt", 0x000B, "Ptr", 0, "Ptr", 0)
        Tip.ApplyValues(Data, Geom, WantMute)
        Tip.PlaceControls(Geom)
        Tip.Slots := Geom
        Tip.GeomKey := Geom.key
        Tip.Mode := Kind
        Tip.W := Geom.cardW
        Tip.H := Geom.cardH

        if !Tip.Visible {
            Tip.PlaceWindow()
            Tip.Window.Show("NoActivate x" Tip.X " y" Tip.Y " w" Tip.W " h" Tip.H)
            Tip.ApplyRound()
            WinSetTransparent(Cfg.TipOpacity, Tip.Window)
            Tip.Visible := true
        } else if GeomChanged {
            Tip.PlaceWindow()
            Tip.Window.Move(Tip.X, Tip.Y, Tip.W, Tip.H)
            Tip.ApplyRound()
        }

        DllCall("SendMessage", "Ptr", Hwnd, "UInt", 0x000B, "Ptr", 1, "Ptr", 0)
        DllCall("RedrawWindow", "Ptr", Hwnd, "Ptr", 0, "Ptr", 0, "UInt", 0x0105)
    }

    static ApplyValues(Data, Geom, WantMute) {
        Kind := Data.kind
        Tip.Window["Icon"].Value := Data.icon
        Tip.Window["Label"].Value := Data.label
        if Kind = "volume" {
            Tip.Window["Percent"].Value := Data.percent
            Tip.SetBarLevel(Data.level, Geom)
            Tip.Window["Title"].Value := Geom.titleText
            Tip.Window["Artist"].Value := Geom.artistText
            Tip.SyncMuteColors(WantMute)
        } else if Kind = "track" {
            Tip.Window["Percent"].Value := ""
            Tip.SetBarLevel(0, Geom)
            Tip.Window["Title"].Value := Geom.titleText
            Tip.Window["Artist"].Value := Geom.artistText
            Tip.SyncMuteColors(false)
        } else {
            Tip.Window["Percent"].Value := ""
            Tip.SetBarLevel(0, Geom)
            Tip.Window["Artist"].Value := ""
            if Geom.label.show {
                Tip.Window["Label"].Value := Data.label
                Tip.Window["Title"].Value := ""
            } else
                Tip.Window["Title"].Value := Tip.Ellipsize(Data.label, Geom.title.w, Tip.Style.titleSize)
            Tip.SyncMuteColors(false)
        }
    }

    static SetBarLevel(Level, Geom) {
        Level := Clamp(Integer(Level), 0, 100)
        Tip.BarLevel := Level
        Track := Tip.Window["BarTrack"]
        Fill := Tip.Window["BarFill"]
        if !IsObject(Geom) || !Geom.bar.show {
            Track.Visible := false
            Fill.Visible := false
            return
        }

        S := Tip.Style
        B := Geom.bar
        FillColor := Tip.MutedUi ? S.accentMuted : S.accent
        Track.Value := " "
        Fill.Value := " "
        Track.Opt("Background" S.barTrack)
        Fill.Opt("Background" FillColor)
        Track.Visible := true
        Track.Move(B.x, B.y, B.w, B.h)

        if Level <= 0 {
            Fill.Visible := false
            return
        }

        if S.verticalBar {
            FillH := Max(1, Integer((B.h * Level) / 100))
            Fill.Move(B.x, B.y + B.h - FillH, B.w, FillH)
        } else {
            FillW := Max(1, Integer((B.w * Level) / 100))
            Fill.Move(B.x, B.y, FillW, B.h)
        }
        Fill.Visible := true
        ; HWND_TOP — keep fill above the track
        DllCall(
            "User32\SetWindowPos",
            "Ptr", Fill.Hwnd, "Ptr", 0,
            "Int", 0, "Int", 0, "Int", 0, "Int", 0,
            "UInt", 0x13  ; SWP_NOSIZE|SWP_NOMOVE|SWP_NOACTIVATE
        )
    }

    static MeasureLayout(Data, Tracks, ForceW := 0) {
        S := Tip.Style
        MaxW := Tip.MaxCardW()
        IconBox := Tip.MeasureText(Data.icon != "" ? Data.icon : " ", S.iconSize)
        LabelBox := Tip.MeasureText(Data.label != "" ? Data.label : S.label, S.labelSize, 600)
        PctBox := Tip.MeasureText("100%", S.percentSize, 600)
        switch Tip.LayoutName {
            case "pill":
                return Tip.LayoutPill(S, MaxW, IconBox, PctBox, Tracks.title, ForceW)
            case "osd":
                return Tip.LayoutOsd(S, MaxW, IconBox, PctBox, Tracks.title, ForceW)
            case "flyout":
                return Tip.LayoutFlyout(S, MaxW, IconBox, LabelBox, PctBox, Tracks.title, Tracks.artist, ForceW)
            case "banner":
                return Tip.LayoutBanner(S, MaxW, IconBox, PctBox, Tracks.title, Tracks.artist, ForceW)
            case "hero":
                return Tip.LayoutHero(S, MaxW, LabelBox, PctBox, Tracks.title, Tracks.artist, ForceW)
            case "capsule":
                return Tip.LayoutCapsule(S, MaxW, IconBox, PctBox, ForceW)
            default:
                return Tip.LayoutCard(S, MaxW, IconBox, LabelBox, PctBox, Tracks.title, Tracks.artist, ForceW)
        }
    }

    static LayoutCard(S, MaxW, IconBox, LabelBox, PctBox, TitleRaw, ArtistRaw, ForceW := 0) {
        PadX := S.padX, PadY := S.padY, Gap := S.gap, BarH := S.barH
        AccentH := S.accentBar ? S.accentH : 0
        Top := PadY + (AccentH ? AccentH : 0)
        IconW := Max(IconBox.w + 4, IconBox.h + 4), IconH := Max(IconBox.h + 4, 22)
        RowH := Max(IconH, LabelBox.h, PctBox.h)
        TrackMin := 0
        if TitleRaw != ""
            TrackMin := Max(TrackMin, Tip.MeasureText(TitleRaw, S.titleSize).w)
        if ArtistRaw != ""
            TrackMin := Max(TrackMin, Tip.MeasureText(ArtistRaw, S.artistSize).w)
        ContentW := Max(IconW + Gap + LabelBox.w + Gap + PctBox.w, TrackMin, 160)
        CardW := ForceW > 0 ? ForceW : Clamp(ContentW + PadX * 2, S.minW, MaxW)
        Inner := CardW - PadX * 2
        TitleText := TitleRaw != "" ? Tip.Ellipsize(TitleRaw, Inner, S.titleSize) : ""
        ArtistText := ArtistRaw != "" ? Tip.Ellipsize(ArtistRaw, Inner, S.artistSize) : ""
        TitleH := TitleText != "" ? Tip.MeasureText(TitleText, S.titleSize).h : 0
        ArtistH := ArtistText != "" ? Tip.MeasureText(ArtistText, S.artistSize).h : 0
        Y := Top
        Icon := Tip.Slot(true, PadX, Y + (RowH - IconH) // 2, IconW, IconH)
        Percent := Tip.Slot(true, CardW - PadX - PctBox.w, Y + (RowH - PctBox.h) // 2, PctBox.w, PctBox.h)
        Label := Tip.Slot(true, PadX + IconW + Gap, Y + (RowH - LabelBox.h) // 2, Max(40, Percent.x - Gap - (PadX +
            IconW + Gap)), LabelBox.h)
        Y += RowH + Gap
        Bar := Tip.Slot(true, PadX, Y, Inner, BarH)
        Y += BarH + Gap
        Title := Tip.Slot(TitleText != "", PadX, Y, Inner, Max(TitleH, 1))
        if TitleText != ""
            Y += TitleH + (ArtistText != "" ? Gap // 2 : 0)
        Artist := Tip.Slot(ArtistText != "", PadX, Y, Inner, Max(ArtistH, 1))
        if ArtistText != ""
            Y += ArtistH
        return Tip.Pack(CardW, Y + PadY, Tip.Slot(S.accentBar, 0, 0, CardW, Max(AccentH, 1)), Icon, Label, Percent, Bar,
        Title, Artist, TitleText, ArtistText, "right")
    }

    static LayoutPill(S, MaxW, IconBox, PctBox, TitleRaw, ForceW := 0) {
        PadX := S.padX, PadY := S.padY, Gap := S.gap, BarH := S.barH
        IconW := Max(IconBox.w + 2, 22), IconH := Max(IconBox.h + 2, 22)
        RowH := Max(IconH, PctBox.h, BarH + 8)
        ContentW := IconW + Gap + 120 + Gap + PctBox.w
        if TitleRaw != ""
            ContentW := Max(ContentW, Tip.MeasureText(TitleRaw, S.titleSize).w)
        CardW := ForceW > 0 ? ForceW : Clamp(ContentW + PadX * 2, S.minW, MaxW)
        Inner := CardW - PadX * 2
        TitleText := TitleRaw != "" ? Tip.Ellipsize(TitleRaw, Inner, S.titleSize) : ""
        TitleH := TitleText != "" ? Tip.MeasureText(TitleText, S.titleSize).h : 0
        Y := PadY
        Icon := Tip.Slot(true, PadX, Y + (RowH - IconH) // 2, IconW, IconH)
        Percent := Tip.Slot(true, CardW - PadX - PctBox.w, Y + (RowH - PctBox.h) // 2, PctBox.w, PctBox.h)
        BarX := PadX + IconW + Gap
        Bar := Tip.Slot(true, BarX, Y + (RowH - BarH) // 2, Max(40, Percent.x - Gap - BarX), BarH)
        Y += RowH + (TitleText != "" ? Gap : 0)
        Title := Tip.Slot(TitleText != "", PadX, Y, Inner, Max(TitleH, 1))
        if TitleText != ""
            Y += TitleH
        return Tip.Pack(CardW, Y + PadY, Tip.Slot(false, 0, 0, CardW, 1), Icon, Tip.Slot(false, 0, 0, 1, 1), Percent,
        Bar, Title, Tip.Slot(false, 0, 0, 1, 1), TitleText, "", "right")
    }

    static LayoutOsd(S, MaxW, IconBox, PctBox, TitleRaw, ForceW := 0) {
        PadX := S.padX, PadY := S.padY, Gap := S.gap, BarH := S.barH
        IconW := Max(IconBox.w + 4, 28), IconH := Max(IconBox.h + 4, 24)
        TrackNatural := TitleRaw != "" ? Tip.MeasureText(TitleRaw, S.titleSize).w : 0
        ContentW := Max(PctBox.w, IconW, TrackNatural, 140)
        CardW := ForceW > 0 ? ForceW : Clamp(ContentW + PadX * 2, S.minW, MaxW)
        Inner := CardW - PadX * 2
        TitleText := TitleRaw != "" ? Tip.Ellipsize(TitleRaw, Inner, S.titleSize) : ""
        TitleH := TitleText != "" ? Tip.MeasureText(TitleText, S.titleSize).h : 0
        BarW := Max(Integer(Inner * 0.72), Min(Inner, Max(PctBox.w, 120)))
        Y := PadY
        Icon := Tip.Slot(true, (CardW - IconW) // 2, Y, IconW, IconH)
        Y += IconH + Gap
        Percent := Tip.Slot(true, PadX, Y, Inner, PctBox.h)
        Y += PctBox.h + Gap
        Bar := Tip.Slot(true, (CardW - BarW) // 2, Y, BarW, BarH)
        Y += BarH + (TitleText != "" ? Gap : 0)
        Title := Tip.Slot(TitleText != "", PadX, Y, Inner, Max(TitleH, 1))
        if TitleText != ""
            Y += TitleH
        return Tip.Pack(CardW, Y + PadY, Tip.Slot(false, 0, 0, CardW, 1), Icon, Tip.Slot(false, 0, 0, 1, 1), Percent,
        Bar, Title, Tip.Slot(false, 0, 0, 1, 1), TitleText, "", "center")
    }

    static LayoutFlyout(S, MaxW, IconBox, LabelBox, PctBox, TitleRaw, ArtistRaw, ForceW := 0) {
        PadX := S.padX, PadY := S.padY, Gap := S.gap
        Tile := Max(52, Max(IconBox.w, IconBox.h) + 24)
        VBarW := 10
        TextMin := Max(LabelBox.w + Gap + PctBox.w, 140)
        if TitleRaw != ""
            TextMin := Max(TextMin, Tip.MeasureText(TitleRaw, S.titleSize).w)
        if ArtistRaw != ""
            TextMin := Max(TextMin, Tip.MeasureText(ArtistRaw, S.artistSize).w)
        ContentW := Tile + Gap + TextMin + Gap + VBarW
        CardW := ForceW > 0 ? ForceW : Clamp(ContentW + PadX * 2, S.minW, MaxW)
        Inner := CardW - PadX * 2
        TextX := PadX + Tile + Gap
        TextW := Max(60, Inner - Tile - Gap - VBarW - Gap)
        TitleText := TitleRaw != "" ? Tip.Ellipsize(TitleRaw, TextW, S.titleSize) : ""
        ArtistText := ArtistRaw != "" ? Tip.Ellipsize(ArtistRaw, TextW, S.artistSize) : ""
        TitleH := TitleText != "" ? Tip.MeasureText(TitleText, S.titleSize).h : 0
        ArtistH := ArtistText != "" ? Tip.MeasureText(ArtistText, S.artistSize).h : 0
        Y := PadY
        Acc := Tip.Slot(true, PadX, Y, Tile, Tile)
        Icon := Tip.Slot(true, PadX, Y, Tile, Tile)
        Label := Tip.Slot(true, TextX, Y, Max(40, TextW - PctBox.w - Gap), LabelBox.h)
        Percent := Tip.Slot(true, TextX + TextW - PctBox.w, Y, PctBox.w, PctBox.h)
        MetaY := Y + Max(LabelBox.h, PctBox.h) + Gap
        Title := Tip.Slot(TitleText != "", TextX, MetaY, TextW, Max(TitleH, 1))
        if TitleText != ""
            MetaY += TitleH + Gap // 2
        Artist := Tip.Slot(ArtistText != "", TextX, MetaY, TextW, Max(ArtistH, 1))
        if ArtistText != ""
            MetaY += ArtistH
        BodyH := Max(Tile, MetaY - PadY)
        Bar := Tip.Slot(true, CardW - PadX - VBarW, PadY, VBarW, BodyH)
        return Tip.Pack(CardW, PadY + BodyH + PadY, Acc, Icon, Label, Percent, Bar, Title, Artist, TitleText,
            ArtistText, "right")
    }

    static LayoutBanner(S, MaxW, IconBox, PctBox, TitleRaw, ArtistRaw, ForceW := 0) {
        PadX := S.padX, PadY := S.padY, Gap := S.gap, BarH := S.barH
        IconW := Max(IconBox.w + 2, 22), IconH := Max(IconBox.h + 2, 22)
        ProbeH := Tip.MeasureText("Ag", S.titleSize).h
        ProbeA := Tip.MeasureText("Ag", S.artistSize).h
        MetaH := Max(IconH, (TitleRaw != "" ? ProbeH : 0) + (ArtistRaw != "" ? ProbeA + Gap // 2 : 0), PctBox.h)
        TrackNatural := 0
        if TitleRaw != ""
            TrackNatural := Max(TrackNatural, Tip.MeasureText(TitleRaw, S.titleSize).w)
        if ArtistRaw != ""
            TrackNatural := Max(TrackNatural, Tip.MeasureText(ArtistRaw, S.artistSize).w)
        ContentW := IconW + Gap + TrackNatural + Gap + PctBox.w
        CardW := ForceW > 0 ? ForceW : Clamp(ContentW + PadX * 2, S.minW, MaxW)
        MetaX := PadX + IconW + Gap
        MetaW := Max(40, CardW - PadX - PctBox.w - Gap - MetaX)
        TitleText := TitleRaw != "" ? Tip.Ellipsize(TitleRaw, MetaW, S.titleSize) : ""
        ArtistText := ArtistRaw != "" ? Tip.Ellipsize(ArtistRaw, MetaW, S.artistSize) : ""
        TitleH := TitleText != "" ? Tip.MeasureText(TitleText, S.titleSize).h : 0
        ArtistH := ArtistText != "" ? Tip.MeasureText(ArtistText, S.artistSize).h : 0
        Y := PadY
        Icon := Tip.Slot(true, PadX, Y + (MetaH - IconH) // 2, IconW, IconH)
        Percent := Tip.Slot(true, CardW - PadX - PctBox.w, Y + (MetaH - PctBox.h) // 2, PctBox.w, PctBox.h)
        Title := Tip.Slot(TitleText != "", MetaX, Y, MetaW, Max(TitleH, 1))
        Artist := Tip.Slot(ArtistText != "", MetaX, Y + (TitleText != "" ? TitleH + Gap // 2 : 0), MetaW, Max(ArtistH,
            1))
        Y += MetaH + Gap
        Bar := Tip.Slot(true, PadX, Y, CardW - PadX * 2, BarH)
        return Tip.Pack(CardW, Y + BarH + PadY, Tip.Slot(false, 0, 0, CardW, 1), Icon, Tip.Slot(false, 0, 0, 1, 1),
        Percent, Bar, Title, Artist, TitleText, ArtistText, "right")
    }

    static LayoutHero(S, MaxW, LabelBox, PctBox, TitleRaw, ArtistRaw, ForceW := 0) {
        PadX := S.padX, PadY := S.padY, Gap := S.gap, BarH := S.barH
        AccentH := S.accentBar ? S.accentH : 0
        Top := PadY + (AccentH ? AccentH : 0)
        ContentW := Max(LabelBox.w + Gap + PctBox.w, 180)
        if TitleRaw != ""
            ContentW := Max(ContentW, Tip.MeasureText(TitleRaw, S.titleSize, 600).w)
        if ArtistRaw != ""
            ContentW := Max(ContentW, Tip.MeasureText(ArtistRaw, S.artistSize).w)
        CardW := ForceW > 0 ? ForceW : Clamp(ContentW + PadX * 2, S.minW, MaxW)
        Inner := CardW - PadX * 2
        TitleText := TitleRaw != "" ? Tip.Ellipsize(TitleRaw, Inner, S.titleSize) : ""
        ArtistText := ArtistRaw != "" ? Tip.Ellipsize(ArtistRaw, Inner, S.artistSize) : ""
        TitleH := TitleText != "" ? Tip.MeasureText(TitleText, S.titleSize, 600).h : 0
        ArtistH := ArtistText != "" ? Tip.MeasureText(ArtistText, S.artistSize).h : 0
        Y := Top
        Label := Tip.Slot(true, PadX, Y, Max(40, Inner - PctBox.w - Gap), LabelBox.h)
        Percent := Tip.Slot(true, CardW - PadX - PctBox.w, Y, PctBox.w, PctBox.h)
        Y += Max(LabelBox.h, PctBox.h) + Gap
        Title := Tip.Slot(TitleText != "", PadX, Y, Inner, Max(TitleH, 1))
        if TitleText != ""
            Y += TitleH + Gap // 2
        Artist := Tip.Slot(ArtistText != "", PadX, Y, Inner, Max(ArtistH, 1))
        if ArtistText != ""
            Y += ArtistH + Gap
        Bar := Tip.Slot(true, PadX, Y, Inner, BarH)
        return Tip.Pack(CardW, Y + BarH + PadY, Tip.Slot(S.accentBar, 0, 0, CardW, Max(AccentH, 1)), Tip.Slot(false, 0,
            0, 1, 1), Label, Percent, Bar, Title, Artist, TitleText, ArtistText, "right")
    }

    static LayoutCapsule(S, MaxW, IconBox, PctBox, ForceW := 0) {
        PadX := S.padX, PadY := S.padY, Gap := S.gap, BarH := S.barH
        IconW := Max(IconBox.w + 2, 22), IconH := Max(IconBox.h + 2, 22)
        RowH := Max(IconH, PctBox.h)
        CardW := ForceW > 0 ? ForceW : Clamp(IconW + Gap + PctBox.w + PadX * 2, S.minW, MaxW)
        Inner := CardW - PadX * 2
        Y := PadY
        Icon := Tip.Slot(true, PadX, Y + (RowH - IconH) // 2, IconW, IconH)
        Percent := Tip.Slot(true, PadX + IconW + Gap, Y + (RowH - PctBox.h) // 2, Max(PctBox.w, Inner - IconW - Gap),
        PctBox.h)
        Y += RowH + Gap
        Bar := Tip.Slot(true, PadX, Y, Inner, BarH)
        return Tip.Pack(CardW, Y + BarH + PadY, Tip.Slot(false, 0, 0, CardW, 1), Icon, Tip.Slot(false, 0, 0, 1, 1),
        Percent, Bar, Tip.Slot(false, 0, 0, 1, 1), Tip.Slot(false, 0, 0, 1, 1), "", "", "left")
    }

    static Slot(Show, X, Y, W, H) {
        return { show: !!Show, x: Integer(X), y: Integer(Y), w: Max(Integer(W), 1), h: Max(Integer(H), 1) }
    }

    static Pack(CardW, CardH, Accent, Icon, Label, Percent, Bar, Title, Artist, TitleText, ArtistText, PctAlign) {
        return {
            key: Tip.LayoutName "|" Integer(CardW) "x" Integer(CardH) "|" (TitleText != "") "|" (ArtistText != "") "|" PctAlign,
            cardW: Integer(CardW), cardH: Integer(CardH), pctAlign: PctAlign,
            titleText: TitleText, artistText: ArtistText,
            accent: Accent, icon: Icon, label: Label, percent: Percent, bar: Bar, title: Title, artist: Artist
        }
    }

    static PlaceControls(Geom) {
        S := Tip.Style
        Tip.Window["Accent"].Visible := Geom.accent.show
        Tip.Window["Icon"].Visible := Geom.icon.show
        Tip.Window["Label"].Visible := Geom.label.show
        Tip.Window["Percent"].Visible := Geom.percent.show
        Tip.Window["Title"].Visible := Geom.title.show
        Tip.Window["Artist"].Visible := Geom.artist.show
        Tip.Window["Accent"].Move(Geom.accent.x, Geom.accent.y, Geom.accent.w, Geom.accent.h)
        Tip.Window["Icon"].Move(Geom.icon.x, Geom.icon.y, Geom.icon.w, Geom.icon.h)
        Tip.Window["Label"].Move(Geom.label.x, Geom.label.y, Geom.label.w, Geom.label.h)
        Tip.Window["Percent"].Move(Geom.percent.x, Geom.percent.y, Geom.percent.w, Geom.percent.h)
        Tip.Window["Title"].Move(Geom.title.x, Geom.title.y, Geom.title.w, Geom.title.h)
        Tip.Window["Artist"].Move(Geom.artist.x, Geom.artist.y, Geom.artist.w, Geom.artist.h)
        if Tip.LayoutName = "flyout"
            Tip.Window["Accent"].Opt("Background" S.barTrack)
        else if Geom.accent.show
            Tip.Window["Accent"].Opt("Background" S.accent)
        Tip.Window["BarTrack"].Opt("Background" S.barTrack)
        Tip.Window["BarFill"].Opt("Background" (Tip.MutedUi ? S.accentMuted : S.accent))
        Tip.SetBarLevel(Tip.BarLevel, Geom)
        if Geom.pctAlign = "center"
            Tip.Window["Percent"].Opt("+Center")
        else if Geom.pctAlign = "left"
            Tip.Window["Percent"].Opt("+Left")
        else
            Tip.Window["Percent"].Opt("+Right")
        if Tip.LayoutName = "osd"
            Tip.Window["Title"].Opt("+Center")
        else
            Tip.Window["Title"].Opt("+Left")
    }

    static SyncMuteColors(WantMute) {
        if WantMute = Tip.MutedUi
            return
        Tip.MutedUi := WantMute
        S := Tip.Style
        Tip.Window["Percent"].SetFont("s" S.percentSize " c" (WantMute ? S.textDim : S.accent) " w600", S.font)
        Tip.Window["BarFill"].Opt("Background" (WantMute ? S.accentMuted : S.accent))
    }

    static PlaceWindow(*) {
        Tip.X := (A_ScreenWidth - Tip.W) // 2
        switch Cfg.TipPosition {
            case "top":
                Tip.Y := 80
            case "center", "middle":
                Tip.Y := (A_ScreenHeight - Tip.H) // 2
            default:
                Tip.Y := A_ScreenHeight - Tip.H - 96
        }
    }

    static ApplyRound() {
        if !Tip.Window
            return
        R := Tip.Style.radius
        Rgn := DllCall("Gdi32\CreateRoundRectRgn", "Int", 0, "Int", 0, "Int", Tip.W + 1, "Int", Tip.H + 1, "Int", R,
            "Int", R, "Ptr")
        DllCall("User32\SetWindowRgn", "Ptr", Tip.Window.Hwnd, "Ptr", Rgn, "Int", 1)
    }

    static BumpHide() {
        Tip.LastActiveTick := A_TickCount
        if Tip.HideFn = ""
            Tip.HideFn := (*) => Tip.TryHide()
        SetTimer(Tip.HideFn, -Cfg.TipDurationMs)
    }

    static TryHide(*) {
        Remaining := Cfg.TipDurationMs - (A_TickCount - Tip.LastActiveTick)
        if Remaining > 30 {
            SetTimer(Tip.HideFn, -Remaining)
            return
        }
        Tip.StartFade()
    }

    static StartFade(*) {
        if !Tip.Visible || !Tip.Window
            return
        Tip.Fading := true
        Tip.FadeAlpha := Cfg.TipOpacity
        if Tip.FadeFn = ""
            Tip.FadeFn := (*) => Tip.FadeStep()
        SetTimer(Tip.FadeFn, 16)
    }

    static FadeStep(*) {
        if !Tip.Fading || !Tip.Window {
            if Tip.FadeFn != ""
                SetTimer(Tip.FadeFn, 0)
            return
        }
        if (A_TickCount - Tip.LastActiveTick) < Cfg.TipDurationMs {
            Tip.AbortHide()
            return
        }
        Tip.FadeAlpha -= 28
        if Tip.FadeAlpha <= 0 {
            Tip.FinishHide()
            return
        }
        WinSetTransparent(Tip.FadeAlpha, Tip.Window)
    }

    static AbortHide() {
        if Tip.HideFn != ""
            SetTimer(Tip.HideFn, 0)
        if Tip.FadeFn != ""
            SetTimer(Tip.FadeFn, 0)
        WasFading := Tip.Fading
        Tip.Fading := false
        if WasFading && Tip.Window
            WinSetTransparent(Cfg.TipOpacity, Tip.Window)
    }

    static FinishHide() {
        if Tip.HideFn != ""
            SetTimer(Tip.HideFn, 0)
        if Tip.FadeFn != ""
            SetTimer(Tip.FadeFn, 0)
        Tip.Fading := false
        if Tip.Window {
            Tip.Window.Hide()
            WinSetTransparent(Cfg.TipOpacity, Tip.Window)
        }
        Tip.Visible := false
        Tip.Mode := ""
        Tip.GeomKey := ""
    }

    static Hide(*) {
        Tip.AbortHide()
        Tip.FinishHide()
    }

    static VolumeIcon(Level) {
        if Level <= 0
            return Chr(0x1F507)
        if Level < 34
            return Chr(0x1F508)
        if Level < 67
            return Chr(0x1F509)
        return Chr(0x1F50A)
    }

    static StatusIcon(Text) {
        T := StrLower(Text)
        if InStr(T, "shuffle")
            return Chr(0x1F500)
        if InStr(T, "repeat")
            return Chr(0x1F501)
        if InStr(T, "liked") || (InStr(T, "added") && InStr(T, "song"))
            return Chr(0x2665)
        if InStr(T, "removed")
            return Chr(0x2661)
        if InStr(Text, "<<") || InStr(Text, ">>")
            return Chr(0x23E9)
        if InStr(T, "startup")
            return Chr(0x2B06)
        if InStr(T, "offline") || InStr(T, "unavailable") || InStr(T, "rate")
        || InStr(T, "premium") || InStr(T, "re-authorize") || InStr(T, "no active")
            return Chr(0x26A0)
        return Chr(0x266A)
    }

    static Ellipsize(Text, MaxPx, FontSize) {
        if Text = "" || MaxPx <= 0
            return ""
        if Tip.MeasureText(Text, FontSize).w <= MaxPx
            return Text
        Ellipsis := Chr(0x2026)
        Lo := 0, Hi := StrLen(Text), Best := Ellipsis
        while Lo <= Hi {
            Mid := (Lo + Hi) // 2
            Candidate := SubStr(Text, 1, Mid) Ellipsis
            if Tip.MeasureText(Candidate, FontSize).w <= MaxPx {
                Best := Candidate
                Lo := Mid + 1
            } else
                Hi := Mid - 1
        }
        return Best
    }

    static MeasureText(Text, FontSize, Weight := 400) {
        Hdc := DllCall("GetDC", "Ptr", 0, "Ptr")
        LogPixels := DllCall("GetDeviceCaps", "Ptr", Hdc, "Int", 90)
        Height := -DllCall("MulDiv", "Int", FontSize, "Int", LogPixels, "Int", 72)
        HFont := DllCall("CreateFontW", "Int", Height, "Int", 0, "Int", 0, "Int", 0, "Int", Weight,
            "UInt", 0, "UInt", 0, "UInt", 0, "UInt", 1, "UInt", 0, "UInt", 0, "UInt", 0, "UInt", 0,
            "WStr", Tip.Style.font, "Ptr")
        Prev := DllCall("SelectObject", "Ptr", Hdc, "Ptr", HFont, "Ptr")
        SizeBuf := Buffer(8, 0)
        DllCall("GetTextExtentPoint32W", "Ptr", Hdc, "WStr", Text, "Int", StrLen(Text), "Ptr", SizeBuf)
        W := NumGet(SizeBuf, 0, "Int"), H := NumGet(SizeBuf, 4, "Int")
        DllCall("SelectObject", "Ptr", Hdc, "Ptr", Prev)
        DllCall("DeleteObject", "Ptr", HFont)
        DllCall("ReleaseDC", "Ptr", 0, "Ptr", Hdc)
        return { w: W, h: H }
    }
}
