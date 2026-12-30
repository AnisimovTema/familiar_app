import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Explicitly curated glyphs from the supplied vector artwork. A fallback is
/// present only where no semantically equivalent supplied glyph was found.
enum FamiliarGlyph {
  add.asset('assets/icons/add-1.svg'),
  addCircleOutline.asset('assets/icons/add-circle.svg'),
  arrowBackIosNew.asset('assets/icons/chevron-left.svg'),
  arrowDropDown.asset('assets/icons/chevron-down.svg'),
  arrowUpward.asset('assets/icons/arrow-up-1.svg'),
  autoAwesome.asset('assets/icons/artificial-intelligence-spark.svg'),
  autoAwesomeOutlined.asset('assets/icons/artificial-intelligence-spark.svg'),
  avTimer.fallback(Icons.av_timer),
  bookmarkOutline.asset('assets/icons/bookmark.svg'),
  calendarMonthOutlined.asset('assets/icons/blank-calendar.svg'),
  calendarTodayOutlined.asset('assets/icons/blank-calendar.svg'),
  cancelOutlined.asset('assets/icons/close-square.svg'),
  centerFocusStrong.asset('assets/icons/focus-points.svg'),
  chatBubble.asset('assets/icons/chat-bubble-oval.svg'),
  chatBubbleOutline.asset('assets/icons/chat-bubble-oval.svg'),
  check.asset('assets/icons/check.svg'),
  checkCircleOutline.asset('assets/icons/check-square.svg'),
  checklistRtl.asset('assets/icons/task-list.svg'),
  chevronRight.asset('assets/icons/chevron-right.svg'),
  circle.fallback(Icons.circle),
  clear.asset('assets/icons/close-square.svg'),
  close.asset('assets/icons/close-square.svg'),
  code.asset('assets/icons/curly-brackets.svg'),
  deleteOutline.asset('assets/icons/recycle-bin-2.svg'),
  descriptionOutlined.asset('assets/icons/document.svg'),
  editNote.asset('assets/icons/new-sticky-note.svg'),
  editOutlined.asset('assets/icons/pencil.svg'),
  eventAvailableOutlined.asset('assets/icons/calendar-star.svg'),
  eventNoteOutlined.asset('assets/icons/calendar-edit.svg'),
  eventOutlined.asset('assets/icons/blank-calendar.svg'),
  expandLess.asset('assets/icons/chevron-up.svg'),
  expandMore.asset('assets/icons/chevron-down.svg'),
  factCheckOutlined.asset('assets/icons/clipboard-check.svg'),
  folderOutlined.asset('assets/icons/folder.svg'),
  home.asset('assets/icons/home-3.svg'),
  homeOutlined.asset('assets/icons/home-3.svg'),
  hubOutlined.asset('assets/icons/network.svg'),
  imageOutlined.asset('assets/icons/landscape-2.svg'),
  keyboardArrowDown.asset('assets/icons/chevron-down.svg'),
  keyboardArrowUp.asset('assets/icons/chevron-up.svg'),
  lightbulbOutline.asset('assets/icons/lightbulb.svg'),
  link.asset('assets/icons/link-chain.svg'),
  list.asset('assets/icons/bullet-list.svg'),
  lockOpen.asset('assets/icons/unlock.svg'),
  lockOutline.asset('assets/icons/lock.svg'),
  menu.fallback(Icons.menu),
  micNone.asset('assets/icons/voice-mail.svg'),
  movieOutlined.asset('assets/icons/film-slate.svg'),
  notificationsActiveOutlined.asset(
    'assets/icons/ringing-bell-notification.svg',
  ),
  notificationsNone.asset('assets/icons/notification.svg'),
  person.asset('assets/icons/user-single-neutral-male.svg'),
  personOutline.asset('assets/icons/user-single-neutral-male.svg'),
  psychologyOutlined.asset('assets/icons/brain-cognitive.svg'),
  radioButtonUnchecked.asset('assets/icons/circle.svg'),
  refresh.asset('assets/icons/arrow-round-right.svg'),
  remove.asset('assets/icons/subtract-1.svg'),
  removeCircleOutline.asset('assets/icons/subtract-circle.svg'),
  rotateLeft.asset('assets/icons/rotate-content-left.svg'),
  rotateRight.asset('assets/icons/rotate-content-right.svg'),
  schoolOutlined.asset('assets/icons/graduation-cap.svg'),
  search.asset('assets/icons/magnifying-glass.svg'),
  stickyNote2Outlined.asset('assets/icons/blank-notepad.svg'),
  stopCircleOutlined.asset('assets/icons/button-stop.svg'),
  timerOutlined.fallback(Icons.timer_outlined),
  tune.asset('assets/icons/vertical-slider-square.svg'),
  undo.fallback(Icons.undo),
  verticalAlignTop.fallback(Icons.vertical_align_top),
  wbSunnyOutlined.asset('assets/icons/sun-cloud.svg');

  const FamiliarGlyph.asset(this.assetPath) : materialFallback = null;
  const FamiliarGlyph.fallback(this.materialFallback) : assetPath = null;

  final String? assetPath;
  final IconData? materialFallback;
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
      child: SvgPicture.asset(
        glyph.assetPath!,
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
