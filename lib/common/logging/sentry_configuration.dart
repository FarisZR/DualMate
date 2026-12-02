import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

import '../appstart/performance_fixture_mode.dart';
import 'sentry_scrubber.dart';

const String _sentryDsn =
    'https://c066b6ee9a0627975699781ebdf378bd@o4511192693014528.ingest.de.sentry.io/4511192695046224';
const String _sentryRelease = String.fromEnvironment('SENTRY_RELEASE');
const String _sentryEnvironment = String.fromEnvironment('SENTRY_ENVIRONMENT');

String get sentryDsn => _sentryDsn.trim();

bool isSentryConfigured({String? dsn}) {
  return (dsn ?? _sentryDsn).trim().isNotEmpty;
}

/// Profiling fixtures deliberately exercise failure paths while recording them
/// locally. They must not create remote error reports or tracing overhead.
bool isSentryRuntimeEnabled({
  bool performanceFixtureMode = isPerformanceFixtureMode,
}) {
  return !performanceFixtureMode && isSentryConfigured();
}

double sentryTraceSampleRate({bool releaseMode = kReleaseMode}) {
  return releaseMode ? 0.1 : 1.0;
}

String sentryEnvironment({
  String configured = _sentryEnvironment,
  bool releaseMode = kReleaseMode,
  String? flavor = appFlavor,
}) {
  final environment = configured.trim();
  if (environment.isNotEmpty) return environment;
  if (!releaseMode) return 'debug';
  return flavor == 'localrelease' ? 'qa' : 'production';
}

Future<void> configureSentryOptions(SentryFlutterOptions options) async {
  options.dsn = sentryDsn;
  options.debug = !kReleaseMode;
  options.diagnosticLevel = kReleaseMode ? SentryLevel.info : SentryLevel.debug;
  final trimmedRelease = _sentryRelease.trim();
  options.environment = sentryEnvironment();
  if (trimmedRelease.isNotEmpty) {
    options.release = trimmedRelease;
  }
  options.sendDefaultPii = false;
  options.beforeSendLog = (_, __) => null;
  options.enableAutoPerformanceTracing = true;
  options.enableFramesTracking = true;
  options.enableAutoSessionTracking = true;
  options.enableNativeCrashHandling = true;
  options.enableUserInteractionBreadcrumbs = false;
  options.enableUserInteractionTracing = false;
  options.attachScreenshot = false;
  options.tracesSampleRate = sentryTraceSampleRate();
  options.replay.sessionSampleRate = 0.0;
  options.replay.onErrorSampleRate = 0.0;
  options.beforeSend = scrubSentryEvent;
  options.beforeSendTransaction = scrubSentryTransaction;
  options.beforeBreadcrumb = scrubSentryBreadcrumb;
}
