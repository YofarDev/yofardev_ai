import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yofardev_ai/core/models/voice_effect.dart';
import 'package:yofardev_ai/core/services/audio/voice_fx/voice_fx.dart';

const int _rate = 24000;

/// One second (unless [seconds]) of a sine at [hz], sampled at [rate].
Float32List _sine(
  double hz, {
  double amplitude = 0.5,
  double seconds = 1,
  int rate = _rate,
}) {
  final int count = (seconds * rate).round();
  final Float32List samples = Float32List(count);
  for (int i = 0; i < count; i++) {
    samples[i] = amplitude * math.sin(2 * math.pi * hz * i / rate);
  }
  return samples;
}

double _peak(Float32List samples) {
  double peak = 0;
  for (final double s in samples) {
    peak = math.max(peak, s.abs());
  }
  return peak;
}

double _rms(Float32List samples) {
  double sum = 0;
  for (final double s in samples) {
    sum += s * s;
  }
  return math.sqrt(sum / samples.length);
}

/// How much of [hz] there is in [samples] (one bin of a Fourier transform).
double _level(Float32List samples, double hz) {
  double re = 0;
  double im = 0;
  for (int i = 0; i < samples.length; i++) {
    final double a = 2 * math.pi * hz * i / _rate;
    re += samples[i] * math.cos(a);
    im += samples[i] * math.sin(a);
  }
  return 2 * math.sqrt(re * re + im * im) / samples.length;
}

/// The frequency of [samples] between the sample indices [from] and [to],
/// from its zero crossings (a sine crosses zero twice per period).
double _zeroCrossingHz(Float32List samples, int from, int to) {
  int crossings = 0;
  for (int i = from + 1; i < to; i++) {
    if ((samples[i - 1] < 0) != (samples[i] < 0)) {
      crossings++;
    }
  }
  return crossings / 2 / ((to - from) / _rate);
}

void main() {
  group('VoiceFx.process', () {
    for (final VoiceEffect effect in VoiceEffect.values) {
      group(effect.name, () {
        test('keeps the sample count', () {
          expect(VoiceFx.process(_sine(220), _rate, effect).length, _rate);
        });

        test('keeps silence silent', () {
          final Float32List out = VoiceFx.process(
            Float32List(_rate),
            _rate,
            effect,
          );

          expect(out.every((double s) => s.abs() < 1e-6), isTrue);
        });

        test('returns a new list and leaves its input untouched', () {
          final Float32List input = _sine(220);
          final Float32List before = Float32List.fromList(input);

          final Float32List out = VoiceFx.process(input, _rate, effect);

          expect(identical(out, input), isFalse);
          expect(input, before);
        });

        test('stays finite at 8 kHz (filter corners above Nyquist)', () {
          final Float32List out = VoiceFx.process(
            _sine(220, rate: 8000),
            8000,
            effect,
          );

          expect(out.every((double s) => s.isFinite), isTrue);
        });
      });
    }

    test('none returns the same samples', () {
      final Float32List input = _sine(220);

      expect(VoiceFx.process(input, _rate, VoiceEffect.none), input);
    });

    group('batman', () {
      test('lowers a 220 Hz tone to about 171.6 Hz (ratio 0.78)', () {
        final Float32List out = VoiceFx.process(
          _sine(220),
          _rate,
          VoiceEffect.batman,
        );

        // The middle half second, clear of the delay line's start.
        expect(
          _zeroCrossingHz(out, _rate ~/ 4, _rate * 3 ~/ 4),
          closeTo(171.6, 8),
        );
      });

      test('peaks at 0.89', () {
        final Float32List out = VoiceFx.process(
          _sine(220),
          _rate,
          VoiceEffect.batman,
        );

        expect(_peak(out), closeTo(0.89, 1e-3));
      });
    });

    group('robocop', () {
      test('a 100 Hz tone comes out at least 6 dB below a 1 kHz tone', () {
        final double low = _rms(
          VoiceFx.processUnnormalized(_sine(100), _rate, VoiceEffect.robocop),
        );
        final double high = _rms(
          VoiceFx.processUnnormalized(_sine(1000), _rate, VoiceEffect.robocop),
        );

        expect(20 * math.log(high / low) / math.ln10, greaterThanOrEqualTo(6));
      });

      test('peaks at 0.89', () {
        final Float32List out = VoiceFx.process(
          _sine(440),
          _rate,
          VoiceEffect.robocop,
        );

        expect(_peak(out), closeTo(0.89, 1e-3));
      });
    });

    group('singularity', () {
      test('speaks an octave under itself as well', () {
        final Float32List out = VoiceFx.process(
          _sine(400),
          _rate,
          VoiceEffect.singularity,
        );

        // The main voice (0.86), the low one (0.43), and nothing at a pitch
        // no voice has.
        final double main = _level(out, 344);
        expect(_level(out, 172), greaterThan(main * 0.1));
        expect(_level(out, 270), lessThan(main * 0.1));
      });

      test('echoes after a word and swells before it', () {
        // A word in the middle second of three.
        final Float32List word = Float32List(_rate * 3)
          ..setAll(_rate, _sine(400));

        final Float32List out = VoiceFx.process(
          word,
          _rate,
          VoiceEffect.singularity,
        );

        double part(double from, double to) => _rms(
          Float32List.sublistView(
            out,
            (from * _rate).round(),
            (to * _rate).round(),
          ),
        );
        expect(part(0.85, 0.95), greaterThan(0.005));
        expect(part(2.15, 2.25), greaterThan(0.005));
        // Neither covers the word, nor lasts.
        expect(part(1.3, 1.7), greaterThan(part(2.15, 2.25) * 3));
        expect(part(2.8, 2.9), lessThan(part(2.15, 2.25) / 3));
      });

      test('starts and ends in silence, without a click', () {
        final Float32List out = VoiceFx.process(
          _sine(400),
          _rate,
          VoiceEffect.singularity,
        );

        expect(out.first, 0);
        expect(out.last, 0);
      });

      test('peaks at 0.89', () {
        final Float32List out = VoiceFx.process(
          _sine(400),
          _rate,
          VoiceEffect.singularity,
        );

        expect(_peak(out), closeTo(0.89, 1e-3));
      });
    });

    test('a costume is heard about as loud as another', () {
      // A voice-like tone: a fundamental, its harmonics, syllables.
      final Float32List voice = Float32List(_rate * 2);
      for (int i = 0; i < voice.length; i++) {
        final double t = i / _rate;
        double s = 0;
        for (int h = 1; h <= 20; h++) {
          s += math.sin(2 * math.pi * 120 * h * t) / h;
        }
        voice[i] = 0.2 * s * (0.5 - 0.5 * math.cos(2 * math.pi * 4 * t));
      }

      final List<double> levels = <double>[
        for (final VoiceEffect effect in VoiceEffect.values)
          if (effect != VoiceEffect.none)
            20 *
                math.log(_rms(VoiceFx.process(voice, _rate, effect))) /
                math.ln10,
      ];

      expect(
        levels.reduce(math.max) - levels.reduce(math.min),
        lessThan(6),
        reason: '$levels',
      );
    });
  });
}
