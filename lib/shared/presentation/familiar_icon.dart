import 'package:flutter/material.dart';
import 'package:familiar/gen/assets.gen.dart';

/// Explicitly curated glyphs from the supplied vector artwork. A fallback is
/// present only where no semantically equivalent supplied glyph was found.
enum FamiliarGlyph {
  add,
  addCircleOutline,
  arrowBackIosNew,
  arrowDropDown,
  arrowUpward,
  autoAwesome,
  autoAwesomeOutlined,
  avTimer(Icons.av_timer),
  bookmarkOutline,
  calendarMonthOutlined,
  calendarTodayOutlined,
  cancelOutlined,
  centerFocusStrong,
  chatBubble,
  chatBubbleOutline,
  check,
  checkCircleOutline,
  checklistRtl,
  chevronRight,
  circle(Icons.circle),
  clear,
  close,
  code,
  deleteOutline,
  descriptionOutlined,
  editNote,
  editOutlined,
  eventAvailableOutlined,
  eventNoteOutlined,
  eventOutlined,
  expandLess,
  expandMore,
  factCheckOutlined,
  folderOutlined,
  home,
  homeOutlined,
  hubOutlined,
  imageOutlined,
  keyboardArrowDown,
  keyboardArrowUp,
  lightbulbOutline,
  link,
  list,
  lockOpen,
  lockOutline,
  menu(Icons.menu),
  micNone,
  movieOutlined,
  notificationsActiveOutlined,
  notificationsNone,
  person,
  personOutline,
  psychologyOutlined,
  radioButtonUnchecked,
  refresh,
  remove,
  removeCircleOutline,
  rotateLeft,
  rotateRight,
  schoolOutlined,
  search,
  stickyNote2Outlined,
  stopCircleOutlined,
  timerOutlined(Icons.timer_outlined),
  tune,
  undo(Icons.undo),
  verticalAlignTop(Icons.vertical_align_top),
  wbSunnyOutlined;

  const FamiliarGlyph([this.materialFallback]);

  final IconData? materialFallback;

  /// The generated catalog is the single source of asset paths.
  /// Unmapped glyphs intentionally retain their original Material fallback.
  SvgGenImage? get asset => switch (this) {
    FamiliarGlyph.add => Assets.icons.add1,
    FamiliarGlyph.addCircleOutline => Assets.icons.addCircle,
    FamiliarGlyph.arrowBackIosNew => Assets.icons.chevronLeft,
    FamiliarGlyph.arrowDropDown => Assets.icons.chevronDown,
    FamiliarGlyph.arrowUpward => Assets.icons.arrowUp1,
    FamiliarGlyph.autoAwesome => Assets.icons.artificialIntelligenceSpark,
    FamiliarGlyph.autoAwesomeOutlined =>
      Assets.icons.artificialIntelligenceSpark,
    FamiliarGlyph.avTimer => null,
    FamiliarGlyph.bookmarkOutline => Assets.icons.bookmark,
    FamiliarGlyph.calendarMonthOutlined => Assets.icons.blankCalendar,
    FamiliarGlyph.calendarTodayOutlined => Assets.icons.blankCalendar,
    FamiliarGlyph.cancelOutlined => Assets.icons.closeSquare,
    FamiliarGlyph.centerFocusStrong => Assets.icons.focusPoints,
    FamiliarGlyph.chatBubble => Assets.icons.chatBubbleOval,
    FamiliarGlyph.chatBubbleOutline => Assets.icons.chatBubbleOval,
    FamiliarGlyph.check => Assets.icons.check,
    FamiliarGlyph.checkCircleOutline => Assets.icons.checkSquare,
    FamiliarGlyph.checklistRtl => Assets.icons.taskList,
    FamiliarGlyph.chevronRight => Assets.icons.chevronRight,
    FamiliarGlyph.circle => null,
    FamiliarGlyph.clear => Assets.icons.closeSquare,
    FamiliarGlyph.close => Assets.icons.closeSquare,
    FamiliarGlyph.code => Assets.icons.curlyBrackets,
    FamiliarGlyph.deleteOutline => Assets.icons.recycleBin2,
    FamiliarGlyph.descriptionOutlined => Assets.icons.document,
    FamiliarGlyph.editNote => Assets.icons.newStickyNote,
    FamiliarGlyph.editOutlined => Assets.icons.pencil,
    FamiliarGlyph.eventAvailableOutlined => Assets.icons.calendarStar,
    FamiliarGlyph.eventNoteOutlined => Assets.icons.calendarEdit,
    FamiliarGlyph.eventOutlined => Assets.icons.blankCalendar,
    FamiliarGlyph.expandLess => Assets.icons.chevronUp,
    FamiliarGlyph.expandMore => Assets.icons.chevronDown,
    FamiliarGlyph.factCheckOutlined => Assets.icons.clipboardCheck,
    FamiliarGlyph.folderOutlined => Assets.icons.folder,
    FamiliarGlyph.home => Assets.icons.home3,
    FamiliarGlyph.homeOutlined => Assets.icons.home3,
    FamiliarGlyph.hubOutlined => Assets.icons.network,
    FamiliarGlyph.imageOutlined => Assets.icons.landscape2,
    FamiliarGlyph.keyboardArrowDown => Assets.icons.chevronDown,
    FamiliarGlyph.keyboardArrowUp => Assets.icons.chevronUp,
    FamiliarGlyph.lightbulbOutline => Assets.icons.lightbulb,
    FamiliarGlyph.link => Assets.icons.linkChain,
    FamiliarGlyph.list => Assets.icons.bulletList,
    FamiliarGlyph.lockOpen => Assets.icons.unlock,
    FamiliarGlyph.lockOutline => Assets.icons.lock,
    FamiliarGlyph.menu => null,
    FamiliarGlyph.micNone => Assets.icons.voiceMail,
    FamiliarGlyph.movieOutlined => Assets.icons.filmSlate,
    FamiliarGlyph.notificationsActiveOutlined =>
      Assets.icons.ringingBellNotification,
    FamiliarGlyph.notificationsNone => Assets.icons.notification,
    FamiliarGlyph.person => Assets.icons.userSingleNeutralMale,
    FamiliarGlyph.personOutline => Assets.icons.userSingleNeutralMale,
    FamiliarGlyph.psychologyOutlined => Assets.icons.brainCognitive,
    FamiliarGlyph.radioButtonUnchecked => Assets.icons.circle,
    FamiliarGlyph.refresh => Assets.icons.arrowRoundRight,
    FamiliarGlyph.remove => Assets.icons.subtract1,
    FamiliarGlyph.removeCircleOutline => Assets.icons.subtractCircle,
    FamiliarGlyph.rotateLeft => Assets.icons.rotateContentLeft,
    FamiliarGlyph.rotateRight => Assets.icons.rotateContentRight,
    FamiliarGlyph.schoolOutlined => Assets.icons.graduationCap,
    FamiliarGlyph.search => Assets.icons.magnifyingGlass,
    FamiliarGlyph.stickyNote2Outlined => Assets.icons.blankNotepad,
    FamiliarGlyph.stopCircleOutlined => Assets.icons.buttonStop,
    FamiliarGlyph.timerOutlined => null,
    FamiliarGlyph.tune => Assets.icons.verticalSliderSquare,
    FamiliarGlyph.undo => null,
    FamiliarGlyph.verticalAlignTop => null,
    FamiliarGlyph.wbSunnyOutlined => Assets.icons.sunCloud,
  };

  String? get assetPath => asset?.path;
}

/// Theme-aware SVG glyph. The surrounding button owns the action semantics;
/// a standalone status glyph may provide its own explicit semantic label.
class FamiliarIcon extends StatelessWidget {
  const FamiliarIcon(
    this.glyph, {
    this.size,
    this.color,
    this.semanticLabel,
    super.key,
  });

  final FamiliarGlyph glyph;
  final double? size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = IconTheme.of(context);
    final fallback = glyph.materialFallback;
    if (fallback != null) {
      return Icon(
        fallback,
        size: size,
        color: color,
        semanticLabel: semanticLabel,
      );
    }
    final extent = size ?? theme.size ?? 24;
    final tint =
        color ?? theme.color ?? Theme.of(context).colorScheme.onSurface;
    final opacity = theme.opacity ?? 1;
    // Match Icon: tight parent slots must not stretch the painted artwork.
    return Center(
      widthFactor: 1,
      heightFactor: 1,
      child: glyph.asset!.svg(
        width: extent,
        height: extent,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(
          tint.withValues(alpha: tint.a * opacity),
          BlendMode.srcIn,
        ),
        semanticsLabel: semanticLabel,
        excludeFromSemantics: semanticLabel == null,
        // Preserve the allocated slot while the asset is loading.
        placeholderBuilder: (_) => SizedBox(width: extent, height: extent),
      ),
    );
  }
}
