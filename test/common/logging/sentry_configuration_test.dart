import 'package:dualmate/common/logging/sentry_configuration.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  test('local release builds default to QA and honor explicit overrides', () {
    expect(
      sentryEnvironment(
        configured: '',
        releaseMode: true,
        flavor: 'localrelease',
      ),
      'qa',
    );
    expect(
      sentryEnvironment(configured: '', releaseMode: true, flavor: null),
      'production',
    );
    expect(sentryEnvironment(configured: '', releaseMode: false), 'debug');
    expect(
      sentryEnvironment(
        configured: ' staging ',
        releaseMode: true,
        flavor: 'localrelease',
      ),
      'staging',
    );
  });

  test('release trace sampling remains low', () {
    expect(sentryTraceSampleRate(releaseMode: true), 0.1);
    expect(sentryTraceSampleRate(releaseMode: false), 1.0);
  });

  test('performance fixture runs keep Sentry disabled', () {
    expect(isSentryRuntimeEnabled(performanceFixtureMode: true), isFalse);
    expect(isSentryRuntimeEnabled(performanceFixtureMode: false), isTrue);
  });

  test('privacy-sensitive Sentry features stay disabled', () async {
    final options = SentryFlutterOptions();

    await configureSentryOptions(options);

    expect(options.sendDefaultPii, isFalse);
    expect(options.beforeSendLog, isNotNull);
    expect(
      await options.beforeSendLog!(
        SentryLog(
          timestamp: DateTime(2026),
          traceId: SentryId.newId(),
          level: SentryLogLevel.info,
          body: 'sample log',
          attributes: {},
        ),
        Hint(),
      ),
      isNull,
    );
    expect(options.attachScreenshot, isFalse);
    expect(options.replay.sessionSampleRate, 0.0);
    expect(options.replay.onErrorSampleRate, 0.0);
    expect(options.enableUserInteractionBreadcrumbs, isFalse);
    expect(options.enableUserInteractionTracing, isFalse);
    expect(options.enableAutoPerformanceTracing, isTrue);
    expect(options.enableFramesTracking, isTrue);
    expect(options.tracesSampleRate, sentryTraceSampleRate());
    expect(options.beforeSend, isNotNull);
    expect(options.beforeSendTransaction, isNotNull);
    expect(options.beforeBreadcrumb, isNotNull);
    expect(options.diagnosticLevel, isA<SentryLevel>());
  });
}
