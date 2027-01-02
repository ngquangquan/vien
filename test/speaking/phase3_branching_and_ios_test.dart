import 'package:drift/native.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vien/core/database/app_database.dart';
import 'package:vien/core/speaking/speaking_service.dart';
import 'package:vien/features/speaking/data/speaking_repository.dart';
import 'package:vien/features/speaking/domain/branching_scenarios.dart';
import 'package:vien/features/speaking/domain/dialogue_models.dart';
import 'package:vien/features/speaking/presentation/branching_scenario_screen.dart';

void main() {
  group('BranchingScenario graph integrity', () {
    test('all 8 scenarios form valid acyclic graphs with >= 2 endings each', () {
      expect(BranchingScenario.scenarios, hasLength(8));
      expect(
        BranchingScenario.scenarios.map((s) => s.id).toSet(),
        hasLength(8),
      );

      final levels = BranchingScenario.scenarios.map((s) => s.cefrLevel).toSet();
      expect(levels, {'A1', 'A2', 'B1', 'B2', 'C1'});

      for (final scenario in BranchingScenario.scenarios) {
        expect(scenario.nodes.containsKey(scenario.startNodeId), isTrue);
        expect(
          DialogueTopicCategories.all.contains(scenario.topicCategory),
          isTrue,
          reason: 'Invalid category on ${scenario.id}',
        );
        expect(
          scenario.totalEndings,
          greaterThanOrEqualTo(2),
          reason: '${scenario.id} must have >= 2 endings',
        );

        // Verify all links are valid and acyclic via DFS
        final visiting = <String>{};
        final visited = <String>{};
        final reachableEndings = <String>{};

        void dfs(String nodeId) {
          expect(
            visiting.contains(nodeId),
            isFalse,
            reason: 'Cycle detected in ${scenario.id} at $nodeId',
          );
          if (visited.contains(nodeId)) return;
          visiting.add(nodeId);
          final node = scenario.nodes[nodeId];
          expect(
            node,
            isNotNull,
            reason: 'Missing node $nodeId in ${scenario.id}',
          );
          expect(node!.partnerEn, isNotEmpty);
          expect(node.partnerVi, isNotEmpty);
          if (node.isEnding) {
            expect(node.endingTitleVi, isNotNull);
            expect(node.endingTipVi, isNotNull);
            reachableEndings.add(nodeId);
          } else {
            for (final c in node.choices) {
              expect(c.intentVi, isNotEmpty);
              expect(c.expectedEn, isNotEmpty);
              expect(c.vi, isNotEmpty);
              expect(
                scenario.nodes.containsKey(c.nextNodeId),
                isTrue,
                reason:
                    'Broken edge ${c.id} -> ${c.nextNodeId} in ${scenario.id}',
              );
              dfs(c.nextNodeId);
            }
          }
          visiting.remove(nodeId);
          visited.add(nodeId);
        }

        dfs(scenario.startNodeId);
        expect(reachableEndings.length, scenario.totalEndings);
      }

      expect(
        BranchingScenario.filtered(cefrLevel: 'B1'),
        hasLength(2),
      );
      expect(
        BranchingScenario.filtered(
          topicCategory: DialogueTopicCategories.travel,
        ),
        hasLength(2),
      );
    });
  });

  group('BranchingScenarioScreen widget flow on 360px phone', () {
    late AppDatabase db;
    late SpeakingRepository speakingRepo;

    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      speakingRepo = SpeakingRepository(db);
    });

    tearDown(() async {
      await db.close();
    });

    testWidgets(
      'navigates dynamic branch to ending, persists progress, and supports trying another branch',
      (tester) async {
        tester.view.physicalSize = const Size(360, 840);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final cafeScenario = BranchingScenario.scenarios.firstWhere(
          (s) => s.id == 'br-a1-cafe-out',
        );

        await tester.pumpWidget(
          MaterialApp(
            home: BranchingScenarioScreen(
              scenario: cafeScenario,
              speakingService: SpeakingService(),
              speakingRepo: speakingRepo,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Quán cà phê hết món bạn muốn gọi'), findsOneWidget);

        // Toggle blind partner listening
        await tester.tap(find.text('Ẩn chữ đối phương'));
        await tester.pumpAndSettle();
        expect(
          find.text('Lời đối phương đang ẩn — hãy nghe trước rồi chọn phản ứng!'),
          findsOneWidget,
        );

        // Choose quick polite leave branch -> reaches ending in 1 turn
        await tester.scrollUntilVisible(
          find.text('Từ chối lịch sự và hẹn quay lại sau'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Từ chối lịch sự và hẹn quay lại sau'));
        await tester.pumpAndSettle();

        // View model answer + alternatives
        await tester.scrollUntilVisible(
          find.text('Xem câu mẫu'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Xem câu mẫu'));
        await tester.pumpAndSettle();
        expect(find.textContaining('Cách nói tự nhiên khác:'), findsOneWidget);

        // Complete turn offline via self-assessment
        await tester.scrollUntilVisible(
          find.text('Nói trôi chảy'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Nói trôi chảy'));
        await tester.pumpAndSettle();

        expect(find.text('Từ chối nhẹ nhàng & lịch sự'), findsOneWidget);

        final prog = await speakingRepo.getProgress();
        expect(prog.dialogueProgress['br-a1-cafe-out']?.completedCount, 1);
        expect(prog.dialogueProgress['br-a1-cafe-out']?.highestLevelCompleted, 3);
        expect(prog.completedBranchingCount, 1);
        expect(prog.completedDialoguesCount, 0);

        // Try another branch resets to start node cleanly
        await tester.scrollUntilVisible(
          find.text('Thử nhánh phản ứng khác'),
          200,
          scrollable: find.byType(Scrollable).first,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Thử nhánh phản ứng khác'));
        await tester.pumpAndSettle();

        expect(find.text('Chọn hướng phản ứng của bạn:'), findsOneWidget);
      },
    );
  });

  group('SpeakingService iOS platform support', () {
    const channel = MethodChannel(SpeakingService.channelName);

    tearDown(() {
      debugDefaultTargetPlatformOverride = null;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    testWidgets('invokes native bridge and receives mic level on iOS', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      try {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, (call) async {
              if (call.method == 'getCapabilities') {
                return {
                  'canRecord': true,
                  'canRecognize': true,
                  'hasPermission': true,
                };
              }
              return null;
            });

        final service = SpeakingService();
        double? receivedLevel;
        service.onMicLevel = (lvl) => receivedLevel = lvl;

        final caps = await service.getCapabilities();
        expect(caps.canRecord, isTrue);
        expect(caps.canRecognize, isTrue);
        expect(caps.hasPermission, isTrue);

        // Simulate native iOS sending mic level event back over MethodChannel
        const codec = StandardMethodCodec();
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              SpeakingService.channelName,
              codec.encodeMethodCall(const MethodCall('onMicLevel', 0.65)),
              (_) {},
            );
        expect(receivedLevel, closeTo(0.65, 0.001));
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });
  });
}
