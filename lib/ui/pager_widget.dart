import 'dart:async';

import 'package:dualmate/common/data/preferences/preferences_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:kiwi/kiwi.dart';

/// Sibling views within one destination. Taps and swipes share a controller.
class PagerWidget extends StatefulWidget {
  final List<PageDefinition> pages;
  final String? pagesId;
  final ValueNotifier<int?>? forcedPage;

  const PagerWidget({
    super.key,
    required this.pages,
    this.pagesId,
    this.forcedPage,
  });

  @override
  State<PagerWidget> createState() => _PagerWidgetState();
}

class _PagerWidgetState extends State<PagerWidget>
    with TickerProviderStateMixin {
  final PreferencesProvider preferencesProvider = KiwiContainer().resolve();
  late TabController _controller;
  Duration? _duration;
  int _currentPage = 0;
  bool _hasSelection = false;
  int? _pendingPageToPersist;

  @override
  void initState() {
    super.initState();
    widget.forcedPage?.addListener(_handleForcedPage);
    unawaited(_restorePage());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // TabBarView reads its slide duration from the controller, even on index assignment.
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : kTabScrollDuration;
    if (_duration == duration) return;
    if (_duration != null) _controller.dispose();
    _duration = duration;
    _createController();
    _handleForcedPage();
  }

  void _createController() {
    _controller = TabController(
      length: widget.pages.length,
      vsync: this,
      initialIndex: _currentPage,
      animationDuration: _duration,
    )..addListener(_selectionChanged);
  }

  @override
  void didUpdateWidget(covariant PagerWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.pages.length != oldWidget.pages.length) {
      _controller.dispose();
      _currentPage = _currentPage.clamp(0, widget.pages.length - 1);
      _createController();
    }
    if (widget.forcedPage != oldWidget.forcedPage) {
      oldWidget.forcedPage?.removeListener(_handleForcedPage);
      widget.forcedPage?.addListener(_handleForcedPage);
      _handleForcedPage();
    }
  }

  @override
  void dispose() {
    widget.forcedPage?.removeListener(_handleForcedPage);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          key: const ValueKey<String>('pager_view_switcher'),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: AnimatedBuilder(
            animation: _controller.animation ?? _controller,
            builder: (context, _) {
              final active = _controller.indexIsChanging
                  ? _controller.index
                  : (_controller.animation?.value.round() ?? _controller.index)
                        .clamp(0, widget.pages.length - 1);
              return Row(
                children: [
                  for (var i = 0; i < widget.pages.length; i++) ...[
                    if (i > 0) const SizedBox(width: 2),
                    Expanded(child: _tab(context, i, selected: i == active)),
                  ],
                ],
              );
            },
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _controller,
            children: [
              for (final page in widget.pages) _KeptPage(builder: page.builder),
            ],
          ),
        ),
      ],
    );
  }

  Widget _tab(BuildContext context, int index, {required bool selected}) {
    final colors = Theme.of(context).colorScheme;
    final page = widget.pages[index];
    final icon = selected ? page.selectedIcon ?? page.icon : page.icon;
    const outer = Radius.circular(24);
    const inner = Radius.circular(8);
    return Semantics(
      selected: selected,
      child: FilledButton.tonalIcon(
        key: ValueKey('page_tab_$index'),
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, kMinInteractiveDimension),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          backgroundColor: selected
              ? colors.secondaryContainer
              : colors.surfaceContainerHigh,
          foregroundColor: selected
              ? colors.onSecondaryContainer
              : colors.onSurfaceVariant,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.horizontal(
              left: selected || index == 0 ? outer : inner,
              right: selected || index == widget.pages.length - 1
                  ? outer
                  : inner,
            ),
          ),
        ),
        onPressed: () {
          if (index == _controller.index) return;
          HapticFeedback.selectionClick().catchError((Object _) {});
          _controller.animateTo(index);
        },
        icon: icon == null ? null : Icon(icon, size: 18),
        label: Text(page.text, textAlign: TextAlign.center),
      ),
    );
  }

  void _selectionChanged() {
    if (_controller.index == _currentPage) return;
    _currentPage = _controller.index;
    _hasSelection = true;
    final id = widget.pagesId;
    if (id == null) return;
    final scheduled = _pendingPageToPersist != null;
    _pendingPageToPersist = _currentPage;
    if (scheduled) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final page = _pendingPageToPersist;
      _pendingPageToPersist = null;
      if (page != null)
        unawaited(preferencesProvider.set("${id}_active_page", page));
    });
  }

  Future<void> _restorePage() async {
    final id = widget.pagesId;
    if (id == null) return;
    final page = await preferencesProvider.get<int>("${id}_active_page");
    if (!mounted ||
        _hasSelection ||
        page == null ||
        page < 0 ||
        page >= widget.pages.length)
      return;
    _currentPage = page;
    _controller.index = page;
  }

  void _handleForcedPage() {
    final page = widget.forcedPage?.value;
    if (page == null || page < 0 || page >= widget.pages.length) return;
    _hasSelection = true;
    _controller.index = page;
    widget.forcedPage?.value = null;
  }
}

class _KeptPage extends StatefulWidget {
  const _KeptPage({required this.builder});
  final WidgetBuilder builder;
  @override
  State<_KeptPage> createState() => _KeptPageState();
}

class _KeptPageState extends State<_KeptPage>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;
  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.builder(context);
  }
}

class PageDefinition {
  final String text;
  final IconData? icon;
  final IconData? selectedIcon;
  final WidgetBuilder builder;
  PageDefinition({
    required this.text,
    this.icon,
    this.selectedIcon,
    required this.builder,
  });
}
