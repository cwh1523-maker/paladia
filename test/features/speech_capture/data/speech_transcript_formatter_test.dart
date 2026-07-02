import 'package:flutter_test/flutter_test.dart';
import 'package:nexus/features/speech_capture/data/speech_transcript_formatter.dart';

void main() {
  test('capitalizes the first sentence and adds a final period', () {
    expect(
      SpeechTranscriptFormatter.format('photosynthesis converts light energy'),
      'Photosynthesis converts light energy.',
    );
  });

  test('converts spoken punctuation cues into readable punctuation', () {
    expect(
      SpeechTranscriptFormatter.format(
        'mitosis has four stages comma prophase metaphase anaphase and telophase full stop why does it matter question mark',
      ),
      'Mitosis has four stages, prophase metaphase anaphase and telophase. Why does it matter?',
    );
  });

  test('keeps paragraph cues readable', () {
    expect(
      SpeechTranscriptFormatter.format(
        'first point new paragraph second point new line supporting detail',
      ),
      'First point.\n\nSecond point\nSupporting detail.',
    );
  });

  test('does not duplicate ending punctuation', () {
    expect(
      SpeechTranscriptFormatter.format('what is active recall?'),
      'What is active recall?',
    );
  });
}
