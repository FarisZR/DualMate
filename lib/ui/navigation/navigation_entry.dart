import 'package:dualmate/common/ui/viewmodels/base_view_model.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

abstract class NavigationEntry<T extends BaseViewModel> {
  T? _viewModel;
  Future<void>? _preparation;

  String get route;

  String title(BuildContext context);

  String navigationLabel(BuildContext context) => title(context);

  Widget icon(BuildContext context);

  Widget selectedIcon(BuildContext context) => icon(context);

  bool get ownsAppBar => false;

  /// Runs [prepareSection] once per view model; concurrent callers share the
  /// run and a failed run is retried by the next call.
  Future<void> prepare() {
    _dropDisposedViewModel();
    final existing = _preparation;
    if (existing != null) return existing;
    late final Future<void> preparation;
    preparation = _prepare().catchError((Object error, StackTrace trace) {
      if (identical(_preparation, preparation)) _preparation = null;
      Error.throwWithStackTrace(error, trace);
    });
    return _preparation = preparation;
  }

  Future<void> _prepare() async {
    viewModel();
    await prepareSection();
  }

  /// Section-owned view-model or cache preparation. It must not mount widgets;
  /// only [activate] builds the section.
  Future<void> prepareSection() async {}

  Widget activate(BuildContext context) {
    return ChangeNotifierProvider<T>.value(
      value: viewModel(),
      child: build(context),
    );
  }

  Widget build(BuildContext context);

  T viewModel() {
    _dropDisposedViewModel();
    return _viewModel ??= initViewModel();
  }

  void _dropDisposedViewModel() {
    if (!(_viewModel?.isDisposed ?? false)) return;
    _viewModel = null;
    _preparation = null;
  }

  T initViewModel();

  List<Widget> appBarActions(BuildContext context) => [];
}
