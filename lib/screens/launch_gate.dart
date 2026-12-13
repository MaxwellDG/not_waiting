import 'package:flutter/material.dart';

import '../services/secure_local_store.dart';
import '../widgets/storage_error_view.dart';
import 'home_screen.dart';
import 'welcome_screen.dart';

/// DEV ONLY: while true, the app always opens on the dashboard ([HomeScreen])
/// instead of running the welcome flow. Set to false to restore the normal
/// launch decision below.
const bool kDevAlwaysStartOnHome = true;

/// Decides the first screen: [WelcomeScreen] ("Welcome / Pick an agent") when
/// this app has nothing saved in secure storage, otherwise
/// the existing [HomeScreen]. Shows a brief loading state while checking.
class LaunchGate extends StatefulWidget {
  final SecureLocalStore? store;

  /// Screen shown when saved data exists. Defaults to [HomeScreen];
  /// overridable in tests.
  final WidgetBuilder? homeBuilder;

  /// Overrides [kDevAlwaysStartOnHome] (used by tests to exercise the
  /// normal welcome flow).
  final bool? alwaysStartOnHome;

  const LaunchGate({
    super.key,
    this.store,
    this.homeBuilder,
    this.alwaysStartOnHome,
  });

  @override
  State<LaunchGate> createState() => _LaunchGateState();
}

class _LaunchGateState extends State<LaunchGate> {
  late Future<bool> _hasData;

  SecureLocalStore get _store => widget.store ?? SecureLocalStore.instance;

  @override
  void initState() {
    super.initState();
    // In dev mode the dashboard is shown directly; don't touch secure storage.
    _hasData = (widget.alwaysStartOnHome ?? kDevAlwaysStartOnHome)
        ? Future.value(true)
        : _store.hasAnyData();
  }

  void _retry() {
    setState(() {
      _hasData = _store.hasAnyData();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.alwaysStartOnHome ?? kDevAlwaysStartOnHome) {
      return widget.homeBuilder?.call(context) ?? const HomeScreen();
    }
    return FutureBuilder<bool>(
      future: _hasData,
      builder: (context, snapshot) {
        final Widget child;
        if (snapshot.connectionState != ConnectionState.done) {
          child = const Scaffold(
            key: ValueKey('launch-loading'),
            body: Center(child: CircularProgressIndicator()),
          );
        } else if (snapshot.hasError) {
          final error = snapshot.error;
          child = Scaffold(
            body: StorageErrorView(
              message: error is SecureStorageException
                  ? error.message
                  : SecureLocalStore.friendlyError('load', error!),
              onRetry: _retry,
            ),
          );
        } else {
          child = snapshot.data!
              ? (widget.homeBuilder?.call(context) ?? const HomeScreen())
              : const WelcomeScreen();
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 200),
          child: child,
        );
      },
    );
  }
}
