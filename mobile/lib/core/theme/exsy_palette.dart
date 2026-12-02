import 'package:flutter/material.dart';

/// exsy 3.0's colours, by role, for the dark and the light mode - from the
/// redesign prototype (branch prototype-green-vivid, `redesign-web/`).
/// Screens ask for a role (`context.palette.surface`), never a raw colour,
/// so they follow the mode.
@immutable
class ExsyPalette extends ThemeExtension<ExsyPalette> {
  const ExsyPalette({
    required this.brightness,
    required this.bg,
    required this.glow,
    required this.surface,
    required this.surface2,
    required this.surface3,
    required this.line,
    required this.line2,
    required this.text,
    required this.quiet,
    required this.muted,
    required this.highlight,
    required this.pillBg,
    required this.pillFg,
    required this.track,
    required this.grid,
    required this.gold,
    required this.categories,
    required this.meshes,
    required this.cardShadow,
  });

  final Brightness brightness;

  /// The page, and the soft green glow at its top left.
  final Color bg;
  final Color glow;

  /// Cards, raised cards (an open row, a stat panel), the highest layer.
  final Color surface;
  final Color surface2;
  final Color surface3;

  /// Card edges; a stronger edge for open or pressed things.
  final Color line;
  final Color line2;

  final Color text;
  final Color quiet;
  final Color muted;

  /// Accent text and marks: names, money in, the chosen chart point.
  final Color highlight;

  /// Active pills, primary buttons and tooltips, and what's written on them.
  final Color pillBg;
  final Color pillFg;

  /// Bar and switch tracks; chart grid lines.
  final Color track;
  final Color grid;

  /// The gold shine: the name in the greeting, switches, chart line, tips.
  final List<Color> gold;

  final CategoryColors categories;
  final MeshFamilies meshes;

  /// Under cards in dark mode: a faint top edge and a soft drop.
  final List<BoxShadow> cardShadow;

  /// Leaf green, the main colour; the same in both modes.
  static const leaf = Color(0xFF3B901A);
  static const leafLight = Color(0xFFADE185);
  static const leafDeep = Color(0xFF215817);

  /// Text on the gold shine and the + button.
  static const inkGold = Color(0xFF12200A);
  static const ink = Color(0xFF0D2410);

  /// The bottom bar stays dark in both modes.
  static const dock = Color(0xFF0F2014);
  static const dockLine = Color(0x29BEEB96);
  static const dockIcon = Color(0xFF8DA07F);

  /// The + button: a glossy yellow-green ball.
  static const fab = [Color(0xFFF6FBD2), Color(0xFFC9DB4A), Color(0xFF8CAE24)];

  /// Something went wrong (a failed action).
  static const alert = Color(0xFFEF6A5F);

  static const dark = ExsyPalette(
    brightness: Brightness.dark,
    bg: Color(0xFF09150C),
    glow: Color(0x335FBF2A),
    surface: Color(0xFF14281A),
    surface2: Color(0xFF1D3624),
    surface3: Color(0xFF28462F),
    line: Color(0x29BEEB96),
    line2: Color(0x38BEEB96),
    text: Color(0xFFF4F8E8),
    quiet: Color(0xFFCCDABF),
    muted: Color(0xFFA9BC9B),
    highlight: Color(0xFFC9DB5A),
    pillBg: Color(0xFFF6F8E3),
    pillFg: ink,
    track: Color(0x29BEEB96),
    grid: Color(0x1FBEEB96),
    gold: [
      Color(0xFFF3F9C4),
      Color(0xFFCDE04C),
      Color(0xFF8FB22A),
      Color(0xFFE6F08F),
    ],
    categories: CategoryColors.dark,
    meshes: MeshFamilies.dark,
    cardShadow: [
      BoxShadow(
        color: Color(0xCC000000),
        blurRadius: 36,
        spreadRadius: -22,
        offset: Offset(0, 18),
      ),
    ],
  );

  static const light = ExsyPalette(
    brightness: Brightness.light,
    bg: Color(0xFFF1F5E8),
    glow: Color(0x00000000),
    surface: Color(0xFFFFFFFF),
    surface2: Color(0xFFE6EEDA),
    surface3: Color(0xFFDCE8CB),
    line: Color(0x120D2410),
    line2: Color(0x1F0D2410),
    text: Color(0xFF0D2410),
    quiet: Color(0xFF3E5236),
    muted: Color(0xFF566B4E),
    highlight: Color(0xFF2A6E14),
    pillBg: ink,
    pillFg: Color(0xFFFFFFFF),
    track: Color(0x140D2410),
    grid: Color(0x140D2410),
    gold: [
      Color(0xFF8CAE24),
      Color(0xFFD9B24E),
      Color(0xFF8A6212),
      Color(0xFFA9C32F),
    ],
    categories: CategoryColors.light,
    meshes: MeshFamilies.light,
    cardShadow: [
      BoxShadow(color: Color(0x0A101828), blurRadius: 2, offset: Offset(0, 1)),
      BoxShadow(
        color: Color(0x29101828),
        blurRadius: 26,
        spreadRadius: -14,
        offset: Offset(0, 10),
      ),
    ],
  );

  bool get isDark => brightness == Brightness.dark;

  /// The mode on screen, for code with no BuildContext (the older colour
  /// names in [AppColors]). Set by the app before it builds.
  static ExsyPalette current = dark;

  static void use(Brightness brightness) =>
      current = brightness == Brightness.dark ? dark : light;

  @override
  ExsyPalette copyWith() => this;

  // Modes switch whole, not by fading every colour.
  @override
  ExsyPalette lerp(ExsyPalette? other, double t) =>
      t < 0.5 || other == null ? this : other;
}

/// Each category's two-colour gradient, for its bar, ring segment and dot.
@immutable
class CategoryColors {
  const CategoryColors(this.byName, this.fallback);

  final Map<String, List<Color>> byName;
  final List<Color> fallback;

  List<Color> of(String? name) => byName[name] ?? fallback;

  static const dark = CategoryColors(
    {
      'Food & Dining': [Color(0xFFF3DDA0), Color(0xFFB9CE3C)],
      'Groceries': [Color(0xFFADE185), Color(0xFF3B901A)],
      'Bills & Utilities': [Color(0xFFF9ECC7), Color(0xFFCABF93)],
      'Transport': [Color(0xFFC2DDA0), Color(0xFF6F9A45)],
      'Shopping': [Color(0xFFEBB89A), Color(0xFFC27B58)],
      'Entertainment': [Color(0xFF9FE0D0), Color(0xFF2FA38E)],
    },
    [Color(0xFFC2DDA0), Color(0xFF6F9A45)],
  );

  static const light = CategoryColors(
    {
      'Food & Dining': [Color(0xFFB9CE3C), Color(0xFF5E7B14)],
      'Groceries': [Color(0xFF3B901A), Color(0xFF215817)],
      'Bills & Utilities': [Color(0xFFCABF93), Color(0xFF7A7550)],
      'Transport': [Color(0xFF6F9A45), Color(0xFF3E6A24)],
      'Shopping': [Color(0xFFC27B58), Color(0xFF8A4A2D)],
      'Entertainment': [Color(0xFF2FA38E), Color(0xFF17695A)],
    },
    [Color(0xFF6F9A45), Color(0xFF3E6A24)],
  );
}

/// A coloured card's look: a base colour with three soft blobs drifting
/// over it under ribbed glass, and the colour of what's written on it.
@immutable
class MeshColors {
  const MeshColors({
    required this.base,
    required this.blobs,
    required this.onCard,
    this.screenBlend = true,
    this.opacities = const [1, 1, 0.5],
    this.ribsOpacity = 1,
  });

  final Color base;

  /// The big blob top left, the one bottom right, the small one low in the
  /// middle.
  final List<Color> blobs;
  final Color onCard;

  /// Blobs lighten what's under them (dark cards); light cards lay them on
  /// top as they are.
  final bool screenBlend;

  /// Each blob's opacity.
  final List<double> opacities;
  final double ribsOpacity;

  bool get lightCard => onCard.computeLuminance() < 0.2;
}

/// The coloured-card families, each in both modes.
@immutable
class MeshFamilies {
  const MeshFamilies({
    required this.leaf,
    required this.teal,
    required this.gold,
    required this.pearl,
    required this.blend,
    required this.forest,
    required this.upi,
    required this.hero,
  });

  /// The spending card, first insight card, the first account, the profile.
  final MeshColors leaf;

  /// The second account.
  final MeshColors teal;

  /// The second insight card.
  final MeshColors gold;

  /// The third insight card, the privacy note.
  final MeshColors pearl;

  /// The month-against-month comparison.
  final MeshColors blend;

  /// Home's first insight card.
  final MeshColors forest;

  /// Home's "UPI moves" card.
  final MeshColors upi;

  /// Home's spending card - bigger, slower blobs with a gold one.
  final MeshColors hero;

  /// Account cards take these in turn.
  List<MeshColors> get accounts => [leaf, teal, blend, gold];

  static const _white = Color(0xFFFFFFFF);
  static const _ink = Color(0xFF0D2410);
  static const _goldInk = Color(0xFF1E1503);

  static const dark = MeshFamilies(
    leaf: MeshColors(
      base: Color(0xFF215817),
      blobs: [Color(0xFF3B901A), Color(0xFF6DB75C), Color(0xFFFFF3C4)],
      onCard: _white,
    ),
    teal: MeshColors(
      base: Color(0xFF0B4A4B),
      blobs: [Color(0xFF25A89C), Color(0xFF137A76), Color(0xFFCDF7EC)],
      onCard: _white,
    ),
    gold: MeshColors(
      base: Color(0xFFD9A528),
      blobs: [Color(0xFFFFE9A0), Color(0xFFB07A12), Color(0xFFFFF8DA)],
      onCard: _goldInk,
      screenBlend: false,
    ),
    pearl: MeshColors(
      base: Color(0xFFFBF4E8),
      blobs: [Color(0xFFFFFFFF), Color(0xFFC9DB5A), Color(0xFFADE185)],
      onCard: _ink,
      screenBlend: false,
      opacities: [1, 0.75, 0.75],
      ribsOpacity: 0.6,
    ),
    blend: MeshColors(
      base: Color(0xFF194916),
      blobs: [Color(0xFF4FA82A), Color(0xFF2E7C18), Color(0xFFFFF3C4)],
      onCard: _white,
    ),
    forest: MeshColors(
      base: Color(0xFF215817),
      blobs: [Color(0xFF3B901A), Color(0xFF2E7C18), Color(0xFFD5F2B0)],
      onCard: _white,
    ),
    upi: MeshColors(
      base: Color(0xFF1D5C16),
      blobs: [Color(0xFF4FA82A), Color(0xFF2E7C18), Color(0xFFC5DA48)],
      onCard: _white,
    ),
    hero: MeshColors(
      base: Color(0xFF215817),
      blobs: [Color(0xFF3F9A1C), Color(0xFFF2C14E), Color(0xFFFFF3C4)],
      opacities: [1, 0.9, 0.6],
      onCard: _white,
    ),
  );

  static const light = MeshFamilies(
    leaf: MeshColors(
      base: Color(0xFF11330F),
      blobs: [Color(0xFF215817), Color(0xFF3B901A), Color(0xFFF9ECC7)],
      onCard: _white,
    ),
    teal: MeshColors(
      base: Color(0xFF0A3A3C),
      blobs: [Color(0xFF1C8F86), Color(0xFF0F5F5C), Color(0xFFBFF0E4)],
      onCard: _white,
    ),
    gold: MeshColors(
      base: Color(0xFFB8862B),
      blobs: [Color(0xFFF3DC96), Color(0xFF8A6212), Color(0xFFFFF3C4)],
      onCard: _goldInk,
      screenBlend: false,
    ),
    pearl: MeshColors(
      base: Color(0xFFFBF4E8),
      blobs: [Color(0xFFFFFFFF), Color(0xFFC9DB5A), Color(0xFFADE185)],
      onCard: _ink,
      screenBlend: false,
      opacities: [1, 0.75, 0.75],
      ribsOpacity: 0.6,
    ),
    blend: MeshColors(
      base: Color(0xFF0B2A0A),
      blobs: [Color(0xFF3B901A), Color(0xFF215817), Color(0xFFF9ECC7)],
      onCard: _white,
    ),
    forest: MeshColors(
      base: Color(0xFF06150D),
      blobs: [Color(0xFF154513), Color(0xFF2A6E14), Color(0xFFADE185)],
      onCard: _white,
    ),
    upi: MeshColors(
      base: Color(0xFF0F300E),
      blobs: [Color(0xFF3B901A), Color(0xFF215817), Color(0xFFC9DB5A)],
      onCard: _white,
    ),
    hero: MeshColors(
      base: Color(0xFF10330F),
      blobs: [Color(0xFF3B901A), Color(0xFFC9A13F), Color(0xFFF9ECC7)],
      opacities: [1, 0.85, 0.55],
      onCard: _white,
    ),
  );
}

extension PaletteOf on BuildContext {
  /// exsy's colours for the current mode.
  ExsyPalette get palette =>
      Theme.of(this).extension<ExsyPalette>() ?? ExsyPalette.dark;
}
