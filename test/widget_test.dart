import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';
import 'package:papermind/core/native/device_profile.dart';
import 'package:papermind/features/benchmark/domain/benchmark_result.dart';
import 'package:papermind/features/benchmark/presentation/benchmark_page.dart';
import 'package:papermind/features/benchmark/presentation/bloc/benchmark_cubit.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/library/domain/import_document.dart';
import 'package:papermind/features/library/presentation/bloc/library_bloc.dart';
import 'package:papermind/features/library/presentation/library_page.dart';
import 'package:papermind/features/qa/presentation/bloc/chat_bloc.dart';
import 'package:papermind/features/qa/presentation/chat_page.dart';

class MockLibraryBloc extends MockBloc<LibraryEvent, LibraryState>
    implements LibraryBloc {}

class MockChatBloc extends MockBloc<ChatEvent, ChatState> implements ChatBloc {}

class MockBenchmarkCubit extends MockCubit<BenchmarkState>
    implements BenchmarkCubit {}

Widget host<B extends StateStreamableSource<Object?>>(B bloc, Widget child) =>
    MaterialApp(
      home: BlocProvider<B>.value(value: bloc, child: child),
    );

void main() {
  group('LibraryPage', () {
    testWidgets('shows the empty state', (tester) async {
      final bloc = MockLibraryBloc();
      when(() => bloc.state)
          .thenReturn(const LibraryState(status: LibraryStatus.ready));
      await tester.pumpWidget(host<LibraryBloc>(bloc, const LibraryPage()));
      expect(find.text('Your library is empty'), findsOneWidget);
      expect(find.text('Add'), findsOneWidget);
    });

    testWidgets('lists documents and shows import progress', (tester) async {
      final bloc = MockLibraryBloc();
      when(() => bloc.state).thenReturn(
        LibraryState(
          status: LibraryStatus.ready,
          documents: [
            Document(
              id: 'd',
              title: 'Lease',
              kind: DocumentKind.pdf,
              pageCount: 3,
              chunkCount: 9,
              ocrPageCount: 1,
              addedAt: DateTime(2026),
            ),
          ],
          job: const ImportJob(
            name: 'insurance.pdf',
            stage: ImportStage.embedding,
            fraction: 0.6,
            queued: 2,
          ),
        ),
      );
      await tester.pumpWidget(host<LibraryBloc>(bloc, const LibraryPage()));
      expect(find.text('Lease'), findsOneWidget);
      expect(find.text('3 pages · 9 passages · 1 OCR'), findsOneWidget);
      expect(find.text('Embedding passages · 2 more queued'), findsOneWidget);
    });
  });

  group('ChatPage', () {
    testWidgets('shows the answer, its sources and timings', (tester) async {
      final bloc = MockChatBloc();
      when(() => bloc.state).thenReturn(
        const ChatState(
          turns: [
            ChatTurn(
              question: 'When is rent due?',
              answer: 'On the 5th of each month [1].',
              sources: [
                ScoredChunk(
                  DocChunk(
                    id: 'c',
                    documentId: 'd',
                    documentTitle: 'Lease',
                    page: 2,
                    text: 'Rent is due on the 5th.',
                  ),
                  0.82,
                ),
              ],
              stats: AnswerStats(
                retrieval: Duration(milliseconds: 9),
                firstToken: Duration(milliseconds: 1200),
                total: Duration(milliseconds: 3400),
                backend: 'GPU',
              ),
            ),
          ],
        ),
      );
      await tester.pumpWidget(host<ChatBloc>(bloc, const ChatPage()));
      expect(find.text('When is rent due?'), findsOneWidget);
      expect(find.text('On the 5th of each month [1].'), findsOneWidget);
      expect(find.text('Lease · p.2'), findsOneWidget);
      expect(
        find.text('search 9 ms · first word 1.2 s · total 3.4 s · GPU'),
        findsOneWidget,
      );

      await tester.tap(find.text('Lease · p.2'));
      await tester.pumpAndSettle();
      expect(find.text('Rent is due on the 5th.'), findsOneWidget);
      expect(find.text('Match 82%'), findsOneWidget);
    });

    testWidgets('sends the typed question', (tester) async {
      final bloc = MockChatBloc();
      when(() => bloc.state).thenReturn(const ChatState());
      await tester.pumpWidget(host<ChatBloc>(bloc, const ChatPage()));
      await tester.enterText(
        find.byKey(const Key('question-input')),
        'What is the deposit?',
      );
      await tester.tap(find.byKey(const Key('send-button')));
      verify(() => bloc.add(const ChatQuestionAsked('What is the deposit?')))
          .called(1);
    });
  });

  group('BenchmarkPage', () {
    testWidgets('shows past runs and starts a new one', (tester) async {
      final cubit = MockBenchmarkCubit();
      when(() => cubit.state).thenReturn(
        BenchmarkState(
          runs: [
            BenchmarkResult(
              at: DateTime(2026, 12, 15),
              device: const DeviceProfile(
                model: 'iPhone16,1',
                manufacturer: 'Apple',
                os: 'iOS 26.1',
                cpuCores: 6,
              ),
              llm: 'Qwen3 0.6B',
              backend: 'GPU',
              embedMsPerPassage: 22.5,
              searchMs: 2.4,
              searchCorpus: 10000,
              loadMs: 1500,
              firstTokenMs: 640,
              chunksPerSecond: 24.6,
            ),
          ],
        ),
      );
      when(() => cubit.run()).thenAnswer((_) async {});
      await tester.pumpWidget(
        host<BenchmarkCubit>(cubit, const BenchmarkPage()),
      );
      expect(find.text('Qwen3 0.6B on GPU'), findsOneWidget);
      expect(find.text('640 ms'), findsOneWidget);
      expect(find.text('≈ 24.6 tokens/s'), findsOneWidget);
      await tester.tap(find.byKey(const Key('run-benchmark')));
      verify(() => cubit.run()).called(1);
    });
  });
}
