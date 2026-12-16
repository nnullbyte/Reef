pragma Singleton
import QtQuick
import Quickshell
import qs.services

// Type styles from tokens.json, scaled by Settings → Scale → Text size.
// Fonts load from assets/fonts (Google Sans Flex, Google Sans Code, Material Symbols Rounded,
// and Space Grotesk and Space Mono when chosen), so nothing needs to be installed system-wide.
// Settings → Look → Font picks the shell's font (look.font): Google Sans (the design's),
// Space Grotesk, Space Mono (which also sets the numbers), or any installed family by name
// (look.fontFamily). Each style keeps its size, weight and spacing; axes a font doesn't have
// (Google Sans Flex's roundness and width) are left out.
//
//   StyledText { style: "titleMdEmphasized"; text: "Coral" }
//   font: Type.font("bodyMd")
Singleton {
    id: root

    // google-sans | space-grotesk | space-mono | custom
    readonly property string choice: Config.options.look.font
    readonly property string customFamily: Config.options.look.fontFamily
    readonly property var choices: [
        { value: "google-sans", label: I18n.tr("Google Sans") },
        { value: "space-grotesk", label: I18n.tr("Space Grotesk") },
        { value: "space-mono", label: I18n.tr("Space Mono") },
        { value: "custom", label: I18n.tr("Other") }
    ]
    readonly property bool _custom: choice === "custom" && customFamily.trim() !== ""
    readonly property string sans: choice === "space-grotesk" ? _family(groteskLoader, "Space Grotesk")
        : choice === "space-mono" ? _family(spaceMonoLoader, "Space Mono")
        : _custom ? customFamily.trim()
        : _family(sansLoader, Tokens.fontFamilies.sans)
    readonly property string mono: choice === "space-mono" ? sans : _family(monoLoader, Tokens.fontFamilies.mono)
    readonly property string icons: _family(iconLoader, "Material Symbols Rounded")

    // Style names, in tokens.json order (for previews).
    readonly property var styles: Object.keys(Tokens.typeStyles)

    function spec(name) {
        const s = Tokens.typeStyles[name];
        if (!s) {
            console.warn("Type: unknown style", name);
            return Tokens.typeStyles.bodyMd;
        }
        return s;
    }

    function family(name) {
        return spec(name).family === "mono" ? mono : sans;
    }

    function size(name) {
        return spec(name).size * Tokens.textScale;
    }

    function lineHeight(name) {
        return spec(name).lineHeight * Tokens.textScale;
    }

    // A font for a style. `axes` adds or overrides variable axes, e.g. { ROND: 100 };
    // `scale` multiplies its size (a window's own text scale, as StyledText reads it).
    function font(name, axes, scale) {
        const s = spec(name), k = Tokens.textScale * (scale ?? 1);
        const a = Object.assign({ wght: s.weight }, axes ?? {});
        return Qt.font({
            family: s.family === "mono" ? mono : sans,
            pixelSize: s.size * k,
            weight: s.weight,
            letterSpacing: s.letterSpacing * k,
            variableAxes: textAxes(name, a.wght, a.ROND ?? s.rond ?? 0, a.wdth ?? s.wdth ?? 100)
        });
    }

    // ── variable font instances ─────────────────────────────────
    // Qt builds a separate font instance (FreeType face + HarfBuzz tables) for every
    // distinct set of variable axes, and keeps it while any text uses it: about 6 MB each
    // for Google Sans Flex and about 30 MB for Material Symbols. The pixel size is free.
    // So every text and icon asks for its axes through these functions, which spell the
    // same look the same way: an axis at the font's default is left out (the font draws
    // its default anyway), and an axis the font doesn't have is never passed.
    // Defaults are the fonts' own (their fvar tables), not design values.
    // Only the chosen font's own axes: Google Sans Flex has weight, roundness and width; Space
    // Grotesk weight; Space Mono (two static weights) and other fonts none (font.weight picks).
    readonly property var _sansDefaults: choice === "space-grotesk" ? ({ wght: 400 })
        : choice === "space-mono" || _custom ? ({})
        : ({ wght: 400, ROND: 0, wdth: 100 })
    readonly property var _monoDefaults: choice === "space-mono" ? ({}) : ({ wght: 400 })
    readonly property var _iconDefaults: ({ FILL: 0, wght: 400, GRAD: 0, opsz: 24 })
    // Material Symbols' optical sizes (Material guidance: 20, 24, 40 and 48 dp). opsz
    // follows the icon's size, snapped to the nearest of these (ties go to the smaller),
    // so zoom, text scale and in-between sizes don't each build another instance.
    readonly property var iconOpticalSizes: [20, 24, 40, 48]

    function _pick(defaults, axes) {
        const out = {};
        for (const k of Object.keys(defaults))
            if (axes[k] !== undefined && axes[k] !== defaults[k])
                out[k] = axes[k];
        return out;
    }

    // Axes for text in a style (StyledText, font()).
    function textAxes(name, weight, rond, wdth) {
        return spec(name).family === "mono"
            ? _pick(_monoDefaults, { wght: weight })
            : _pick(_sansDefaults, { wght: weight, ROND: rond, wdth: wdth });
    }

    // The optical size an icon of `size` px uses.
    function iconOpticalSize(size) {
        let opsz = iconOpticalSizes[0];
        for (const o of iconOpticalSizes)
            if (Math.abs(o - size) < Math.abs(opsz - size))
                opsz = o;
        return opsz;
    }

    // ── icons: static instances ─────────────────────────────────
    // Icons at the default weight and grade (all of Reef's) draw from static instances of
    // Material Symbols, one per fill and optical size (design/fonts/symbols, cut by
    // scripts/gen-icon-fonts.py): a static face costs about 2 MB where a variable instance
    // costs about 30 MB, and they draw the same glyphs. Any other weight or grade uses the
    // variable font with its axes, loaded the first time one is asked for.
    function _staticIcon(fill, weight, grade) {
        return weight === 400 && grade === 0 && (fill === 0 || fill === 1);
    }
    function _iconLoader(fill, size) {
        return _iconFonts[(fill ? iconOpticalSizes.length : 0) + iconOpticalSizes.indexOf(iconOpticalSize(size))];
    }

    // The family a Material Symbols glyph (Icon) uses…
    function iconFamily(fill, weight, grade, size) {
        if (_staticIcon(fill, weight, grade)) {
            const l = _iconLoader(fill, size);
            if (l.status !== FontLoader.Error)
                return l.status === FontLoader.Ready ? l.name : l.family;
        }
        if (!_variableIcons)
            Qt.callLater(() => root._variableIcons = true);
        return icons;
    }

    // …and its axes (none for a static instance).
    function iconAxes(fill, weight, grade, size) {
        if (_staticIcon(fill, weight, grade) && _iconLoader(fill, size).status !== FontLoader.Error)
            return {};
        return _pick(_iconDefaults, { FILL: fill, wght: weight, GRAD: grade, opsz: iconOpticalSize(size) });
    }

    component StaticIcons: FontLoader {
        required property int fill
        required property int opsz
        readonly property string family: "Reef Symbols " + (fill ? "Filled" : "Outlined") + " " + opsz  // the font's own name: never translated
        source: Quickshell.shellPath("assets/fonts/symbols/reef-symbols-" + (fill ? "filled" : "outlined") + "-" + opsz + ".ttf")
    }
    // In iconOpticalSizes order, outlined then filled.
    readonly property list<FontLoader> _iconFonts: [
        StaticIcons { fill: 0; opsz: 20 },
        StaticIcons { fill: 0; opsz: 24 },
        StaticIcons { fill: 0; opsz: 40 },
        StaticIcons { fill: 0; opsz: 48 },
        StaticIcons { fill: 1; opsz: 20 },
        StaticIcons { fill: 1; opsz: 24 },
        StaticIcons { fill: 1; opsz: 40 },
        StaticIcons { fill: 1; opsz: 48 }
    ]

    function _family(loader, fallback) {
        return loader.status === FontLoader.Ready ? loader.name : fallback;
    }

    property FontLoader _sans: FontLoader {
        id: sansLoader
        source: Quickshell.shellPath("assets/fonts/GoogleSansFlex-latin-full.woff2")
    }
    property FontLoader _mono: FontLoader {
        id: monoLoader
        source: Quickshell.shellPath("assets/fonts/GoogleSansCode-latin-wght.woff2")
    }
    // The other bundled fonts, loaded only once chosen.
    property FontLoader _grotesk: FontLoader {
        id: groteskLoader
        source: root.choice === "space-grotesk" ? Quickshell.shellPath("assets/fonts/SpaceGrotesk-wght.ttf") : ""
    }
    property FontLoader _spaceMono: FontLoader {
        id: spaceMonoLoader
        source: root.choice === "space-mono" ? Quickshell.shellPath("assets/fonts/SpaceMono-Regular.ttf") : ""
    }
    property FontLoader _spaceMonoBold: FontLoader {
        source: root.choice === "space-mono" ? Quickshell.shellPath("assets/fonts/SpaceMono-Bold.ttf") : ""
    }
    // The variable icon font, only once an icon needs axes the static fonts don't have.
    property bool _variableIcons: false
    property FontLoader _icons: FontLoader {
        id: iconLoader
        source: root._variableIcons ? Quickshell.shellPath("assets/fonts/material-symbols-rounded.woff2") : ""
    }
}
