import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:papermind/features/library/domain/entities.dart';
import 'package:papermind/features/qa/domain/ask_question.dart';
import 'package:papermind/features/qa/presentation/bloc/chat_bloc.dart';

class MockAskQuestion extends Mock implements AskQuestion {}

const source = ScoredChunk(
  DocChunk(
    id: 'c',
    documentId: 'd',
    documentTitle: 'Lease',
    page: 2,
    text: 'Rent is due on the 5th.',
  ),
  0.8,
);

void main() {
  late MockAskQuestion ask;

  setUp(() => ask = MockAskQuestion());

  blocTest<ChatBloc, ChatState>(
    'streams an answer into the last turn',
    setUp: () => when(() => ask('When is rent due?')).thenAnswer(
      (_) => Stream.fromIterable(const [
        AnswerSources([source], retrieval: Duration(milliseconds: 12)),
        AnswerToken('On the '),
        AnswerToken('5th [1]. '),
        AnswerDone(
          retrieval: Duration(milliseconds: 12),
          firstToken: Duration(milliseconds: 900),
          total: Duration(seconds: 2),
          backend: 'GPU',
        ),
      ]),
    ),
    build: () => ChatBloc(askQuestion: ask),
    act: (bloc) => bloc.add(const ChatQuestionAsked('  When is rent due?  ')),
    expect: () => [
      const ChatState(turns: [ChatTurn(question: 'When is rent due?')]),
      const ChatState(
        turns: [
          ChatTurn(question: 'When is rent due?', sources: [source]),
        ],
      ),
      const ChatState(
        turns: [
          ChatTurn(
            question: 'When is rent due?',
            sources: [source],
            answer: 'On the ',
          ),
        ],
      ),
      const ChatState(
        turns: [
          ChatTurn(
            question: 'When is rent due?',
            sources: [source],
            answer: 'On the 5th [1]. ',
          ),
        ],
      ),
      isA<ChatState>()
          .having((s) => s.answering, 'answering', isFalse)
          .having((s) => s.turns.single.answer, 'answer', 'On the 5th [1].')
          .having(
            (s) => s.turns.single.stats?.label,
            'stats',
            'search 12 ms · first word 0.9 s · total 2.0 s · GPU',
          ),
    ],
  );

  blocTest<ChatBloc, ChatState>(
    'shows an error on the turn when answering fails',
    setUp: () =>
        when(() => ask(any()))
            .thenAnswer((_) => Stream.error(StateError('out of memory'))),
    build: () => ChatBloc(askQuestion: ask),
    act: (bloc) => bloc.add(const ChatQuestionAsked('Hi')),
    skip: 1,
    expect: () => [
      isA<ChatState>().having(
        (s) => s.turns.single.error,
        'error',
        contains('out of memory'),
      ),
    ],
  );

  blocTest<ChatBloc, ChatState>(
    'ignores empty questions',
    build: () => ChatBloc(askQuestion: ask),
    act: (bloc) => bloc.add(const ChatQuestionAsked('   ')),
    expect: () => <ChatState>[],
  );
}
