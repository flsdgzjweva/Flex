import 'package:material_ui/material_ui.dart';

class StartPlanPager extends StatefulWidget {
  const StartPlanPager({
    super.key,
    required this.page,
    required this.pageCount,
    required this.pageBuilder,
    required this.onPageChanged,
  });

  final int page;
  final int pageCount;
  final IndexedWidgetBuilder pageBuilder;
  final ValueChanged<int> onPageChanged;

  @override
  State<StartPlanPager> createState() => _StartPlanPagerState();
}

class _StartPlanPagerState extends State<StartPlanPager> {
  late final _controller = PageController(
    initialPage: widget.page,
    keepPage: false,
  );

  @override
  void didUpdateWidget(StartPlanPager oldWidget) {
    super.didUpdateWidget(oldWidget);
    final target = widget.page;
    if (target == oldWidget.page) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_controller.hasClients || widget.page != target) return;
      final current = _controller.page;
      if (current == null || current == target) return;
      if ((current - target).abs() > 1) {
        _controller.jumpToPage(target);
      } else {
        _controller.animateToPage(
          target,
          duration: kTabScrollDuration,
          curve: Curves.ease,
        );
      }
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollEndNotification>(
        onNotification: (notification) {
          if (notification.depth != 0 || notification.metrics is! PageMetrics)
            return false;
          final page = (notification.metrics as PageMetrics).page?.round();
          final previousPage = widget.page;
          if (page == null || page == previousPage) return false;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                _controller.hasClients &&
                !_controller.position.isScrollingNotifier.value &&
                _controller.page?.round() == page &&
                page < widget.pageCount &&
                widget.page == previousPage) {
              widget.onPageChanged(page);
            }
          });
          return false;
        },
        child: PageView.builder(
          key: const Key('workout-swipe-area'),
          controller: _controller,
          physics: const AlwaysScrollableScrollPhysics(),
          itemCount: widget.pageCount,
          itemBuilder: widget.pageBuilder,
        ),
      );
}
