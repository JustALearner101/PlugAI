import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Strips Markdown syntax, code fences, URLs, and LaTeX markers so Read Aloud
/// sounds natural instead of reading raw punctuation aloud.
class MarkdownSpeechCleaner {
  MarkdownSpeechCleaner._();

  static String clean(String markdown) {
    if (markdown.trim().isEmpty) return '';
    var text = markdown;

    // Replace fenced code blocks with a brief spoken cue
    text = text.replaceAll(
      RegExp(r'```[a-zA-Z0-9_\-+]*\r?\n[\s\S]*?```', multiLine: true),
      ' Code block omitted. ',
    );
    // Replace markdown links [label](url) with just label
    text = text.replaceAllMapped(
      RegExp(r'\[([^\]]+)\]\([^)]+\)'),
      (m) => m.group(1) ?? '',
    );
    // Strip inline citation markers like [1], [2]
    text = text.replaceAll(RegExp(r'\[\d+\]'), '');
    // Strip bare URLs
    text = text.replaceAll(RegExp(r'https?://\S+'), '');
    // Strip display/inline math delimiters while keeping inner text
    text = text.replaceAll(r'$$', ' ').replaceAll(r'$', '');
    // Strip markdown formatting symbols
    text = text.replaceAll(RegExp(r'[#*_~`>]+'), ' ');
    // Collapse whitespace
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text;
  }
}

class VoiceInputState {
  const VoiceInputState({
    this.isListening = false,
    this.partialTranscript = '',
    this.error,
  });

  final bool isListening;
  final String partialTranscript;
  final String? error;

  VoiceInputState copyWith({
    bool? isListening,
    String? partialTranscript,
    String? Function()? error,
  }) {
    return VoiceInputState(
      isListening: isListening ?? this.isListening,
      partialTranscript: partialTranscript ?? this.partialTranscript,
      error: error != null ? error() : this.error,
    );
  }
}

class VoiceInputNotifier extends Notifier<VoiceInputState> {
  final SpeechToText _stt = SpeechToText();
  bool _initialized = false;

  @override
  VoiceInputState build() {
    ref.onDispose(() {
      if (_stt.isListening) {
        _stt.stop();
      }
    });
    return const VoiceInputState();
  }

  Future<bool> toggleListening({
    required void Function(String recognizedText) onTranscript,
  }) async {
    if (state.isListening) {
      await stopListening();
      return false;
    }

    try {
      if (!_initialized) {
        _initialized = await _stt.initialize(
          onStatus: (status) {
            if (status == 'done' || status == 'notListening') {
              state = state.copyWith(isListening: false);
            }
          },
          onError: (err) {
            state = state.copyWith(
              isListening: false,
              error: () => err.errorMsg,
            );
          },
        );
      }

      if (!_initialized) {
        state = state.copyWith(
          isListening: false,
          error: () => 'Speech recognition unavailable or microphone permission denied.',
        );
        return false;
      }

      state = const VoiceInputState(isListening: true);
      await _stt.listen(
        onResult: (result) {
          final words = result.recognizedWords;
          state = state.copyWith(partialTranscript: words);
          onTranscript(words);
          if (result.finalResult) {
            state = state.copyWith(isListening: false);
          }
        },
        listenOptions: SpeechListenOptions(
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
        ),
      );
      return true;
    } catch (e) {
      state = state.copyWith(
        isListening: false,
        error: () => 'Voice input failed: $e',
      );
      return false;
    }
  }

  Future<void> stopListening() async {
    if (_stt.isListening) {
      await _stt.stop();
    }
    state = state.copyWith(isListening: false);
  }
}

final voiceInputProvider =
    NotifierProvider<VoiceInputNotifier, VoiceInputState>(
  VoiceInputNotifier.new,
);

/// Manages Read Aloud (TTS) playback across assistant messages.
class TtsNotifier extends Notifier<String?> {
  final FlutterTts _tts = FlutterTts();
  bool _configured = false;

  @override
  String? build() {
    ref.onDispose(() {
      _tts.stop();
    });
    return null; // currently speaking messageId, or null
  }

  Future<void> toggleSpeak(String messageId, String rawMarkdown) async {
    if (state == messageId) {
      await stop();
      return;
    }

    final cleanText = MarkdownSpeechCleaner.clean(rawMarkdown);
    if (cleanText.isEmpty) return;

    if (!_configured) {
      _configured = true;
      await _tts.setSpeechRate(0.5);
      await _tts.setPitch(1.0);
      _tts.setCompletionHandler(() {
        if (state == messageId) state = null;
      });
      _tts.setCancelHandler(() {
        state = null;
      });
      _tts.setErrorHandler((_) {
        state = null;
      });
    }

    await _tts.stop();
    state = messageId;
    await _tts.speak(cleanText);
  }

  Future<void> stop() async {
    await _tts.stop();
    state = null;
  }
}

final ttsSpeakingMessageIdProvider =
    NotifierProvider<TtsNotifier, String?>(TtsNotifier.new);
