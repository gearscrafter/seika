import 'package:flutter_test/flutter_test.dart';
import 'package:seika/seika.dart';

void main() {
  group('Seika instantiation', () {
    test('creates with default model (lama)', () {
      final seika = Seika();
      expect(seika.modelManager.info, SeikaModelInfo.lama);
    });

    test('creates with explicit model', () {
      final seika = Seika(model: SeikaModelInfo.migan);
      expect(seika.modelManager.info, SeikaModelInfo.migan);
    });

    test('unloadModel completes without error when nothing is loaded', () async {
      final seika = Seika();
      await expectLater(seika.unloadModel(), completes);
    });

    test('switchModel changes the active manager info', () async {
      final seika = Seika(model: SeikaModelInfo.lama);
      expect(seika.modelManager.info, SeikaModelInfo.lama);

      await seika.switchModel(SeikaModelInfo.migan);
      expect(seika.modelManager.info, SeikaModelInfo.migan);
    });

    test('switchModel disposes previous session (no throw)', () async {
      final seika = Seika(model: SeikaModelInfo.lama);
      await expectLater(seika.switchModel(SeikaModelInfo.migan), completes);
    });

    test('multiple switchModel calls do not throw', () async {
      final seika = Seika();
      await seika.switchModel(SeikaModelInfo.migan);
      await seika.switchModel(SeikaModelInfo.lama);
      await seika.switchModel(SeikaModelInfo.migan);
      expect(seika.modelManager.info, SeikaModelInfo.migan);
    });
  });
}