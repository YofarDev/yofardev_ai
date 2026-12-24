import 'package:phonon_flutter/phonon_flutter.dart';

/// The Phonon catalog voice that speaks English (US, male).
const String phononEnglishVoiceId = '0zLApsZfVLLNaEGl';
const String phononEnglishVoiceName = 'Trevor';

/// The Phonon catalog voice that speaks French (FR, male).
const String phononFrenchVoiceId = 'biuhvu17TxVKOcyy';
const String phononFrenchVoiceName = 'Marius';

/// The catalog entries of the voices bundled with the app.
List<PhononVoice> bundledPhononVoices() {
  final PhononVoice? english = PhononVoice.byId(phononEnglishVoiceId);
  final PhononVoice? french = PhononVoice.byId(phononFrenchVoiceId);
  if (english == null || french == null) {
    throw StateError('The Phonon voice catalog lacks the app voices');
  }
  return <PhononVoice>[english, french];
}
