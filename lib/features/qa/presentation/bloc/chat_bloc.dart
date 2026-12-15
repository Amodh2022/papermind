import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../library/domain/entities.dart';
import '../../domain/ask_question.dart';

sealed class ChatEvent extends Equatable {
  const ChatEvent();
  @override
  List<Object?> get props => [];
}

final class ChatQuestionAsked extends ChatEvent {
  const ChatQuestionAsked(this.question);
  final String question;
  @override
  List<Object?> get props => [question];
}

final class ChatCleared extends ChatEvent {
  const ChatCleared();
}

/// Timings for one answer, shown under it.
class AnswerStats extends Equatable {
  const AnswerStats({
    required this.retrieval,
    required this.firstToken,
    required this.total,
    required this.backend,
  });

  final Duration retrieval;
  final Duration? firstToken;
  final Duration total;
  final String? backend;

  String get label {
    final parts = <String>[
      'search ${retrieval.inMilliseconds} ms',
      if (firstToken != null)
        'first word ${(firstToken!.inMilliseconds / 1000).toStringAsFixed(1)} s',
      'total ${(total.inMilliseconds / 1000).toStringAsFixed(1)} s',
      if (backend != null) backend!,
    ];
    return parts.join(' · ');
  }

  @override
  List<Object?> get props => [retrieval, firstToken, total, backend];
}

/// One question and its answer.
class ChatTurn extends Equatable {
  const ChatTurn({
    required this.question,
    this.answer = '',
    this.sources = const [],
    this.stats,
    this.error,
  });

  final String question;
  final String answer;
  final List<ScoredChunk> sources;
  final AnswerStats? stats;
  final String? error;

  bool get done => stats != null || error != null;

  ChatTurn copyWith({
    String? answer,
    List<ScoredChunk>? sources,
    AnswerStats? stats,
    String? error,
  }) => ChatTurn(
    question: question,
    answer: answer ?? this.answer,
    sources: sources ?? this.sources,
    stats: stats ?? this.stats,
    error: error ?? this.error,
  );

  @override
  List<Object?> get props => [question, answer, sources, stats, error];
}

class ChatState extends Equatable {
  const ChatState({this.turns = const []});

  final List<ChatTurn> turns;

  bool get answering => turns.isNotEmpty && !turns.last.done;

  @override
  List<Object?> get props => [turns];
}

class ChatBloc extends Bloc<ChatEvent, ChatState> {
  ChatBloc({required AskQuestion askQuestion})
    : _ask = askQuestion,
      super(const ChatState()) {
    on<ChatQuestionAsked>(_onAsked);
    on<ChatCleared>((_, emit) {
      if (!state.answering) emit(const ChatState());
    });
  }

  final AskQuestion _ask;

  Future<void> _onAsked(
    ChatQuestionAsked event,
    Emitter<ChatState> emit,
  ) async {
    final question = event.question.trim();
    if (question.isEmpty || state.answering) return;

    var turn = ChatTurn(question: question);
    final history = state.turns;
    void put(ChatTurn t) {
      turn = t;
      emit(ChatState(turns: [...history, t]));
    }

    put(turn);
    try {
      await for (final e in _ask(question)) {
        switch (e) {
          case AnswerSources(:final sources):
            put(turn.copyWith(sources: sources));
          case AnswerToken(:final text):
            put(turn.copyWith(answer: turn.answer + text));
          case AnswerDone():
            put(
              turn.copyWith(
                answer: turn.answer.trim(),
                stats: AnswerStats(
                  retrieval: e.retrieval,
                  firstToken: e.firstToken,
                  total: e.total,
                  backend: e.backend,
                ),
              ),
            );
        }
      }
      if (!turn.done)
        put(turn.copyWith(error: 'The model stopped without finishing.'));
    } catch (e) {
      put(turn.copyWith(error: 'Something went wrong: $e'));
    }
  }
}
