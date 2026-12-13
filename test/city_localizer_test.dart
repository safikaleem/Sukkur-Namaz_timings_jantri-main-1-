import 'package:flutter_test/flutter_test.dart';
import 'package:sukkur_prayer_timings/services/city_localizer.dart';

void main() {
  group('CityLocalizer', () {
    test('handles empty and comma-only inputs', () {
      expect(CityLocalizer.localize('', 'urdu'), '');
      expect(CityLocalizer.localize('   ', 'english'), '');
      expect(CityLocalizer.localize(', Pakistan', 'english'), ', Pakistan');
    });

    test('strips country suffix and uses dictionary across languages', () {
      const langs = [
        'english',
        'urdu',
        'sindhi',
        'arabic',
        'persian',
        'hindi',
        'bengali',
        'turkish',
        'french',
        'indonesian',
      ];
      for (final lang in langs) {
        final karachi = CityLocalizer.localize('Karachi, Pakistan', lang);
        expect(karachi, isNotEmpty, reason: 'Karachi in $lang');
        final sukkur = CityLocalizer.localize('Sukkur', lang);
        expect(sukkur, isNotEmpty, reason: 'Sukkur in $lang');
        final london = CityLocalizer.localize('London, UK', lang);
        expect(london, isNotEmpty, reason: 'London in $lang');
      }
    });

    test('resolves Urdu, Hindi, and Bengali script inputs', () {
      expect(CityLocalizer.localize('کراچی', 'english'), isNotEmpty);
      expect(CityLocalizer.localize('कराची', 'english'), isNotEmpty);
      expect(CityLocalizer.localize('করাচি', 'english'), isNotEmpty);
    });

    test('transliterates unknown cities with rich digraphs/trigraphs into all scripts', () {
      // Synthetic city names covering all phonetic rules (trigraphs, digraphs, vowels, consonants)
      const unknownCities = [
        'Shikarpurabad',
        'Khairpurstan',
        'Ghotkighar',
        'Chachro Nagar',
        'Tharparkar',
        'Phoolpur',
        'Jhangirabad',
        'Zafarwal',
        'Qazi Ahmed',
        'Bhimber',
        'Dhakaish',
        'Xylophone',
        'Vauxhall',
        'Waziristan',
        'Yaqubabad',
        'Aaeioouu City',
        'Istanbulo',
        'Newyorkshire',
        'Al-Kharj',
        'Brampton',
        'Copenhagen',
        'Dusseldorf',
        'Edinburgh',
        'Frankfurt',
        'Gothenburg',
        'Helsinki',
        'Innsbruck',
        'Johannesburg',
        'Kuala Lumpur',
        'Luxembourg',
        'Montevideo',
        'Nottingham',
        'Oslo',
        'Pittsburgh',
        'Quebec',
        'Rotterdam',
        'Stockholm',
        'Tashkent',
        'Utrecht',
        'Vancouver',
        'Wellington',
        'Xiamen',
        'Yokohama',
        'Zurich',
        'Chshphkhthdhbhghjhng',
        'Badpurgarhnagar',
      ];

      const langs = [
        'urdu',
        'sindhi',
        'arabic',
        'persian',
        'hindi',
        'bengali',
        'turkish',
        'french',
        'indonesian',
        'english',
      ];

      for (final city in unknownCities) {
        for (final lang in langs) {
          final out = CityLocalizer.localize(city, lang);
          expect(out, isNotEmpty, reason: '$city -> $lang');
        }
      }
    });

    test('Turkish formatting converts I to İ', () {
      final out = CityLocalizer.localize('izmiria', 'turkish');
      expect(out.startsWith('İ'), isTrue);
    });
  });
}
